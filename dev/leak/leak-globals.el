;;; leak-globals.el --- Which global container holds the per-refresh vector growth? -*- lexical-binding: t; -*-

;;
;; `dev/leak/leak-symbols.el' proved the refresh creates no new *named* global and
;; doesn't touch the face or keymap counts, and `dev/leak/leak-ablation.el' proved the
;; growth is per-refresh and survives `kill-buffer'.  That leaves one shape
;; unexamined: a global whose value is a **hash-table or vector** that grows in
;; place.  Such a container holds its slots in `vector-slots' on the heap and
;; stays reachable from its symbol, so it is invisible to a symbol-set diff and
;; to a `length'-of-list watch.
;;
;; This script snapshots every bound global whose value is a vector, hash-table
;; or char-table, records its size, and diffs the sizes after N refreshes and
;; again after the buffer is killed.  The winner is the holder.
;;
;;   N=400 emacs -Q --batch -l full-gtd/dev/leak/leak-globals.el
;;
;; Measured at N=400: exactly two containers grow, both org's --
;; `org-fold-core--property-symbol-cache' (+6000, 15 per refresh) and
;; `org-persist--associated-buffer-cache' (+1200, 3 per refresh).  Their keys
;; are (BUFFER . FOLD-TYPE), and nothing removes them when the buffer dies,
;; which is why killing the view buffer returns none of the vector growth.

;;; Code:

(setq debug-on-error nil)

(load (expand-file-name "leak-heap.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(defvar leak-globals-n (string-to-number (or (getenv "N") "400")))

(let ((dir (make-temp-file "fgtd-globals-" t))
      (n leak-globals-n))
  (setq full-gtd-init-base-directory dir)
  (with-temp-file (expand-file-name "action.org" dir)
    (insert "#+TITLE: Actions\n\n* TODO Write the story\n"
            ":PROPERTIES:\n:ID:       a1\n:L3_AREA:  Work\n:END:\n"))
  (require 'full-gtd-horizons)
  (princ (format "\nN=%d\n" n))

  (switch-to-buffer (get-buffer-create "*Full-GTD Horizon View*"))
  (full-gtd-horizons--view)               ; warm-up
  (garbage-collect)
  (let ((before (leak-heap-containers)))
    (princ (format "   containers tracked: %d\n" (length before)))
    (princ (format "   heap: vector-slots %.2fMB  conses %.2fMB\n"
                   (leak-heap-kind-mb 'vector-slots)
                   (leak-heap-kind-mb 'conses)))
    (dotimes (_ n) (full-gtd-horizons--view))
    (garbage-collect)
    (leak-heap-print-container-diff before (leak-heap-containers)
                                    (format "after %d refreshes" n))
    (princ (format "   heap: vector-slots %.2fMB  conses %.2fMB\n"
                   (leak-heap-kind-mb 'vector-slots)
                   (leak-heap-kind-mb 'conses)))

    ;; Kill and let GC settle: a container reachable only from the buffer is
    ;; gone by now; a global's growth is still visible in the heap figure.
    (kill-buffer "*Full-GTD Horizon View*")
    (garbage-collect)
    (princ "\n== after kill-buffer + GC\n")
    (princ (format "   heap: vector-slots %.2fMB  conses %.2fMB\n"
                   (leak-heap-kind-mb 'vector-slots)
                   (leak-heap-kind-mb 'conses)))))

;;; leak-globals.el ends here
