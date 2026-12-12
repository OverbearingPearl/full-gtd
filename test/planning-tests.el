;;; planning-tests.el --- Stories for planning a project before doing it  -*- lexical-binding: t; -*-

;;; Commentary:

;; Planning is the slow conversation: a name, five horizon answers, a
;; brainstorm, then actions.  The prompts are stubbed rather than typed at, and
;; every property assertion allows for the padding `org-set-property' writes.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'support-tests)

(defun planning-tests--action-file (headline &rest properties)
  "Return org text for one action HEADLINE carrying PROPERTIES.
Each property is a list (NAME VALUE); a nil VALUE leaves it out."
  (concat "* TODO " headline "\n:PROPERTIES:\n"
          (mapconcat (lambda (pair)
                       (when (nth 1 pair)
                         (format ":%s: %s\n" (nth 0 pair) (nth 1 pair))))
                     properties
                     "")
          ":END:\n"))

(defun planning-tests--property-p (file property value)
  "Return non-nil when FILE has PROPERTY set to VALUE.
The padding `org-set-property' writes between the two is allowed for."
  (support-tests--contains-p
   file (format "^:%s:[ \t]+%s$" (regexp-quote property) (regexp-quote value))))

(defun planning-tests--property-count (file property)
  "Return how many entries in FILE carry PROPERTY at all."
  (let ((contents (support-tests--contents file)))
    (if (null contents)
        0
      (let ((start 0) (count 0))
        (while (string-match (format "^:%s:" (regexp-quote property))
                             contents start)
          (setq count (1+ count) start (match-end 0)))
        count))))

;;;; A name that is already taken

