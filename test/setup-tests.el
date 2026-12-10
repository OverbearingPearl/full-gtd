;;; setup-tests.el --- Stories for starting the system up  -*- lexical-binding: t; -*-

;;; Commentary:

;; Initializing creates the five files a person works in, and it must be
;; safe to run again: what is already there stays.  The stories with
;; existing files therefore write them before initializing and then ask

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'support-tests)

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)))
  (:when (full-gtd-init-initialize))
  (:then (file-directory-p dir))
  (:then (file-exists-p (expand-file-name "inbox.org" dir)))
  (:then (file-exists-p (expand-file-name "reference.org" dir)))
  (:then (file-exists-p (expand-file-name "someday.org" dir)))
  (:then (file-exists-p (expand-file-name "action.org" dir)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir)))
    (full-gtd-init-initialize)
    (support-tests--write-files dir '(("inbox.org" . "* Existing task\n"))))
  (:when (full-gtd-init-initialize))
  (:then (support-tests--contains-p inbox "\\* Existing task"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir)))
    (support-tests--write-files dir '(("inbox.org" . "* Existing task\n"))))
  (:when (full-gtd-init-initialize))
  (:then (file-exists-p inbox))
  (:then (support-tests--contains-p inbox "\\* Existing task"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           (reference (expand-file-name "reference.org" dir)))
    (support-tests--write-files
     dir '(("inbox.org" . "* Task one\n* Task two\n")
           ("reference.org" . "* Existing reference\n"))))
  (:when (full-gtd-init-initialize))
  (:then (support-tests--contains-p inbox "\\* Task one"))
  (:then (support-tests--contains-p inbox "\\* Task two"))
  (:then (support-tests--contains-p reference "\\* Existing reference"))
  (:cleanup (support-tests--remove-dir dir)))

(provide 'setup-tests)

;;; setup-tests.el ends here
