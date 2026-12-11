;;; leak-attrib.el --- Name the Lisp objects that outlive a killed view buffer -*- lexical-binding: t; -*-

;;
;; `dev/leak/leak-repro.el' shows the horizon view growing under repeated
;; refreshes and shows that killing the view buffer returns only part of it.
;; This script answers the next question: which kind of Lisp object, and does
;; the growth survive the buffer at all.
;;
;;   N=800 /usr/bin/time -l emacs -Q --batch -l full-gtd/dev/leak/leak-attrib.el
;;
;; It prints the live heap split by object kind after each step, because the
;; split names the holder directly: conses means lists (governor/cache), a
;; `marker' entry means markers chained into a live buffer, `intervals' means
;; text properties, `vector-slots' means a table.  Bisecting variables one at a
;; time would only re-derive this.
;;
;; Measured at N=800 on an empty tree: intervals rises 4.45MB and returns to
;; zero when the buffer is killed (so it is the buffer's own current text, not a
;; leak), conses rises 6.78MB and returns most of itself, and `vector-slots'
;; rises 5.58MB and returns none of itself -- that is the part held by a global.

;;; Code:

(setq debug-on-error nil)

(load (expand-file-name "leak-heap.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defvar leak-attrib-n (string-to-number (or (getenv "N") "800")))

(let ((dir (make-temp-file "fgtd-attrib-" t)))
  (setq full-gtd-init-base-directory dir)
  (with-temp-file (expand-file-name "action.org" dir)
    (insert "#+TITLE: Actions\n\n* TODO Write the story\n"
            ":PROPERTIES:\n:ID:       a1\n:L3_AREA:  Work\n:END:\n")))

(require 'full-gtd-horizons)

(let ((base (leak-heap-print-kinds "baseline"))
      (step (max 1 (/ leak-attrib-n 4)))
      (buf nil))
  (setq buf (get-buffer-create "*Full-GTD Horizon View*"))
  (switch-to-buffer buf)
  (dotimes (i leak-attrib-n)
    (full-gtd-horizons--view)
    (when (zerop (% (1+ i) step))
      (princ (format "   .. i=%d\n" (1+ i)))))
  (let ((after (leak-heap-print-kinds (format "after %d views" leak-attrib-n))))
    (leak-heap-print-kind-diff base after "views"))

  ;; Kill the buffer: whatever was held through the buffer's marker chain and
  ;; text properties must go here.  What stays is global.
  (kill-buffer buf)
  (garbage-collect)
  (let ((killed (leak-heap-print-kinds "after kill-buffer"))
        (base2 nil))
    (leak-heap-print-kind-diff base killed "kill-buffer")
    (garbage-collect)
    (setq base2 (leak-heap-kinds))

    ;; Reopen and refresh again: if a global accumulator is involved the second
    ;; round starts from the elevated level instead of from baseline.
    (setq buf (get-buffer-create "*Full-GTD Horizon View*"))
    (switch-to-buffer buf)
    (dotimes (_ leak-attrib-n)
      (full-gtd-horizons--view))
    (leak-heap-print-kind-diff base2
                               (leak-heap-print-kinds "after kill + N more")
                               "second round")))

;;; leak-attrib.el ends here
