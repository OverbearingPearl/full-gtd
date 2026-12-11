;;; leak-heap.el --- Heap and container measurement shared by the leak scripts -*- lexical-binding: t; -*-

;;
;; Six scripts in this directory -- `leak-repro', `leak-attrib', `leak-ablation',
;; `leak-globals', `leak-foldkeys', `leak-symbols' -- answer different questions
;; about the same 14GB report, and every one of them re-derived the same
;; measurement: "live Lisp after a full GC, split by object kind".  The
;; arithmetic is one line and one of the copies got it wrong, dividing by 1024
;; and still printing "MB", so a 4.4MB process was reported as 4465MB and looked
;; like a reproduction of the 14GB on its own.  That is what five copies cost;
;; this file is the one definition, and the six call sites are the evidence.
;;
;; It also holds the two other readings that were spelled differently in every
;; script: the size of a global container (so a hash table that grows in place
;; can be caught -- it leaves no trace in a symbol-set diff), and this process's
;; RSS.
;;
;; Nothing here refers to a full-gtd symbol, so this file can move to `ci-elisp'
;; unchanged the day a second package needs it.  It stays here for now because
;; full-gtd is the only package with a measured leak, and moving it early would
;; buy four copies and no caller.
;;
;; Loading it also puts this tree on `load-path' (the root and its `lisp'
;; directory), so a script needs one line to find the project instead of the six
;; it used to repeat:
;;
;;   (load (expand-file-name "leak-heap.el"
;;                           (file-name-directory (or load-file-name
;;                                                    buffer-file-name)))
;;         nil t)
;;

;;; Code:

