;;; leak-foldkeys.el --- Name the keys that accumulate in org's two caches -*- lexical-binding: t; -*-

;;
;; `dev/leak/leak-globals.el' named the two holders:
;;
;;   org-fold-core--property-symbol-cache   +6000 entries / 400 refreshes
;;   org-persist--associated-buffer-cache   +1200 entries / 400 refreshes
;;
;; Both are global hash tables, so their slots live in the `vector-slots' heap
;; kind and survive `kill-buffer' -- which is exactly what was measured.
;; This script prints the shape of the *keys*, and then tests the repair: if
;; clearing those entries returns the growth, the fix is "reuse/clear", not
;; "rewrite less".
;;
;;   N=400 emacs -Q --batch -l full-gtd/dev/leak/leak-foldkeys.el
;;
;; Measured: the keys are (BUFFER . FOLD-TYPE), the car is a buffer object and
;; not a string, so pruning by buffer *name* removes nothing -- count stayed at
;; 6020.  Clearing the persist cache empties it (1204 -> 0) and leaves the
;; `vector-slots' figure untouched, so those two tables do not account for the
;; whole slope.

;;; Code:

(setq debug-on-error nil)

(load (expand-file-name "leak-heap.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defvar leak-foldkeys-n (string-to-number (or (getenv "N") "400")))

(defun leak-foldkeys-heap ()
  "Return (VECTOR-SLOTS-MB CONSES-MB) for the live heap."
  (list (leak-heap-kind-mb 'vector-slots)
        (leak-heap-kind-mb 'conses)))

(defun leak-foldkeys-show (sym label)
  "Print the count, test and first keys of the hash table in SYM."
  (princ (format "\n== %s  (%s)\n" label sym))
  (if (not (and (boundp sym) (hash-table-p (symbol-value sym))))
      (princ "   not a hash table here\n")
    (let ((tbl (symbol-value sym))
          (n 0))
      (princ (format "   count=%d test=%s\n"
                     (hash-table-count tbl)
                     (hash-table-test tbl)))
      (maphash (lambda (k v)
                 (when (< n (if (getenv "KEYS") 25 8))
                   (princ (format "     key=%S  -> %S\n" k v))
                   (setq n (1+ n))))
               tbl))))

(let ((dir (make-temp-file "fgtd-foldkeys-" t))
      (n leak-foldkeys-n))
  (setq full-gtd-init-base-directory dir)
  (with-temp-file (expand-file-name "action.org" dir)
    (insert "#+TITLE: Actions\n\n* TODO Write the story\n"
            ":PROPERTIES:\n:ID:       a1\n:L3_AREA:  Work\n:END:\n"))
  (require 'full-gtd-horizons)
  (princ (format "\nN=%d\n" n))
  (switch-to-buffer (get-buffer-create "*Full-GTD Horizon View*"))
  (full-gtd-horizons--view)                 ; warm-up
  (garbage-collect)
  (princ (format "   before: vector %.2fMB conses %.2fMB\n"
                 (nth 0 (leak-foldkeys-heap)) (nth 1 (leak-foldkeys-heap))))
  (dotimes (_ n) (full-gtd-horizons--view))
  (garbage-collect)
  (let ((after (leak-foldkeys-heap)))
    (princ (format "   after %d refreshes: vector %.2fMB conses %.2fMB\n"
                   n (nth 0 after) (nth 1 after))))
  (leak-foldkeys-show 'org-fold-core--property-symbol-cache
                      "org-fold-core--property-symbol-cache")
  (leak-foldkeys-show 'org-persist--associated-buffer-cache
                      "org-persist--associated-buffer-cache")

  ;; The repair under test: drop only the entries belonging to this buffer,
  ;; then see whether the heap comes back down.  Keys are (BUFFER . FOLD-TYPE),
  ;; so the match is on the buffer object, not on its name.
  (when (boundp 'org-fold-core--property-symbol-cache)
    (let ((tbl org-fold-core--property-symbol-cache)
          (mine (current-buffer)))
      (maphash (lambda (k _v)
                 (when (and (consp k) (eq (car k) mine))
                   (remhash k tbl)))
               tbl)
      (princ (format "   pruned fold cache to count=%d\n"
                     (hash-table-count tbl)))))
  (when (boundp 'org-persist--associated-buffer-cache)
    (let ((tbl org-persist--associated-buffer-cache))
      (if (> (hash-table-count tbl) 8)
          (clrhash tbl))
      (princ (format "   persist cache count=%d\n" (hash-table-count tbl)))))
  (garbage-collect)
  (let ((repaired (leak-foldkeys-heap)))
    (princ (format "   after prune + GC:  vector %.2fMB conses %.2fMB\n"
                   (nth 0 repaired) (nth 1 repaired)))))

;;; leak-foldkeys.el ends here
