;;; todo-keywords-tests.el --- Stories for custom org-todo-keywords  -*- lexical-binding: t; -*-

;;; Commentary:

;; The person is free to choose their own todo keywords: uppercase,
;; lowercase, or several sequences with their own names.  Every story
;; here binds the keywords first and then asks whether the reader saw

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'support-tests)

;;;; A keyword, not a tag

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (org-todo-keywords '((sequence "TODO" "DOING" "DONE")))
           (action (expand-file-name "action.org" dir)))
    (support-tests--write-files
     dir '(("action.org"
            . "* TODO Office :office:
:PROPERTIES:
:ID: t1
:END:
* DOING Home :home:
:PROPERTIES:
:ID: t2
:END:
* DONE Finished :done-ctx:
:PROPERTIES:
:ID: t3
:END:
"))))
  (:when (full-gtd-core-collect-contexts action))
  (:then (member "@office" ert-gwt--when-value))
  (:then (member "@home" ert-gwt--when-value))
  (:then (null (member "@done-ctx" ert-gwt--when-value)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A tag that happens to spell a keyword -- :DOING: -- is still a
  ;; keyword, so it must not turn into a context to choose from.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (org-todo-keywords '((sequence "TODO" "DOING" "DONE"))))
    (support-tests--write-files
     dir '(("action.org"
            . "* TODO Task :office:
:PROPERTIES:
:ID: t1
:END:
* DOING Another :DOING:
:PROPERTIES:
:ID: t2
:END:
"))))
  (:when (full-gtd-domain--collect-context-candidates))
  (:then (member "@office" ert-gwt--when-value))
  (:then (null (member "@DOING" ert-gwt--when-value)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Lowercase and multi-sequence

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (org-todo-keywords '((sequence "todo" "doing" "done")
                               (sequence "waiting" "cancelled")))
           (action (expand-file-name "action.org" dir)))
    (support-tests--write-files
     dir '(("action.org"
            . "* todo Office :office:
:PROPERTIES:
:ID: t1
:END:
* waiting Home :home:
:PROPERTIES:
:ID: t2
:END:
* done Finished :alex:
:PROPERTIES:
:ID: t3
:END:
"))))
  (:when (full-gtd-core-collect-contexts action))
  (:then (member "@office" ert-gwt--when-value))
  (:then (member "@home" ert-gwt--when-value))
  (:then (null (member "@alex" ert-gwt--when-value)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The default keyword to start from

(ert-gwt-deftest
  (:given ((org-not-done-keywords '("NEXT"))
           (org-done-keywords '("DONE"))))
  (:when (full-gtd-core--default-todo-keyword))
  (:then (string= ert-gwt--when-value "NEXT")))

(ert-gwt-deftest
  ;; With no workflow configured at all, the reader still has to offer
  ;; something, so it falls back to the name everyone recognises.
  (:given ((org-not-done-keywords nil)))
  (:when (full-gtd-core--default-todo-keyword))
  (:then (string= ert-gwt--when-value "TODO")))

(provide 'todo-keywords-tests)

;;; todo-keywords-tests.el ends here
