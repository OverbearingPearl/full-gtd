;;; leak-ablation.el --- Is the surviving vector growth per refresh at all? -*- lexical-binding: t; -*-

;;
;; `dev/leak/leak-symbols.el' showed that 800 refreshes create NO new named global:
;; the symbol set, the set of keymap-valued symbols, the face count and
;; `minor-mode-map-alist' were all constant.  So the accumulator is not a
;; "new keymap per refresh" -- that hypothesis is dead.  What still climbs is
;; the anonymous `vector-slots' kind of the heap, and it survives
;; `kill-buffer'.
;;
;; This script separates three things that the refresh loop does at once:
;;
;;   A  refresh an existing buffer N times        (the effect under test)
;;   B  create + kill N fresh buffers, no refresh (buffer churn alone)
;;   C  kill + recreate the view buffer, refresh  (refresh on a fresh buffer)
;;
;; If A grows and B does not, the growth is per-refresh state.  If A and C grow
;; at the same rate, the growth is independent of the buffer's history.  If B
;; grows, nothing about horizons is implicated at all.
;;
;;   N=300 emacs -Q --batch -l full-gtd/dev/leak/leak-ablation.el
;;
;; Measured: A and C grow at the same rate (~10KB per refresh on `vector-slots'),
;; B does not grow at all, and D leaves every byte of it in place.

;;; Code:

(setq debug-on-error nil)

(load (expand-file-name "leak-heap.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defvar leak-ablation-n (string-to-number (or (getenv "N") "300")))

(defun leak-ablation-run (label n thunk)
  "Run THUNK N times, printing the vector/conses delta under LABEL."
  (garbage-collect)
  (let ((v0 (leak-heap-kind-mb 'vector-slots))
        (c0 (leak-heap-kind-mb 'conses)))
    (dotimes (_ n) (funcall thunk))
    (garbage-collect)
    (let ((v1 (leak-heap-kind-mb 'vector-slots))
          (c1 (leak-heap-kind-mb 'conses)))
      (princ (format "%-34s vector %6.2f -> %6.2f (%+6.2f)  conses %6.2f -> %6.2f (%+6.2f)\n"
                     label v0 v1 (- v1 v0) c0 c1 (- c1 c0))))))

(let ((dir (make-temp-file "fgtd-ablation-" t))
      (n leak-ablation-n))
  (setq full-gtd-init-base-directory dir)
  (with-temp-file (expand-file-name "action.org" dir)
    (insert "#+TITLE: Actions\n\n* TODO Write the story\n"
            ":PROPERTIES:\n:ID:       a1\n:L3_AREA:  Work\n:END:\n"))
  (require 'full-gtd-horizons)
  (princ (format "\nN=%d\n" n))

  (switch-to-buffer (get-buffer-create "*Full-GTD Horizon View*"))
  (full-gtd-horizons--view)             ; warm-up, excluded from every arm

  ;; B first: it must not see a buffer that A has already filled.
  (leak-ablation-run "B  new+kill buffer, no refresh"
                     n
                     (lambda ()
                       (let ((b (generate-new-buffer "tmp")))
                         (with-current-buffer b (insert "hello"))
                         (kill-buffer b))))

  (leak-ablation-run "A  refresh existing buffer"
                     n
                     (lambda () (full-gtd-horizons--view)))

  (leak-ablation-run "C  kill+recreate buffer, refresh"
                     n
                     (lambda ()
                       (when (get-buffer "*Full-GTD Horizon View*")
                         (kill-buffer "*Full-GTD Horizon View*"))
                       (switch-to-buffer
                        (get-buffer-create "*Full-GTD Horizon View*"))
                       (full-gtd-horizons--view)))

  ;; D: the buffer dies and nothing else happens.  Whatever is left after GC is
  ;; resident state, and this is the cleanest statement of "does it come back".
  (kill-buffer "*Full-GTD Horizon View*")
  (garbage-collect)
  (princ (format "D  after final kill+GC              vector %6.2f MB  conses %6.2f MB\n"
                 (leak-heap-kind-mb 'vector-slots)
                 (leak-heap-kind-mb 'conses))))

;;; leak-ablation.el ends here
