;;; horizons-tests.el --- Stories for horizons: levels, projects, star map  -*- lexical-binding: t; -*-

;;; Commentary:

;; Horizons live on actions, not on a project record, so setting one writes
;; to every action of the project; and an action shared by two projects must
;; keep both horizons when either is edited.  The stories below pin that down.

;;; Code:

(require 'cl-lib)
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

;;;; Reading and grouping actions for the star map

(ert-gwt-deftest
  ;; With no action.org there is nothing to group, and the star map asks for
  ;; an empty grouping rather than failing to open.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize))
  (:when (full-gtd-horizons--collect-project-actions))
  (:then (null ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; The grouping is read once per render and handed around: asking for one
  ;; project's actions out of it does not read the file again, and a project
  ;; nobody wrote to has no actions rather than an error.  An action filed
  ;; under two projects is counted for each of them.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1" ("PROJECT" . "Web"))
                  '("Book the venue" "a2" ("PROJECT" . "Web; Marketing"))
                  '("Water the plants" "a3"))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (let ((grouped (full-gtd-horizons--collect-project-actions)))
           (list (length (full-gtd-horizons--project-actions "Web" grouped))
                 (length (full-gtd-horizons--project-actions "Web"))
                 (length (full-gtd-horizons--project-actions "Marketing" grouped))
                 (full-gtd-horizons--project-actions "Nowhere" grouped))))
  (:then (equal ert-gwt--when-value '(2 2 1 ())))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; An action whose area line is present but empty says nothing about the
  ;; project, so the answer comes from the next action that does -- an empty
  ;; value must not win just by coming first.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1"
                    ("PROJECT" . "Web") ("L3_AREA" . ""))
                  '("Send the deck" "a2"
                    ("PROJECT" . "Web") ("L3_AREA" . "Work")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (full-gtd-horizons--get-project-horizon "Web" "L3_AREA"))
  (:then (equal ert-gwt--when-value "Work"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Drawing the star map into a buffer

(ert-gwt-deftest
  ;; The block for a project is drawn from the horizons the classifier saw
  ;; and the actions grouped for it, so the map on screen is the same data
  ;; the grouping counted.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1" ("PROJECT" . "Web"))
                  '("Send the deck" "a2" ("PROJECT" . "Web")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text))))
  (:when (with-temp-buffer
           (full-gtd-horizons--insert-project-map-list
            (list (cons "Web" (list 2 1 0 "" "" "" "" "")))
            (full-gtd-horizons--collect-project-actions))
           (buffer-string)))
  (:then (string-match-p "Web" ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A loose action is shown in the no-project table with its several areas
  ;; written as one readable cell rather than as the raw property value.
  (:given ((fresh (list "Water the plants" "" "TODO" "" "" "" "" "a1"
                        "" "" "" "Home; Errands"))))
  (:when (with-temp-buffer
           (full-gtd-horizons--insert-no-project-row fresh)
           (buffer-string)))
  (:then (string-match-p "Home; Errands" ert-gwt--when-value))
  (:then (string-match-p "Water the plants" ert-gwt--when-value)))

;;;; Inheritance from the project

(ert-gwt-deftest
  ;; An action added to a project inherits what its siblings already carry:
  ;; the sync reads the other entries and writes their shared value onto
  ;; this one, so a new action does not start blank.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (text (horizons-tests--action-file
                  '("Draft the copy" "a1"
                    ("PROJECT" . "Web")
                    ("L3_AREA" . "Work") ("L4_GOAL" . "G1"))
                  '("Send the deck" "a2" ("PROJECT" . "Web")))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir (list (cons "action.org" text)))
    (find-file action)
    (goto-char (point-min))
    (re-search-forward "^:ID: a2$")
    (org-back-to-heading))
  ;; The sync edits the buffer the person is standing in and leaves saving
  ;; to the caller, so the story saves before reading the file back.
  (:when (progn (full-gtd-horizons--sync-entry-horizons)
                (save-buffer)))
  (:then (= 2 (horizons-tests--count-lines action "^:L3_AREA:.*Work$")))
  (:then (= 2 (horizons-tests--count-lines action "^:L4_GOAL:.*G1$")))
  (:cleanup (support-tests--remove-dir dir)))

;;;; What the key map advertises

(ert-gwt-deftest
  ;; Both spellings of TAB fold the actions, and the number keys reach the
  ;; editing commands the header line names.
  (:when (list (eq (lookup-key full-gtd-horizons-view-mode-map (kbd "TAB"))
                   'full-gtd-horizons--toggle-actions)
               (eq (lookup-key full-gtd-horizons-view-mode-map (kbd "<tab>"))
                   'full-gtd-horizons--toggle-actions)
               (eq (lookup-key full-gtd-horizons-view-mode-map (kbd "A"))
                   'full-gtd-horizons--archive-project-at-point)
               (eq (lookup-key full-gtd-horizons-view-mode-map (kbd "6"))
                   'full-gtd-horizons--edit-purpose-at-point)))
  (:then (equal ert-gwt--when-value '(t t t t))))

(ert-gwt-deftest
  ;; The completion symbol and the property name are two tables, so the
  ;; completion side refuses an unknown level the same way the property
  ;; side does.
  (:given ((support-tests--caught-error nil)))
  (:when (support-tests--catch
           (full-gtd-horizons--level-to-symbol 'someday)))
  (:then (eq support-tests--caught-error 'error)))

(ert-gwt-deftest
  ;; Horizons belong to projects: a call made where there is no project row
  ;; says so instead of writing a value nobody will read.
  (:given ((support-tests--caught-error nil)))
  (:when (support-tests--catch
           (with-temp-buffer
             (full-gtd-horizons--edit-horizon-at-point 'area))))
  (:then (eq support-tests--caught-error 'error)))

;;;; Classification by principle, and by several values

(ert-gwt-deftest
  ;; A principle without a purpose is still not aligned: the chain is
  ;; incomplete, so the project is partial, listed for attention rather
  ;; than as a finished one.
  (:given ((projects
            (list (cons "Principle only" (list 1 1 0 "" "P" "" "" ""))
                  (cons "Web" (list 1 1 0 "Purp" "P1; P2" "V" "G" "A"))))))
  (:when (full-gtd-horizons--classify-projects projects))
  (:then (equal (mapcar #'car (nth 1 ert-gwt--when-value))
                '("Principle only")))
  (:then (equal (mapcar #'car (nth 3 ert-gwt--when-value)) '("Web"))))

;;;; Drawing the view without a window

(defun horizons-tests--view-with (statistics groups no-project)
  "Draw the horizon view for STATISTICS classified into GROUPS.
GROUPS is (CRITICAL PARTIAL ALIGNED MULTI); NO-PROJECT is the loose
actions.  `switch-to-buffer' and `delete-other-windows' are replaced so
the render runs in batch, and the buffer text is returned."
  (cl-letf (((symbol-function 'full-gtd-project-utils--collect-project-statistics)
             (lambda () statistics))
            ((symbol-function 'full-gtd-horizons--classify-projects)
             (lambda (_projects) groups))
            ((symbol-function 'full-gtd-project-utils--collect-no-project-actions)
             (lambda () no-project))
            ((symbol-function 'full-gtd-horizons--collect-project-actions)
             (lambda () nil))
            ((symbol-function 'full-gtd-horizons--project-actions)
             (lambda (_project &optional _grouped) nil))
            ((symbol-function 'switch-to-buffer) (lambda (buffer &rest _) buffer))
            ((symbol-function 'delete-other-windows) (lambda (&rest _) nil)))
    (full-gtd-horizons--view)
    (with-current-buffer "*Full-GTD Horizon View*"
      (buffer-string))))

(ert-gwt-deftest
  ;; An empty setup still opens: every section says it is empty, and the
  ;; score is full marks because nothing is misaligned yet.  A view that
  ;; refused to open on a fresh install would hide the empty headings that
  ;; tell the person there is nothing to fix.
  (:when
   (list (horizons-tests--view-with nil (list nil nil nil nil) nil)
         (with-current-buffer "*Full-GTD Horizon View*" buffer-read-only)))
  (:then (string-match-p "Health: 100%" (car ert-gwt--when-value)))
  (:then (string-match-p
          "0 Projects | 0 Orphaned | 0 Partial | 0 Aligned | 0 Multi | 0 No-Project Actions"
          (car ert-gwt--when-value)))
  (:then (string-match-p "\\*\\* Critical: Projects Without Any Horizon"
                         (car ert-gwt--when-value)))
  (:then (string-match-p "\\*\\* No-Project Actions"
                         (car ert-gwt--when-value)))
  (:then (eq (nth 1 ert-gwt--when-value) t))
  (:cleanup (when (get-buffer "*Full-GTD Horizon View*")
              (kill-buffer "*Full-GTD Horizon View*"))))

(ert-gwt-deftest
  ;; The score is per action, not per project: a project with the whole
  ;; chain and a project with only an area are weighed by how many actions
  ;; each carries, and the dashboard counts them in the group the
  ;; classifier put them in.
  (:given ((aligned (list (cons "Web" (list 1 1 0 "Purp" "Prin" "Vis" "Goal" "Area"))))
           (half (list (cons "Home" (list 1 1 0 "" "" "" "" "Chores"))))))
  (:when (horizons-tests--view-with (append aligned half)
                                    (list nil nil aligned half)
                                    nil))
  (:then (string-match-p "Health: 55%" ert-gwt--when-value))
  (:then (string-match-p
          "2 Projects | 0 Orphaned | 0 Partial | 1 Aligned | 1 Multi | 0 No-Project Actions"
          ert-gwt--when-value))
  (:cleanup (when (get-buffer "*Full-GTD Horizon View*")
              (kill-buffer "*Full-GTD Horizon View*"))))

;;;; Cycling the action fold

(ert-gwt-deftest
  ;; TAB cycles collapsed -> todo -> all -> collapsed.  The project's state
  ;; is replaced in place rather than appended, so pressing TAB three times
  ;; puts the map back to where it started instead of growing the alist.
  (:when
   (let ((full-gtd-horizons--map-fold-states nil)
         (seen '()))
     (cl-letf (((symbol-function 'full-gtd-table-project-at-point)
                (lambda () "Web"))
               ((symbol-function 'full-gtd-horizons--project-actions)
                (lambda (_project &optional _grouped) '(("Draft" "" "TODO"))))
               ((symbol-function 'full-gtd-map--todo-count) (lambda (_actions) 1))
               ((symbol-function 'full-gtd-horizons--view) (lambda () nil))
               ((symbol-function 'full-gtd-map--goto-anchor) (lambda (_anchor) t)))
       (dotimes (_ 3)
         (full-gtd-horizons--toggle-actions)
         (push (cdr (assoc "Web" full-gtd-horizons--map-fold-states)) seen)))
     (list (nreverse seen) (length full-gtd-horizons--map-fold-states))))
  (:then (equal ert-gwt--when-value '((todo all collapsed) 1))))

(ert-gwt-deftest
  ;; A project with nothing pending has no todo state to show, so the fold
  ;; falls back to all rather than drawing a block with nothing in it.
  (:when
   (let ((full-gtd-horizons--map-fold-states nil))
     (cl-letf (((symbol-function 'full-gtd-table-project-at-point)
                (lambda () "Web"))
               ((symbol-function 'full-gtd-horizons--project-actions)
                (lambda (_project &optional _grouped) '(("Draft" "" "DONE"))))
               ((symbol-function 'full-gtd-map--todo-count) (lambda (_actions) 0))
               ((symbol-function 'full-gtd-horizons--view) (lambda () nil))
               ((symbol-function 'full-gtd-map--goto-anchor) (lambda (_anchor) t)))
       (full-gtd-horizons--toggle-actions)
       (cdr (assoc "Web" full-gtd-horizons--map-fold-states)))))
  (:then (eq ert-gwt--when-value 'all)))

(ert-gwt-deftest
  ;; TAB anywhere but a project block says so instead of folding something
  ;; that is not there.
  (:given ((support-tests--caught-error nil)))
  (:when
   (cl-letf (((symbol-function 'full-gtd-table-project-at-point)
              (lambda () nil)))
     (support-tests--catch (full-gtd-horizons--toggle-actions))))
  ;; `support-tests--catch' records the symbol `error' for any signaled
  ;; error, `user-error' included, so that is what the story asserts on.
  (:then (eq support-tests--caught-error 'error)))

(provide 'horizons-tests)

;;; horizons-tests.el ends here
