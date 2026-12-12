;;; review-point-tests.el --- Stories for the review commands at point  -*- lexical-binding: t; -*-

;;; Commentary:

;; The row under point names an entry and the commands act on it.  These
;; stories fix that row with a stub, then let the command work on disk, so
;; what is observed is the file the user would keep.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'full-gtd-review)
(require 'support-tests)

(defun review-point-tests--row (id file)
  "Return a stub for `full-gtd-review--get-entry-at-point' naming ID and FILE."
  (lambda () (cons id file)))

;;;; Completing the task under point

(ert-gwt-deftest
  ;; A task with no project is not worth keeping: completing it deletes the
  ;; entry outright instead of leaving a DONE line in the file.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (files (support-tests--write-files
                   dir
                   (list (cons "action.org"
                               (concat "* TODO Delete me\n"
                                       ":PROPERTIES:\n"
                                       ":ID: t1\n"
                                       ":END:\n")))))))
  (:when
   (cl-letf (((symbol-function 'full-gtd-review--get-entry-at-point)
              (review-point-tests--row "t1" "action.org"))
             ((symbol-function 'full-gtd-review--next-row) #'ignore)
             ((symbol-function 'full-gtd-review--refresh-view) #'ignore))
     (full-gtd-review--complete-task-at-point)
     (support-tests--contents (expand-file-name "action.org" dir))))
  (:then (null (string-match-p "Delete me" ert-gwt--when-value)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A task with a project stays in the file: it is marked DONE and its
  ;; project property is left alone.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (files (support-tests--write-files
                   dir
                   (list (cons "action.org"
                               (concat "* TODO Keep me\n"
                                       ":PROPERTIES:\n"
                                       ":ID: t2\n"
                                       ":PROJECT: Alpha\n"
                                       ":END:\n")))))))
  (:when
   (cl-letf (((symbol-function 'full-gtd-review--get-entry-at-point)
              (review-point-tests--row "t2" "action.org"))
             ((symbol-function 'full-gtd-review--next-row) #'ignore)
             ((symbol-function 'full-gtd-review--refresh-view) #'ignore))
     (full-gtd-review--complete-task-at-point)
     (list (support-tests--contents (expand-file-name "action.org" dir))
           (full-gtd-review--get-property-by-id "t2" "action.org" "PROJECT"))))
  (:then (and (string-match-p "DONE Keep me" (nth 0 ert-gwt--when-value)) t))
  (:then (equal (nth 1 ert-gwt--when-value) "Alpha"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Archiving needs a project under point

(ert-gwt-deftest
  ;; Archiving reads the project off the row under point.  On a task row
  ;; there is none, and the command refuses rather than guessing a name.
  (:when
   (condition-case err
       (cl-letf (((symbol-function 'full-gtd-review--get-project-at-point)
                  #'ignore))
         (full-gtd-review--archive-project-at-point)
         nil)
     (error (car err))))
  (:then (eq ert-gwt--when-value 'error)))

(provide 'review-point-tests)

;;; review-point-tests.el ends here
