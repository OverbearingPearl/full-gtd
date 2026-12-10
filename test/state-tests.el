;;; state-tests.el --- Stories for the full-gtd-state layer  -*- lexical-binding: t; -*-

;;; Commentary:

;; `full-gtd-state' is the only place that touches the files on disk, so
;; every story here puts a directory in :given, acts through one of the
;; three macros in :when, and then reads the files back.  What a story

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd-state)
(require 'support-tests)

;;;; Writing through a file buffer

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))))
  (:when (full-gtd-state--with-file-buffer "action.org"
           (insert "* TODO Test\n")))
  (:then (file-exists-p action))
  (:then (support-tests--contains-p action "\\* TODO Test"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Transactions

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir)))
    (support-tests--write-files dir '(("action.org" . "* TODO Before\n"))))
  (:when (full-gtd-state--with-transaction '("action.org")
           (full-gtd-state--with-file-buffer "action.org"
             (goto-char (point-max))
             (insert "* TODO After\n"))))
  (:then (support-tests--contains-p action "\\* TODO After"))
  (:then (support-tests--contains-p action "\\* TODO Before"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir)))
    (support-tests--write-files dir '(("action.org" . "* TODO Original\n"))))
  (:when (condition-case nil
             (full-gtd-state--with-transaction '("action.org")
               (full-gtd-state--with-file-buffer "action.org"
                 (goto-char (point-max))
                 (insert "* TODO Modified\n")
                 (error "Simulated failure")))
           (error 'signalled)))
  (:then (eq ert-gwt--when-value 'signalled))
  (:then (support-tests--contains-p action "\\* TODO Original"))
  (:then (not (support-tests--contains-p action "\\* TODO Modified")))
  (:then (not (get-file-buffer action)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir)))
    (support-tests--write-files dir '(("action.org" . "* TODO Original\n"))))
  (:when (condition-case nil
             (full-gtd-state--with-transaction '("action.org")
               (full-gtd-state--with-file-buffer "action.org"
                 (goto-char (point-max))
                 (insert "* TODO Modified\n")
                 (signal 'quit nil)))
           (quit 'quit)))
  (:then (eq ert-gwt--when-value 'quit))
  (:then (support-tests--contains-p action "\\* TODO Original"))
  (:then (not (support-tests--contains-p action "\\* TODO Modified")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))))
  (:when (full-gtd-state--with-transaction '()
           'ran))
  (:then (eq ert-gwt--when-value 'ran))
  (:then (not (file-exists-p action)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Navigating to an entry

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Task 1\n:PROPERTIES:\n:ID: id-1\n:END:\n* TODO Task 2\n:PROPERTIES:\n:ID: id-2\n:END:\n"))))
  (:when (full-gtd-state--with-entry-at-id "id-2" "action.org"
           (buffer-substring-no-properties (line-beginning-position)
                                           (line-end-position))))
  (:then (equal ert-gwt--when-value "* TODO Task 2"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" . "* TODO Task\n:PROPERTIES:\n:ID: id-1\n:END:\n"))))
  ;; An id that is not in the file is an error, not a silent no-op.
  (:when (condition-case nil
             (full-gtd-state--with-entry-at-id "missing-id" "action.org"
               (ignore))
           (error 'not-found)))
  (:then (eq ert-gwt--when-value 'not-found))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Task 1\n:PROPERTIES:\n:ID: id-1\n:END:\n* TODO Task 2\n:PROPERTIES:\n:ID: id-2\n:END:\n"))))
  (:when (full-gtd-state--with-entry-at-id "id-2" "action.org"
           (cons (org-entry-get nil "ID")
                 (string-prefix-p "* TODO Task 2"
                                  (buffer-substring-no-properties
                                   (line-beginning-position)
                                   (line-end-position))))))
  (:then (equal (car ert-gwt--when-value) "id-2"))
  (:then (cdr ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Rolling back

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (created (expand-file-name "new.org" dir))
           (snapshot (full-gtd-state--snapshot "new.org")))
    (support-tests--write-files dir '(("new.org" . "* TODO Created\n"))))
  (:when (full-gtd-state--rollback (list snapshot)))
  (:then (not (file-exists-p created)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (ghost (expand-file-name "ghost.org" dir))
           (snapshot (full-gtd-state--snapshot "ghost.org"))))
  (:when (full-gtd-state--rollback (list snapshot)))
  (:then (not (file-exists-p ghost)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (snapshot (progn
                       (support-tests--write-files
                        dir '(("action.org" . "* TODO Original\n")))
                       (full-gtd-state--snapshot "action.org"))))
    (support-tests--write-files dir '(("action.org" . "* TODO Modified\n"))))
  (:when (full-gtd-state--rollback (list snapshot)))
  (:then (support-tests--contains-p action "\\* TODO Original"))
  (:then (not (get-file-buffer action)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (snapshot (progn
                       (support-tests--write-files
                        dir '(("action.org" . "* TODO Original\n")))
                       (full-gtd-state--snapshot "action.org")))
           (visiting (find-file-noselect action)))
    (with-current-buffer visiting
      (goto-char (point-max))
      (insert "dirty")
      (set-buffer-modified-p t)))
  (:when (full-gtd-state--rollback (list snapshot)))
  (:then (not (buffer-live-p visiting)))
  (:then (support-tests--contains-p action "\\* TODO Original"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The macros themselves

(ert-gwt-deftest
  (:when (macroexpand '(full-gtd-state--with-file-buffer "action.org"
                         (insert "x"))))
  (:then (consp ert-gwt--when-value))
  (:then (eq (car ert-gwt--when-value) 'let*)))

(ert-gwt-deftest
  (:when (macroexpand '(full-gtd-state--with-entry-at-id "test-id" "action.org"
                         (point))))
  (:then (consp ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (macroexpand '(full-gtd-state--with-transaction '("action.org")
                         (ignore))))
  (:then (consp ert-gwt--when-value))
  (:then (eq (car ert-gwt--when-value) 'let)))

(provide 'state-tests)

;;; state-tests.el ends here
