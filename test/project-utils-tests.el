;;; project-utils-tests.el --- Stories for projects, archiving and the project view  -*- lexical-binding: t; -*-

;;; Commentary:

;; Everything here is about a project as a person sees it: its actions, whether
;; it may be put away, what the archive keeps.  Archiving is the only operation
;; here that deletes, so the stories read the files afterwards, not the error.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'support-tests)

(defun project-utils-tests--action-file (&rest entries)
  "Return org text for action.org holding ENTRIES.
Each entry is a list (TITLE PROJECT TODO).  PROJECT may be nil; TODO
is the keyword at the front of the heading."
  (mapconcat (lambda (entry)
               (let ((title (nth 0 entry))
                     (project (nth 1 entry))
                     (todo (nth 2 entry)))
                 (concat "* "
                         (if todo (concat todo " ") "")
                         title "\n"
                         ":PROPERTIES:\n"
                         ":ID: " (replace-regexp-in-string " " "-" (downcase title)) "\n"
                         (if project (format ":PROJECT: %s\n" project) "")
                         ":END:\n")))
             entries
             "\n"))

;;;; Which actions belong to a project

(ert-gwt-deftest
  ;; A project name is matched against the whole semicolon list, so an
  ;; action shared with another project is listed under both.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir `(("action.org"
            . ,(project-utils-tests--action-file
                '("Draft the copy" "Website Redesign; Marketing" "TODO")
                '("Book the venue" "Marketing" "TODO")
                '("Water the plants" nil "TODO"))))))
  (:when (project-utils-tests--titles dir "Website Redesign"))
  (:then (equal ert-gwt--when-value '("Draft the copy")))
  (:then (equal (project-utils-tests--titles dir "Marketing")
                '("Draft the copy" "Book the venue")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A project nobody has used has nothing in it, and an untouched base
  ;; directory is an answer rather than an error.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize))
  (:when (full-gtd-project-utils--collect-project-entries "Nowhere"))
  (:then (null ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

(defun project-utils-tests--titles (dir project)
  "Return the headlines of PROJECT's actions under DIR."
  (let ((full-gtd-init-base-directory dir))
    (mapcar (lambda (entry) (nth 0 entry))
            (full-gtd-project-utils--collect-project-entries project))))

;;;; Putting a finished project away

(ert-gwt-deftest
  ;; A project whose actions are all done goes to the archive with its
  ;; heading intact, and leaves action.org.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (archive (expand-file-name "archive.org" dir)))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir `(("action.org"
            . ,(project-utils-tests--action-file
                '("Draft the copy" "Website Redesign" "DONE")
                '("Keep the light on" "Other" "TODO"))))))
  (:when (full-gtd-project-utils--archive-project "Website Redesign"))
  (:then (support-tests--contains-p archive "^\\* Website Redesign"))
  (:then (support-tests--contains-p archive "Draft the copy"))
  (:then (support-tests--lacks-p action "Draft the copy"))
  (:then (support-tests--contains-p action "Keep the light on"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; One action still open is enough to keep the whole project out of the
  ;; archive: nothing is half moved.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (archive (expand-file-name "archive.org" dir))
           (support-tests--caught-error nil))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir `(("action.org"
            . ,(project-utils-tests--action-file
                '("Draft the copy" "Website Redesign" "DONE")
                '("Send the deck" "Website Redesign" "TODO"))))))
  (:when (support-tests--catch
           (full-gtd-project-utils--archive-project "Website Redesign")))
  (:then (eq ert-gwt--when-value 'error))
  (:then (support-tests--contains-p action "Draft the copy"))
  (:then (support-tests--contains-p action "Send the deck"))
  (:then (support-tests--lacks-p archive "Draft the copy"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; An action shared with another project is not this project's alone to
  ;; archive, even when it is done.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (support-tests--caught-error nil))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir `(("action.org"
            . ,(project-utils-tests--action-file
                '("Book the venue" "Website Redesign; Marketing" "DONE"))))))
  (:when (support-tests--catch
           (full-gtd-project-utils--archive-project "Website Redesign")))
  (:then (eq ert-gwt--when-value 'error))
  (:then (support-tests--contains-p action "Book the venue"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Archiving a project that has no actions says so instead of quietly
  ;; creating an empty heading in the archive.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (archive (expand-file-name "archive.org" dir))
           (support-tests--caught-error nil))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir `(("action.org"
            . ,(project-utils-tests--action-file
                '("Water the plants" nil "TODO"))))))
  (:when (support-tests--catch
           (full-gtd-project-utils--archive-project "Website Redesign")))
  (:then (eq ert-gwt--when-value 'error))
  (:then (support-tests--lacks-p archive "Water the plants"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; What the project list counts

(ert-gwt-deftest
  ;; The statistics row counts every action of the project, splits it into
  ;; done and not done, and remembers the horizon text the actions carry.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir '(("action.org"
            . "* DONE Draft the copy\n:PROPERTIES:\n:ID: s1\n:PROJECT: Website Redesign\n:L6_PURPOSE: Tell the story\n:END:\n\n* TODO Send the deck\n:PROPERTIES:\n:ID: s2\n:PROJECT: Website Redesign\n:END:\n\n* TODO Water the plants\n:PROPERTIES:\n:ID: s3\n:END:\n"))))
  (:when (full-gtd-project-utils--collect-project-statistics))
  (:then (equal (cdr (assoc "Website Redesign" ert-gwt--when-value))
                '(2 1 1 "Tell the story" nil nil nil nil)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Actions that belong to no project yet

(ert-gwt-deftest
  ;; Only loose actions that still need doing are offered for planning;
  ;; a done one and a project's one are not loose work.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir `(("action.org"
            . ,(project-utils-tests--action-file
                '("Water the plants" nil "TODO")
                '("Old chore" nil "DONE")
                '("Draft the copy" "Website Redesign" "TODO"))))))
  (:when (mapcar (lambda (entry) (nth 0 entry))
                 (full-gtd-project-utils--collect-no-project-actions)))
  (:then (equal ert-gwt--when-value '("Water the plants")))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The project task view

(ert-gwt-deftest
  ;; Opening a project shows its actions in a read-only table titled with
  ;; the project's name, and nothing may be typed into it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (buffer-name "*Full-GTD Project: Website Redesign*"))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir `(("action.org"
            . ,(project-utils-tests--action-file
                '("Draft the copy" "Website Redesign" "TODO"))))))
  (:when (full-gtd-project-utils--show-project-tasks "Website Redesign"))
  (:then (equal (buffer-name) buffer-name))
  (:then (with-current-buffer buffer-name
           (string-match-p "Draft the copy" (buffer-string))))
  (:then (with-current-buffer buffer-name buffer-read-only))
  (:then (with-current-buffer buffer-name full-gtd-project-utils-view-mode))
  (:cleanup (support-tests--cleanup-buffers (list buffer-name))
            (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; An empty project still opens, and says so rather than showing a
  ;; heading with no rows.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (buffer-name "*Full-GTD Project: Nowhere*"))
    (full-gtd-init-initialize))
  (:when (full-gtd-project-utils--show-project-tasks "Nowhere"))
  (:then (with-current-buffer buffer-name
           (string-match-p "(No entries)" (buffer-string))))
  (:cleanup (support-tests--cleanup-buffers (list buffer-name))
            (support-tests--remove-dir dir)))

(provide 'project-utils-tests)

;;; project-utils-tests.el ends here
