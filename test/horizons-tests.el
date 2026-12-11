;;; horizons-tests.el --- Stories for horizons: levels, projects, star map  -*- lexical-binding: t; -*-

;;; Commentary:

;; Horizons live on actions, not on a project record, so setting one writes
;; to every action of the project; and an action shared by two projects must
;; keep both horizons when either is edited.  The stories below pin that down.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'full-gtd-horizons)
(require 'support-tests)

(defun horizons-tests--action-file (&rest entries)
  "Return org text for action.org holding ENTRIES.
Each entry is (TITLE ID . PROPERTIES), where PROPERTIES is a list of
\(NAME . VALUE) pairs written as an org property drawer."
  (mapconcat
   (lambda (entry)
     (concat "* TODO " (nth 0 entry) "\n"
             ":PROPERTIES:\n"
             ":ID: " (nth 1 entry) "\n"
             (mapconcat (lambda (pair)
                          (format ":%s: %s\n" (car pair) (cdr pair)))
                        (nthcdr 2 entry)
                        "")
             ":END:\n"))
   entries
   "\n"))

(defun horizons-tests--count-lines (file regexp)
  "Return how many lines of FILE match REGEXP."
  (let ((count 0))
    (with-temp-buffer
      (insert-file-contents file)
      (goto-char (point-min))
      (while (re-search-forward regexp nil t)
        (setq count (1+ count))))
    count))

;;;; Translating a level

(ert-gwt-deftest
  ;; A person says "L4" by pressing 4; every level has exactly one
  ;; property name behind it, and a level nobody defined is a bug in the
  ;; caller rather than a horizon with no name.
  (:when (list (full-gtd-horizons--level-to-property 'area)
               (full-gtd-horizons--level-to-property 'goal)
               (full-gtd-horizons--level-to-property 'vision)
               (full-gtd-horizons--level-to-property 'purpose)
               (full-gtd-horizons--level-to-property 'principle)))
  (:then (equal ert-gwt--when-value
                '("L3_AREA" "L4_GOAL" "L5_VISION" "L6_PURPOSE" "L6_PRINCIPLE"))))

(ert-gwt-deftest
  ;; The completion index and the property name are not the same word:
  ;; asking for an unknown level says so instead of silently writing to a
  ;; property nobody reads.
  (:given ((support-tests--caught-error nil)))
  (:when (support-tests--catch
           (full-gtd-horizons--level-to-property 'someday)))
  (:then (eq support-tests--caught-error 'error)))

(ert-gwt-deftest
  ;; The same five levels map to the completion symbols the prompt uses,
  ;; so "principle" is not folded into "purpose" by accident.
  (:when (list (full-gtd-horizons--level-to-symbol 'area)
               (full-gtd-horizons--level-to-symbol 'goal)
               (full-gtd-horizons--level-to-symbol 'vision)
               (full-gtd-horizons--level-to-symbol 'purpose)
               (full-gtd-horizons--level-to-symbol 'principle)))
  (:then (equal ert-gwt--when-value '(l3 l4 l5 l6 principle))))

;;;; Sorting projects by how much of the chain they have

(ert-gwt-deftest
  ;; A project with no horizon at all is the one worth looking at first,
  ;; and it is called critical rather than partial.
  (:given ((projects (list (cons "Nowhere" (list 1 1 0 "" "" "" "" ""))))))
  (:when (full-gtd-horizons--classify-projects projects))
  (:then (equal (mapcar #'car (nth 0 ert-gwt--when-value)) '("Nowhere")))
  (:then (null (nth 1 ert-gwt--when-value))))

(ert-gwt-deftest
  ;; An area alone is progress but not alignment: it belongs to partial,
  ;; not to critical and not to aligned.
  (:given ((projects
            (list (cons "Somewhere" (list 1 1 0 "" "" "" "" "Work"))))))
  (:when (full-gtd-horizons--classify-projects projects))
  (:then (equal (mapcar #'car (nth 1 ert-gwt--when-value)) '("Somewhere")))
  (:then (null (nth 0 ert-gwt--when-value)))
  (:then (null (nth 2 ert-gwt--when-value))))

(ert-gwt-deftest
  ;; The whole chain present is alignment, and it is listed as aligned
  ;; rather than as multi-horizon.
  (:given ((projects (list (cons "Website" (support-tests--stats))))))
  (:when (full-gtd-horizons--classify-projects projects))
  (:then (equal (mapcar #'car (nth 2 ert-gwt--when-value)) '("Website")))
  (:then (null (nth 3 ert-gwt--when-value))))

(ert-gwt-deftest
  ;; A project serving two purposes is still aligned, but it is shown in
  ;; the multi-horizon group because the star map has to draw more than
  ;; one horizon line.
  (:given ((projects
            (list (cons "Website"
                        (support-tests--stats "Tell the story; Draw it"))))))
  (:when (full-gtd-horizons--classify-projects projects))
  (:then (equal (mapcar #'car (nth 3 ert-gwt--when-value)) '("Website")))
  (:then (null (nth 2 ert-gwt--when-value))))

(ert-gwt-deftest
  ;; A missing higher horizon outranks having several values at a lower
  ;; one: a project that is not fully aligned is never called multi,
  ;; because multi is a kind of aligned.
  (:given ((projects
            (list (cons "Website"
                        (list 2 1 1 "" "" "" "" "Work; Life"))))))
  (:when (full-gtd-horizons--classify-projects projects))
  (:then (equal (mapcar #'car (nth 1 ert-gwt--when-value)) '("Website")))
  (:then (null (nth 3 ert-gwt--when-value))))

;;;; Reading a project's horizon off its actions

(ert-gwt-deftest
  ;; There is no project record, so a project's horizon is whatever its
  ;; first action carrying that level says -- including through a shared
  ;; action, where the project is one name in a semicolon list.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1"
                    ("PROJECT" . "Web") ("L3_AREA" . "Work"))
                  '("Book the venue" "a2" ("PROJECT" . "Web; Marketing"))
                  '("Print the flyer" "a3"
                    ("PROJECT" . "Marketing") ("L3_AREA" . "Growth")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (list (full-gtd-horizons--get-project-horizon "Web" "L3_AREA")
               (full-gtd-horizons--get-project-horizon "Marketing" "L3_AREA")
               (full-gtd-horizons--get-project-horizon "Web" "L5_VISION")))
  (:then (equal ert-gwt--when-value '("Work" "Growth" nil)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; With no action.org nothing is known about a project, and that is an
  ;; empty answer rather than an error: the star map opens on a new setup.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize))
  (:when (full-gtd-horizons--get-project-horizon "Web" "L3_AREA"))
  (:then (null ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Writing a horizon onto a project's actions

(ert-gwt-deftest
  ;; Setting a horizon writes it to every action of the project, and says
  ;; how many it touched, so the person knows the edit landed.  The one
  ;; action filed under another project is left alone.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1" ("PROJECT" . "Web"))
                  '("Send the deck" "a2" ("PROJECT" . "Web"))
                  '("Print the flyer" "a3" ("PROJECT" . "Marketing")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (full-gtd-horizons--set-project-horizon "Web" "L4_GOAL" "G1"))
  (:then (equal ert-gwt--when-value 2))
  (:then (= 2 (horizons-tests--count-lines action "^:L4_GOAL:.*G1$")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; An action shared by two projects keeps both horizons: editing Web's
  ;; goal must not erase the goal Marketing already gave it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1" ("PROJECT" . "Web"))
                  '("Book the venue" "a2" ("PROJECT" . "Web; Marketing"))
                  '("Print the flyer" "a3"
                    ("PROJECT" . "Marketing") ("L4_GOAL" . "M1")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (full-gtd-horizons--set-project-horizon "Web" "L4_GOAL" "G1"))
  (:then (equal ert-gwt--when-value 2))
  (:then (support-tests--contains-p action "^:L4_GOAL:[ \t]+G1; M1$"))
  (:then (support-tests--contains-p action "^:L4_GOAL:[ \t]+M1$"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Clearing a horizon removes the line from the drawer instead of
  ;; leaving an empty property behind for the star map to count.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1"
                    ("PROJECT" . "Web") ("L3_AREA" . "Work")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (full-gtd-horizons--set-project-horizon "Web" "L3_AREA" ""))
  (:then (equal ert-gwt--when-value 1))
  (:then (support-tests--lacks-p action "L3_AREA"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Writing onto one loose action

(ert-gwt-deftest
  ;; A loose action has no project to inherit from, so its area is set on
  ;; the entry itself -- and only on the entry asked for.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (text (horizons-tests--action-file
                  '("Water the plants" "a1")
                  '("Fix the chair" "a2"))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (full-gtd-horizons--set-single-entry-property "a1" "L3_AREA" "Home"))
  (:then (equal ert-gwt--when-value 1))
  (:then (support-tests--contains-p action "^:L3_AREA:[ \t]+Home$"))
  (:then (= 1 (horizons-tests--count-lines action "^:L3_AREA:")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Taking the area off a loose action removes the property, so the
  ;; action goes back to being loose in the horizon sense too.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (text (horizons-tests--action-file
                  '("Water the plants" "a1" ("L3_AREA" . "Home")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (full-gtd-horizons--set-single-entry-property "a1" "L3_AREA" ""))
  (:then (equal ert-gwt--when-value 1))
  (:then (support-tests--lacks-p action "L3_AREA"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; An entry with no project inherits nothing

(ert-gwt-deftest
  ;; An action that is not in a project has no project horizons to
  ;; inherit, so syncing clears them rather than leaving a stale value
  ;; from the project it used to belong to.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (text (horizons-tests--action-file
                  '("Water the plants" "a1"
                    ("L3_AREA" . "Home") ("L4_GOAL" . "Tidy")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text)))
    (find-file action)
    (goto-char (point-min)))
  ;; The sync edits the buffer the person is standing in and leaves saving
  ;; to the caller, so the story saves before reading the file back.
  (:when (progn (full-gtd-horizons--sync-entry-horizons)
                (save-buffer)))
  (:then (support-tests--lacks-p action "L3_AREA"))
  (:then (support-tests--lacks-p action "L4_GOAL"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Syncing needs an identity to recognise its own entry by; an entry
  ;; without an ID would sync against itself, so it is refused.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (support-tests--caught-error nil))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" "* TODO Water the plants\n")))
    (find-file action)
    (goto-char (point-min)))
  (:when (support-tests--catch (full-gtd-horizons--sync-entry-horizons)))
  (:then (eq support-tests--caught-error 'error))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The hierarchy rule that gives the levels their meaning

(ert-gwt-deftest
  ;; A vision without a goal above it has nothing to aim at, so the star
  ;; map refuses the edit rather than inventing an alignment.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1"
                    ("PROJECT" . "Web") ("L3_AREA" . "Work")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (full-gtd-horizons--check-hierarchy-constraint "Web" 'vision))
  (:then (null ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Once the goal is there the vision may be set, and an area is never
  ;; held back: it is the level a person starts from.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1"
                    ("PROJECT" . "Web")
                    ("L3_AREA" . "Work") ("L4_GOAL" . "G1")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (list (full-gtd-horizons--check-hierarchy-constraint "Web" 'vision)
               (full-gtd-horizons--check-hierarchy-constraint "Web" 'area)
               (full-gtd-horizons--check-hierarchy-constraint "Web" 'principle)))
  (:then (equal ert-gwt--when-value '(t t nil)))
  (:cleanup (support-tests--remove-dir dir)))

(provide 'horizons-tests)

;;; horizons-tests.el ends here
