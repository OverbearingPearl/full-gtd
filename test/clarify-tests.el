;;; clarify-tests.el --- Stories for clarifying what came in  -*- lexical-binding: t; -*-

;;; Commentary:

;; Clarifying is the step between an entry arriving in the inbox and it
;; being routed somewhere.  The person presses a destination key and may
;; be asked for a better title and some notes first.  Every story here

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'support-tests)

;;;; A destination without clarifying

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (reference (expand-file-name "reference.org" dir))
           ((symbol-function 'full-gtd-inbox--read-destination-key)
            (lambda (_headline) ?r))
           ((symbol-function 'full-gtd-inbox--clarify-entry)
            (lambda (_headline &optional _notes)
              (error "Clarify must not run when the person skips it"))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir '(("inbox.org" . "* Raw task\n:PROPERTIES:\n:ID: c1\n:END:\n"))))
  (:when (full-gtd-process-inbox))
  (:then (support-tests--contains-p reference "\\* Raw task"))
  (:then (support-tests--inbox-empty-p dir))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Clarifying, then choosing the destination

(ert-gwt-deftest
  ;; The person says c to clarify and t to trash: the clarified title is
  ;; theirs to keep, but a trashed idea takes it away with it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (reference (expand-file-name "reference.org" dir))
           (keys (list ?c ?t))
           ((symbol-function 'full-gtd-inbox--read-destination-key)
            (lambda (_headline) (pop keys)))
           ((symbol-function 'full-gtd-inbox--clarify-entry)
            (lambda (_headline &optional _notes)
              (cons "Worse idea" "Actually terrible")))
           ((symbol-function 'full-gtd-inbox--collect-action-attrs)
            (lambda (&optional _buffer _context _project)
              (error "Trash must not collect action attributes"))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir '(("inbox.org" . "* Bad idea\n:PROPERTIES:\n:ID: c2\n:END:\n"))))
  (:when (full-gtd-process-inbox))
  (:then (support-tests--inbox-empty-p dir))
  (:then (support-tests--lacks-p reference "Worse idea"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (keys (list ?c ?a))
           ((symbol-function 'full-gtd-inbox--read-destination-key)
            (lambda (_headline) (pop keys)))
           ((symbol-function 'full-gtd-inbox--clarify-entry)
            (lambda (_headline &optional _notes)
              (cons "Clear action" "Important notes")))
           ((symbol-function 'full-gtd-inbox--collect-action-attrs)
            (lambda (&optional _buffer _context _project)
              '((context . "@office") (schedule . "") (deadline . "")
                (delegate . "") (project . "")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir '(("inbox.org" . "* Vague task\n:PROPERTIES:\n:ID: c3\n:END:\n"))))
  (:when (full-gtd-process-inbox))
  (:then (support-tests--contains-p action "\\* TODO Clear action"))
  (:then (support-tests--contains-p action "Important notes"))
  (:then (support-tests--contains-p action ":office:"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Pressing c twice, the second time erasing the default text, is how
  ;; a person clears notes they no longer want.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (reference (expand-file-name "reference.org" dir))
           (keys (list ?c ?c ?r))
           (first t)
           ((symbol-function 'full-gtd-inbox--read-destination-key)
            (lambda (_headline) (pop keys)))
           ((symbol-function 'full-gtd-inbox--clarify-entry)
            (lambda (_headline &optional _notes)
              (if first
                  (progn (setq first nil) (cons nil "Old note"))
                (cons nil ""))))
           ((symbol-function 'full-gtd-inbox--collect-action-attrs)
            (lambda (&optional _buffer _context _project)
              '((context . "") (schedule . "") (deadline . "")
                (delegate . "") (project . "")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir '(("inbox.org" . "* Task\n:PROPERTIES:\n:ID: c7\n:END:\n"))))
  (:when (full-gtd-process-inbox))
  (:then (support-tests--lacks-p reference "Old note"))
  (:then (support-tests--inbox-empty-p dir))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Interrupting

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           (support-tests--caught-error nil)
           ((symbol-function 'full-gtd-inbox--read-destination-key)
            (lambda (_headline) ?c))
           ((symbol-function 'full-gtd-inbox--clarify-entry)
            (lambda (_headline &optional _notes) (signal 'quit nil))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir '(("inbox.org" . "* Task to clarify\n:PROPERTIES:\n:ID: c4\n:END:\n"))))
  (:when (support-tests--catch (full-gtd-process-inbox)))
  (:then (eq support-tests--caught-error 'quit))
  (:then (support-tests--contains-p inbox "\\* Task to clarify"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           (support-tests--caught-error nil)
           ((symbol-function 'full-gtd-inbox--read-destination-key)
            (lambda (_headline) (signal 'quit nil)))
           ((symbol-function 'full-gtd-inbox--clarify-entry)
            (lambda (_headline &optional _notes) (cons "Better title" nil))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir '(("inbox.org" . "* Task to route\n:PROPERTIES:\n:ID: c5\n:END:\n"))))
  (:when (support-tests--catch (full-gtd-process-inbox)))
  (:then (eq support-tests--caught-error 'quit))
  (:then (support-tests--contains-p inbox "\\* Task to route"))
  (:cleanup (support-tests--remove-dir dir)))

(provide 'clarify-tests)

;;; clarify-tests.el ends here