(let* ((here (file-name-directory (or load-file-name buffer-file-name)))
       (root (expand-file-name "../.." here)))
  (add-to-list 'load-path here)
  (dolist (dir (list root (expand-file-name "lisp" root)))
    (when (file-directory-p dir)
      (add-to-list 'load-path dir))))

;;;; The live heap, split by object kind

(defun leak-heap-kinds ()
  "Return ((KIND . MB) ...) for the live heap after a full GC, largest first.

`garbage-collect' returns one (SYMBOL SIZE USED FREE) entry per object kind.
SIZE is the byte size of a single object of that kind and USED how many are
live, so the byte count is SIZE*USED; either field alone is a lie -- the cons
entry has SIZE 16 and USED a count of objects.

The split is what names the holder, which is why it beats bisecting variables:
`conses' means lists, `vector-slots' means a vector, hash table, keymap or
char-table, `intervals' means text properties, `marker' means markers chained
into a live buffer."
  (let ((out '()))
    (dolist (entry (garbage-collect))
      (let ((size (nth 1 entry))
            (used (nth 2 entry)))
        (when (and (numberp size) (numberp used))
          (push (cons (car entry) (/ (* size used) 1048576.0)) out))))
    (sort out (lambda (a b) (> (cdr a) (cdr b))))))

(defun leak-heap-kind-mb (kind)
  "Return the live MB held by heap KIND, or 0.0 when KIND is absent."
  (or (cdr (assoc kind (leak-heap-kinds))) 0.0))

(defun leak-heap-total-mb (&optional kinds)
  "Return the summed MB of KINDS, or of the whole live heap when nil."
  (let ((sum 0.0))
    (dolist (k (or kinds (leak-heap-kinds)) sum)
      (setq sum (+ sum (cdr k))))))

(defun leak-heap-kind-diff (before after &optional floor)
  "Return ((KIND . MB) ...) for kinds that grew from BEFORE to AFTER.
BEFORE and AFTER are `leak-heap-kinds' results; kinds growing by less than
FLOOR (default 0.02MB) are dropped as noise, largest growth first."
  (let ((rows '())
        (floor (or floor 0.02)))
    (dolist (b before)
      (let* ((kind (car b))
             (new (cdr (assoc kind after)))
             (delta (if new (- new (cdr b)) 0.0)))
        (when (> delta floor)
          (push (cons kind delta) rows))))
    (sort rows (lambda (a b) (> (cdr a) (cdr b))))))

(defun leak-heap-print-kinds (&optional label limit)
  "Print the live heap split by kind and return the alist.
LABEL heads the block; LIMIT caps the rows shown (default 8)."
  (let* ((kinds (leak-heap-kinds))
         (total (leak-heap-total-mb kinds))
         (limit (or limit 8))
         (shown 0))
    (princ (format "\n== %-22s heap=%6.2fMB\n" (or label "heap") total))
    (dolist (k kinds)
      (when (< shown limit)
        (princ (format "     %-12s %6.2fMB\n" (car k) (cdr k)))
        (setq shown (1+ shown))))
    kinds))

(defun leak-heap-print-kind-diff (before after &optional label limit)
  "Print the per-kind growth from BEFORE to AFTER, headed by LABEL."
  (let ((rows (leak-heap-kind-diff before after))
        (limit (or limit 8))
        (shown 0))
    (princ (format "\n   delta %-18s\n" (or label "growth")))
    (if (null rows)
        (princ "     nothing grew\n")
      (dolist (r rows)
        (when (< shown limit)
          (princ (format "     %-12s +%6.2fMB\n" (car r) (cdr r)))
          (setq shown (1+ shown)))))))

;;;; Global containers, whose growth in place is invisible to a symbol diff

(defun leak-heap-container-size (v)
  "Return a size number for container V, or nil when V is not one.
A global hash table or vector grows by adding slots, which lands in
`vector-slots' on the heap while the symbol set stays constant -- so the only
way to see it is to record each container's size and diff."
  (cond
   ((hash-table-p v) (hash-table-count v))
   ((char-table-p v) nil)                ; fixed-size by construction
   ((keymapp v) (length v))
   ((vectorp v) (length v))
   ((and (listp v) (consp v) (vectorp (car v))) nil)
   (t nil)))

(defun leak-heap-containers ()
  "Return ((SYMBOL . SIZE) ...) for every bound global that is a container."
  (let ((out '()))
    (mapatoms
     (lambda (sym)
       (when (and (boundp sym)
                  (not (keywordp sym))
                  (not (eq sym 'obarray)))
         (let ((size (condition-case nil
                         (leak-heap-container-size (symbol-value sym))
                       (error nil))))
           (when size (push (cons sym size) out))))))
    out))

(defun leak-heap-container-diff (before after)
  "Return ((SYMBOL . GROWTH) ...) for containers larger in AFTER than BEFORE."
  (let ((rows '()))
    (dolist (a after)
      (let ((old (cdr (assoc (car a) before))))
        (when (and old (> (cdr a) old))
          (push (cons (car a) (- (cdr a) old)) rows))))
    (sort rows (lambda (x y) (> (cdr x) (cdr y))))))

(defun leak-heap-print-container-diff (before after &optional label limit)
  "Print containers that grew from BEFORE to AFTER, headed by LABEL."
  (let ((rows (leak-heap-container-diff before after))
        (limit (or limit 15))
        (shown 0))
    (princ (format "\n== %s\n" (or label "container growth")))
    (if (null rows)
        (princ "   no global container grew\n")
      (dolist (r rows)
        (when (< shown limit)
          (princ (format "   %-40s +%d  (now %d)\n"
                         (car r) (cdr r) (cdr (assoc (car r) after))))
          (setq shown (1+ shown)))))))

;;;; This process's RSS

(defun leak-heap-rss-mb ()
  "Return this process's resident set in MB, or nil when it cannot be read.
`ps' answers for our own pid even where it is refused for another process, and
RSS is the number the user watched grow: memory held outside Lisp -- markers,
undo records, interval trees -- shows up here and not in `garbage-collect'.
`call-process' itself is refused in some sandboxes (\"Doing vfork: Operation not
permitted\"), so this returns nil rather than signalling; the scripts still
report the Lisp heap there, and `/usr/bin/time -l' gives RSS for the same
process from outside."
  (with-temp-buffer
    (when (eq 0 (condition-case nil
                    (call-process "ps" nil t nil "-o" "rss=" "-p"
                                  (number-to-string (emacs-pid)))
                  (file-error nil)
                  (permission-denied nil)))
      (let ((kb (string-to-number (string-trim (buffer-string)))))
        (unless (zerop kb) (/ kb 1024.0))))))

(provide 'leak-heap)

;;; leak-heap.el ends here
