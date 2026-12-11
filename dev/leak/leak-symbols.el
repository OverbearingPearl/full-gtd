;;; leak-symbols.el --- Name the global that grows per view refresh -*- lexical-binding: t; -*-

;;
;; `dev/leak/leak-attrib.el' narrowed the survivor to `vector-slots' (plus some
;; conses): a table-shaped global that accumulates once per refresh and is not
;; returned when the view buffer is killed.  Guessing which table is expensive;
;; this script asks Emacs instead, by diffing the *set of symbols* and the *set
;; of keymap-valued symbols* across refreshes.  A global accumulator that
;; creates new objects shows up here as new names; one that only grows shows up
;; as a constant name with a growing `length'.
;;
;;   N=800 /usr/bin/time -l emacs -Q --batch -l full-gtd/dev/leak/leak-symbols.el
;;
;; N=0 is the control: whatever moves at N=0 is start-up, not the refresh.
;; Measured at N=800: symbols, keymap-valued symbols, faces and
;; `minor-mode-map-alist' were all unchanged, so the "new keymap per refresh"
;; hypothesis is dead and the growth is in place, inside an existing table.

;;; Code:

(setq debug-on-error nil)

(load (expand-file-name "leak-heap.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defvar leak-symbols-n (string-to-number (or (getenv "N") "800")))

(defvar leak-symbols--watch
  '(org-fold-core--specs
    org-fold-core--fontify-re
    org-cycle-hook
    org-mode-hook
    full-gtd-horizons--map-fold-states
    full-gtd-map--anchor-history
    minor-mode-map-alist
    face-list
    buffer-list)
  "Globals whose `length' is printed either side of the refresh.
Every entry is a list-shaped global that a renderer could plausibly append to.")

(defun leak-symbols--keymap-value-p (sym)
  "Non-nil when SYM's value is a keymap (vector/hash-table/keymap shapes)."
  (and (boundp sym)
       (let ((v (symbol-value sym)))
         (and v (keymapp v)))))

(defun leak-symbols--snap ()
  "Snapshot global state into a plist."
  (let ((symbols '())
        (keymap-syms '())
        (faces 0)
        (keymaps 0))
    (mapatoms
     (lambda (sym)
       (push (symbol-name sym) symbols)
       (when (leak-symbols--keymap-value-p sym)
         (setq keymaps (1+ keymaps))
         (push (symbol-name sym) keymap-syms))
       (when (facep sym)
         (setq faces (1+ faces)))))
    (list :symbols symbols
          :keymap-syms keymap-syms
          :keymaps keymaps
          :faces faces
          :minor-alist (length minor-mode-map-alist)
          :watched (mapcar (lambda (s)
                             (cons s (if (and (boundp s) (listp (symbol-value s)))
                                         (length (symbol-value s))
                                       'void)))
                           leak-symbols--watch))))

(defun leak-symbols--new (before after)
  "Names in list AFTER that are absent from list BEFORE."
  (let ((seen (make-hash-table :test 'equal))
        (out '()))
    (dolist (s before) (puthash s t seen))
    (dolist (s after)
      (unless (gethash s seen) (push s out)))
    (nreverse out)))

(defun leak-symbols--grow (before after)
  "Watched entries whose length changed between BEFORE and AFTER."
  (let ((out '()))
    (dolist (b (plist-get before :watched))
      (let ((a (cdr (assoc (car b) (plist-get after :watched)))))
        (unless (equal a (cdr b))
          (push (list (car b) (cdr b) a) out))))
    (nreverse out)))

(defun leak-symbols--report (label before after)
  "Print the difference between BEFORE and AFTER under LABEL."
  (let ((new-syms (leak-symbols--new (plist-get before :symbols)
                                     (plist-get after :symbols)))
        (new-maps (leak-symbols--new (plist-get before :keymap-syms)
                                     (plist-get after :keymap-syms))))
    (princ (format "\n== %s\n" label))
    (princ (format "   symbols      %d -> %d  (+%d)\n"
                   (length (plist-get before :symbols))
                   (length (plist-get after :symbols))
                   (length new-syms)))
    (princ (format "   keymap-valued symbols %d -> %d  (+%d)\n"
                   (plist-get before :keymaps)
                   (plist-get after :keymaps)
                   (length new-maps)))
    (princ (format "   faces        %d -> %d\n"
                   (plist-get before :faces)
                   (plist-get after :faces)))
    (princ (format "   minor-mode-map-alist %d -> %d\n"
                   (plist-get before :minor-alist)
                   (plist-get after :minor-alist)))
    (dolist (g (leak-symbols--grow before after))
      (princ (format "   grew: %-34s %s -> %s\n"
                     (nth 0 g) (nth 1 g) (nth 2 g))))
    (when new-syms
      (princ "   new symbols (first 30):\n")
      (let ((n 0))
        (dolist (s new-syms)
          (when (< n 30)
            (princ (format "     %s\n" s))
            (setq n (1+ n))))))
    (when new-maps
      (princ "   new KEYMAP symbols (first 30):\n")
      (let ((n 0))
        (dolist (s new-maps)
          (when (< n 30)
            (princ (format "     %s\n" s))
            (setq n (1+ n))))))
    ;; The heap shape, so this can be read beside dev/leak/leak-attrib.el.
    (princ (format "   heap now: vector-slots %.2fMB  conses %.2fMB\n"
                   (leak-heap-kind-mb 'vector-slots)
                   (leak-heap-kind-mb 'conses)))))

(let ((dir (make-temp-file "fgtd-symbols-" t)))
  (setq full-gtd-init-base-directory dir)
  (with-temp-file (expand-file-name "action.org" dir)
    (insert "#+TITLE: Actions\n\n* TODO Write the story\n"
            ":PROPERTIES:\n:ID:       a1\n:L3_AREA:  Work\n:END:\n")))

(require 'full-gtd-horizons)

(let ((before nil)
      (buf nil))
  (setq buf (get-buffer-create "*Full-GTD Horizon View*"))
  (switch-to-buffer buf)
  ;; One warm-up view so first-call costs (org-mode setup, face creation,
  ;; autoloads) land in BEFORE rather than being counted as growth.
  (full-gtd-horizons--view)
  (setq before (leak-symbols--snap))
  (dotimes (_ leak-symbols-n)
    (full-gtd-horizons--view))
  (let ((after (leak-symbols--snap)))
    (leak-symbols--report (format "after %d refreshes" leak-symbols-n)
                          before after)
    ;; Second phase: kill the buffer, then refresh again.  A global accumulator
    ;; keeps climbing from the elevated level; a buffer-held one restarts.
    (kill-buffer buf)
    (garbage-collect)
    (setq buf (get-buffer-create "*Full-GTD Horizon View*"))
    (switch-to-buffer buf)
    (let ((killed (leak-symbols--snap)))
      (dotimes (_ leak-symbols-n)
        (full-gtd-horizons--view))
      (leak-symbols--report (format "killed + %d more refreshes" leak-symbols-n)
                            killed (leak-symbols--snap)))))

;;; leak-symbols.el ends here