(ert-gwt-deftest
  ;; A project that is on an action somewhere is taken, whichever of the
  ;; semicolon-separated names it happens to be.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir
     (list (cons "action.org"
                 (planning-tests--action-file
                  "Draft the copy"
                  '("ID" "p1")
                  '("PROJECT" "Website Redesign; Marketing"))))))
  (:when (list (full-gtd-planning--project-exists-p "Website Redesign")
               (full-gtd-planning--project-exists-p "Marketing")
               (full-gtd-planning--project-exists-p "Website")))
  (:then (equal ert-gwt--when-value '(t t nil)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Before anything has been written there is no name to clash with.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--project-exists-p "Website Redesign"))
  (:then (null ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Brainstorm items

(ert-gwt-deftest
  ;; The brainstorm is what is still in the inbox under this project's
  ;; name; another project's ideas are not part of this conversation.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir
     (list
      (cons "inbox.org"
            (concat (planning-tests--action-file
                     "Redesign the homepage"
                     '("ID" "b1") '("PROJECT" "Website Redesign")
                     '("BRAINSTORM" "t"))
                    "\n"
                    (planning-tests--action-file
                     "Write the copy"
                     '("ID" "b2") '("PROJECT" "Website Redesign")
                     '("BRAINSTORM" "t"))
                    "\n"
                    (planning-tests--action-file
                     "Buy a car"
                     '("ID" "b3") '("PROJECT" "Car") '("BRAINSTORM" "t"))
                    "\n"
                    (planning-tests--action-file
                     "Already an action"
                     '("ID" "b4") '("PROJECT" "Website Redesign")))))))
  (:when (full-gtd-planning--collect-brainstorm-items "Website Redesign"))
  (:then (equal ert-gwt--when-value
                '("Redesign the homepage" "Write the copy")))
  (:then (full-gtd-planning--has-brainstorm-items-p "Website Redesign"))
  ;; A project with no ideas has none, and neither does one that has
  ;; never been mentioned at all.
  (:then (null (full-gtd-planning--has-brainstorm-items-p "Marketing")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A project planned without ideas has nothing to organise, and asking
  ;; does not need an inbox to have been created yet.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (full-gtd-init-initialize))
  (:when (list (full-gtd-planning--collect-brainstorm-items "Nowhere")
               (full-gtd-planning--has-brainstorm-items-p "Nowhere")))
  (:then (equal ert-gwt--when-value '(nil nil)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The answers to the horizon prompts

(ert-gwt-deftest
  ;; A required answer is asked again until something is typed, and the
  ;; story ends up with the second answer.  That answer is kept as typed:
  ;; the re-prompt path does not trim it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (answers (list "" "  Tell the story  "))
           ((symbol-function 'full-gtd-core-read-property-with-completion)
            (lambda (_prompt _type _initial) (pop answers)))
           ((symbol-function 'sit-for) (lambda (&rest _) nil)))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--ask-horizon 6 "Purpose" nil))
  (:then (string= ert-gwt--when-value "  Tell the story  "))
  (:then (null answers))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; An optional answer may be skipped, and skipping is stored as nothing
  ;; rather than as an empty string with spaces in it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           ((symbol-function 'full-gtd-core-read-property-with-completion)
            (lambda (_prompt _type _initial) "")))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--ask-horizon 6 "Principle" t))
  (:then (equal ert-gwt--when-value ""))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Several horizon values are written the way the rest of the package
  ;; writes them, so a reader that splits on the separator gets the same
  ;; values back -- whichever separator was typed.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           ((symbol-function 'full-gtd-core-read-property-with-completion)
            (lambda (_prompt _type _initial) "Career；Family; Health")))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--ask-horizon 3 "Area" t))
  (:then (equal (full-gtd-core--split-values ert-gwt--when-value)
                '("Career" "Family" "Health")))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The action that comes out of planning

(ert-gwt-deftest
  ;; A planned action goes into action.org as work still to do, tagged
  ;; with the context it was given, carrying the horizon answers with it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (horizons '(("L6_PURPOSE" . "Tell the story")
                       ("L4_GOAL" . "Launch in March")
                       ("L3_AREA" . ""))))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--create-action
          "Draft the copy" "Website Redesign" "@office" horizons))
  (:then (support-tests--contains-p action "^\\* TODO Draft the copy"))
  (:then (planning-tests--property-p action "PROJECT" "Website Redesign"))
  (:then (planning-tests--property-p action "L6_PURPOSE" "Tell the story"))
  (:then (planning-tests--property-p action "L4_GOAL" "Launch in March"))
  ;; A horizon the person skipped is not written at all, so a later
  ;; planning run does not overwrite it with an empty value.
  (:then (zerop (planning-tests--property-count action "L3_AREA")))
  ;; The action gets an identity, because everything else refers to it by
  ;; that id rather than by its headline.
  (:then (planning-tests--property-count action "ID"))
  (:then (support-tests--contains-p action ":office:$"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Planning without a context writes no tag, and a headline that was
  ;; somehow empty still produces a named action rather than a bare star.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir)))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--create-action nil "Website Redesign" "" nil))
  (:then (support-tests--contains-p action "^\\* TODO Unnamed action"))
  (:then (zerop (planning-tests--property-count action "L6_PURPOSE")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Applying horizons to a project reaches every one of its actions and
  ;; leaves other projects' actions alone.  An empty answer removes the
  ;; stale value instead of blanking it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))
           (horizons '(("L6_PURPOSE" . "Tell the story")
                       ("L5_VISION" . ""))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir
     (list
      (cons "action.org"
            (concat (planning-tests--action-file
                     "Draft the copy"
                     '("ID" "h1") '("PROJECT" "Website Redesign")
                     '("L5_VISION" "Old vision"))
                    "\n"
                    (planning-tests--action-file
                     "Send the deck"
                     '("ID" "h2") '("PROJECT" "Website Redesign"))
                    "\n"
                    (planning-tests--action-file
                     "Buy a car"
                     '("ID" "h3") '("PROJECT" "Car")
                     '("L6_PURPOSE" "Keep it simple")))))))
  (:when (full-gtd-planning--apply-horizons-to-project "Website Redesign" horizons))
  ;; Both of the project's actions were reached, and the other project's
  ;; own value is counted too but was not overwritten.
  (:then (equal (planning-tests--property-count action "L6_PURPOSE") 3))
  ;; The value the person skipped is gone from the action that had one,
  ;; and the other project's own value is still what it was.
  (:then (null (support-tests--contains-p action "Old vision")))
  (:then (planning-tests--property-p action "L6_PURPOSE" "Keep it simple"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The summary shown at the end

(ert-gwt-deftest
  ;; The summary names the project and lists the work that came out of the
  ;; conversation, and only that project's work.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (summary "*Full-GTD Planning Summary*")
           (horizons '(("L6_PURPOSE" . "Tell the story")
                       ("L6_PRINCIPLE" . "")
                       ("L5_VISION" . "Be the reference")
                       ("L4_GOAL" . "")
                       ("L3_AREA" . "Work"))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir
     (list
      (cons "action.org"
            (concat (planning-tests--action-file
                     "Draft the copy"
                     '("ID" "m1") '("PROJECT" "Website Redesign"))
                    "\n"
                    (planning-tests--action-file
                     "Buy a car"
                     '("ID" "m2") '("PROJECT" "Car")))))))
  (:when (full-gtd-planning--show-project-summary "Website Redesign" horizons))
  (:then (buffer-live-p (get-buffer summary)))
  (:then (with-current-buffer summary
           (string-match-p "Website Redesign" (buffer-string))))
  (:then (with-current-buffer summary
           (string-match-p "Tell the story" (buffer-string))))
  (:then (with-current-buffer summary
           (string-match-p "Draft the copy" (buffer-string))))
  ;; Somebody else's action is not in this project's summary.
  (:then (with-current-buffer summary
           (not (string-match-p "Buy a car" (buffer-string)))))
  (:cleanup (support-tests--cleanup-buffers (list summary))
            (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A project with no actions yet still gets a summary, because that is
  ;; the case planning is most likely to end in.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (summary "*Full-GTD Planning Summary*")
           (horizons '(("L6_PURPOSE" . "Tell the story")
                       ("L6_PRINCIPLE" . "")
                       ("L5_VISION" . "")
                       ("L4_GOAL" . "")
                       ("L3_AREA" . ""))))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--show-project-summary "Nowhere" horizons))
  (:then (buffer-live-p (get-buffer summary)))
  (:then (with-current-buffer summary
           (string-match-p "Nowhere" (buffer-string))))
  (:cleanup (support-tests--cleanup-buffers (list summary))
            (support-tests--remove-dir dir)))

;;;; Choosing a name for the project

(ert-gwt-deftest
  ;; A name that is already on an action is refused and asked again, and
  ;; the accepted answer is kept without the spaces around it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (answers (list "Website Redesign" "  Marketing  "))
           ((symbol-function 'read-string) (lambda (&rest _) (pop answers)))
           ((symbol-function 'sit-for) (lambda (&rest _) nil)))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir
     (list (cons "action.org"
                 (planning-tests--action-file
                  "Draft the copy" '("ID" "s1") '("PROJECT" "Website Redesign"))))))
  (:when (full-gtd-planning--select-project))
  (:then (string= ert-gwt--when-value "Marketing"))
  (:then (null answers))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Planning is for one project at a time, so a semicolon list is refused
  ;; and the next plain name is taken instead.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (answers (list "Website; Marketing" "Solo"))
           ((symbol-function 'read-string) (lambda (&rest _) (pop answers)))
           ((symbol-function 'sit-for) (lambda (&rest _) nil)))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--select-project))
  (:then (string= ert-gwt--when-value "Solo"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The one action planning will not go without

(ert-gwt-deftest
  ;; A blank answer is asked again, and the action is stored trimmed so the
  ;; headline does not begin with the spaces somebody typed by accident.
  (:given ((answers (list "" "   Ship it  "))
           ((symbol-function 'read-string) (lambda (&rest _) (pop answers))))
    nil)
  (:when (full-gtd-planning--read-forced-action "Required next action: "))
  (:then (string= ert-gwt--when-value "Ship it"))
  (:then (null answers)))

;;;; Collecting the whole conversation at once

(ert-gwt-deftest
  ;; The answers come back as the five horizons plus the default context,
  ;; in the order the questions are asked.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (answers (list "Website Redesign" "Tell the story" ""
                          "Be the reference" "Launch in March" "" ""))
           ((symbol-function 'read-string) (lambda (&rest _) (pop answers)))
           ((symbol-function 'full-gtd-core-read-property-with-completion)
            (lambda (&rest _) (pop answers)))
           ((symbol-function 'sit-for) (lambda (&rest _) nil)))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--collect-inputs))
  (:then (equal (plist-get ert-gwt--when-value :proj-name) "Website Redesign"))
  (:then (equal (plist-get ert-gwt--when-value :horizons)
                '(("L6_PURPOSE" . "Tell the story")
                  ("L6_PRINCIPLE" . "")
                  ("L5_VISION" . "Be the reference")
                  ("L4_GOAL" . "Launch in March")
                  ("L3_AREA" . ""))))
  ;; No default context is the empty string, not nil.
  (:then (equal (plist-get ert-gwt--when-value :default-context) ""))
  (:then (null answers))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The brainstorm buffer

(ert-gwt-deftest
  ;; What is typed into the brainstorm buffer becomes this project's ideas
  ;; in the inbox, and the blank line between them is not an idea.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (brainstorm "*Full-GTD Brainstorm*")
           ((symbol-function 'pop-to-buffer) (lambda (buffer &rest _) buffer))
           ((symbol-function 'recursive-edit)
            (lambda ()
              (with-current-buffer brainstorm
                (erase-buffer)
                (insert "Redesign the homepage\n\nWrite the copy\n")))))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--ask-brainstorm "Website Redesign"))
  (:then (equal (full-gtd-planning--collect-brainstorm-items "Website Redesign")
                '("Redesign the homepage" "Write the copy")))
  ;; The ideas belong to this project and are marked as ideas, so the
  ;; organise phase can find them again.
  (:then (full-gtd-planning--has-brainstorm-items-p "Website Redesign"))
  (:then (null (full-gtd-planning--has-brainstorm-items-p "Marketing")))
  (:cleanup (support-tests--cleanup-buffers (list brainstorm))
            (support-tests--remove-dir dir)))

;;;; Organising the ideas into next actions

(ert-gwt-deftest
  ;; Only this project's actions are counted, so work belonging to another
  ;; project does not inflate the tally.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (asked '())
           ((symbol-function 'full-gtd-inbox--process)
            (lambda (_staged context project)
              (setq asked (list context project))
              (full-gtd-planning--create-action
               "Draft the copy" "Website Redesign" "" nil)
              (full-gtd-planning--create-action "Buy a car" "Car" "" nil))))
    (full-gtd-init-initialize))
  (:when (full-gtd-planning--organize-brainstorm-items "Website Redesign" "@office"))
  (:then (equal ert-gwt--when-value 1))
  ;; The context is handed to the inbox rather than applied here.
  (:then (equal asked '("@office" "Website Redesign")))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Reference and Someday items in the summary

(ert-gwt-deftest
  ;; Items on the other two files are listed under their own headings, a
  ;; horizon holding several values is shown split, and a project with no
  ;; actions says so instead of showing an empty section.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (summary "*Full-GTD Planning Summary*")
           (horizons '(("L6_PURPOSE" . "Tell the story; Be kind")
                       ("L6_PRINCIPLE" . "")
                       ("L5_VISION" . "")
                       ("L4_GOAL" . "")
                       ("L3_AREA" . ""))))
    (full-gtd-init-initialize)
    (support-tests--write-files
     dir
     (list
      (cons "reference.org"
            (planning-tests--action-file
             "Brand guide" '("ID" "r1") '("PROJECT" "Website Redesign")))
      (cons "someday.org"
            (planning-tests--action-file
             "Learn calligraphy" '("ID" "y1") '("PROJECT" "Website Redesign"))))))
  (:when (full-gtd-planning--show-project-summary "Website Redesign" horizons))
  (:then (with-current-buffer summary
           (string-match-p "Reference Items" (buffer-string))))
  (:then (with-current-buffer summary
           (string-match-p "Brand guide" (buffer-string))))
  (:then (with-current-buffer summary
           (string-match-p "Someday/Maybe" (buffer-string))))
  (:then (with-current-buffer summary
           (string-match-p "Learn calligraphy" (buffer-string))))
  (:then (with-current-buffer summary
           (string-match-p "Tell the story, Be kind" (buffer-string))))
  (:then (with-current-buffer summary
           (string-match-p "(No next actions defined)" (buffer-string))))
  (:cleanup (support-tests--cleanup-buffers (list summary))
            (support-tests--remove-dir dir)))

(provide 'planning-tests)

;;; planning-tests.el ends here
