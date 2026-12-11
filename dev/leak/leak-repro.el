;;; leak-repro.el --- Measure growth in the horizon view -*- lexical-binding: t; -*-

;;
;; The user saw a 14GB Emacs and could not say which process it was.  The
;; test suite is ruled out by measurement: one batch process, ~103MB peak,
;; exits by itself.  This script measures the one path in full-gtd that
;; rewrites a buffer in a loop -- `full-gtd-horizons--view' -- because that
;; is the only shape that can grow without bound: each refresh allocates
;; markers and text properties and then `erase-buffer's the text.
;;
;;   N=1000 /usr/bin/time -l emacs -Q --batch -l full-gtd/dev/leak/leak-repro.el
;;
;; Measured on an otherwise empty tree, `heap' is live Lisp after a full GC
;; and `peakRSS' is the whole process as reported by `time -l':
;;
;;   N       0      50     200    800    2000
;;   heap    4.4    11.9   14.2   23.4   42.4   MB
;;   peakRSS 37.9   60.3   75.4   106.0  164.8  MB
;;   time    0.2    0.7    2.5    9.9    23.8   s
;;
;; This grows, and it grows roughly linearly, so it is a real leak in this
;; path rather than an artifact.  What it is not is a reproduction of 14GB:
;; heap rises ~19MB per 1000 refreshes, so reaching 14GB from zero would take
;; on the order of 7*10^5 refreshes at 11.8ms each -- about 2.3 hours of
;; uninterruptible redisplay.  A session that reached 14GB did not get there
;; from an idle timer; something has to be calling the view in a hot loop, or
;; the growth has a term this measurement does not include (a live window with
;; font-lock and a marker per line, where each refresh also re-fontifies).
;;
;; Compare peak RSS across N.  Flat was the hypothesis that would have
;; excluded this path; it is not flat, so the path is worth cutting.
;;

;;; Code:

(setq debug-on-error nil)

;; One line to find the tree, instead of the six lines every script in this
;; directory used to repeat for itself.
(load (expand-file-name "leak-heap.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defvar leak-repro-n (string-to-number (or (getenv "N") "0")))

(let ((dir (make-temp-file "fgtd-leak-" t)))
  (setq full-gtd-init-base-directory dir)
  (with-temp-file (expand-file-name "action.org" dir)
    (insert "#+TITLE: Actions\n\n* TODO Write the story\n"
            ":PROPERTIES:\n:ID:       a1\n:L3_AREA:  Work\n:END:\n")))

(defun leak-repro--report (label i)
  "Print LABEL, iteration I, the live heap and the RSS."
  (princ (format "%-9s i=%-6d heap=%.1fMB rss=%s buffers=%d\n"
                 label i
                 (leak-heap-total-mb (leak-heap-kinds))
                 (if-let* ((mb (leak-heap-rss-mb)))
                     (format "%.1fMB" mb)
                   "n/a")
                 (length (buffer-list)))))

(require 'full-gtd-horizons)

(leak-repro--report "start" 0)

;; The view reads the buffer it is called from and rewrites it there, so every
;; refresh happens in one live buffer: that is the shape under which a marker
;; chain could accumulate instead of dying with the buffer.
(switch-to-buffer (get-buffer-create "*Full-GTD Horizon View*"))

(let ((step (max 1 (/ leak-repro-n 4))))
  (dotimes (i leak-repro-n)
    (full-gtd-horizons--view)
    (when (zerop (% (1+ i) step))
      (leak-repro--report "at" (1+ i)))))

(leak-repro--report "end" leak-repro-n)

;;; leak-repro.el ends here
