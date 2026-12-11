;;; do-tests.el --- Stories for the Do session  -*- lexical-binding: t; -*-

;;; Commentary:

;; The Do phase shows one card at a time, from a plain function the stories
;; call and read rather than drive.  The ordering is the interesting part:
;; passed beats due tomorrow, delegated work sinks, weights argue with a story.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'full-gtd-do)
(require 'support-tests)

(defun do-tests--date (&optional days)
  "Return an Org timestamp for today plus DAYS.
The clock time is fixed at the start of the day, because the Do phase
scores by whole calendar days and a story about \"today\" should not
depend on the hour it runs."
  (format-time-string "<%F %a>" (time-add (current-time) (* 86400 (or days 0)))))

(defun do-tests--entry (title id props)
  "Return the Org text for one TODO titled TITLE.
ID is the identifier the entry is found by and PROPS an alist of
property names to values.  A value for SCHEDULED or DEADLINE becomes a
planning entry, which is where Org keeps those dates; everything else
goes into the property drawer."
  (let* ((planning (seq-filter (lambda (prop)
                                 (member (car prop) '("SCHEDULED" "DEADLINE")))
                               props))
         (drawer (seq-remove (lambda (prop)
                               (member (car prop) '("SCHEDULED" "DEADLINE")))
                             props)))
    (concat "* TODO " title "\n"
            (mapconcat (lambda (prop) (format "%s: %s\n" (car prop) (cdr prop)))
                       planning "")
            ":PROPERTIES:\n"
            ":ID: " id "\n"
            (mapconcat (lambda (prop) (format ":%s: %s\n" (car prop) (cdr prop)))
                       drawer "")
            ":END:\n")))

(defun do-tests--file (dir &rest entries)
  "Write ENTRIES into DIR's action.org and return its path."
  (support-tests--write-files
   dir (list (cons "action.org" (mapconcat #'identity entries "\n"))))
  (expand-file-name "action.org" dir))

(defun do-tests--session (dir)
  "Return the session the Do phase would build from DIR's action.org."
  (let ((full-gtd-init-base-directory dir))
    (full-gtd-do--collect-actions (list #'full-gtd-core-entry-todo-p))))

(defun do-tests--headlines (actions)
  "Return the headlines of ACTIONS."
  (mapcar (lambda (action) (plist-get action :headline)) actions))

;;;; How many days away something is

(ert-gwt-deftest
  ;; A date is counted in whole days, not in hours, so "tomorrow" is one
  ;; day away at breakfast and at midnight alike.
  (:given ((today (do-tests--date 0))
           (tomorrow (do-tests--date 1))
           (yesterday (do-tests--date -1))
           (later (do-tests--date 10))))
  (:when (mapcar #'full-gtd-do--days-until (list today tomorrow yesterday later)))
  (:then (equal ert-gwt--when-value '(0 1 -1 10))))

(ert-gwt-deftest
  ;; An action with no date has no distance to measure, and asking must
  ;; not signal.
  (:given ((none nil)))
  (:when (full-gtd-do--days-until none))
  (:then (null ert-gwt--when-value)))

;;;; How urgent a deadline is

(ert-gwt-deftest
  ;; The nearer a deadline, the higher the score: an overdue action is
  ;; worth more than today's, today's more than tomorrow's, and a
  ;; deadline beyond the week adds nothing at all.
  (:given ((overdue (list :deadline (do-tests--date -2)))
           (due-today (list :deadline (do-tests--date 0)))
           (due-tomorrow (list :deadline (do-tests--date 1)))
           (due-in-three (list :deadline (do-tests--date 3)))
           (due-in-six (list :deadline (do-tests--date 6)))
           (due-next-month (list :deadline (do-tests--date 30)))))
  (:when (mapcar #'full-gtd-do--score-action
                 (list overdue due-today due-tomorrow
                       due-in-three due-in-six due-next-month)))
  (:then (equal ert-gwt--when-value '(100 80 60 40 20 0))))

;;;; How important an action is

(ert-gwt-deftest
  ;; Every horizon the action carries adds its weight, and belonging to a
  ;; project is worth a little on its own.
  (:given ((bare (list :headline "x"))
           (with-l6 (list :l6 "Tell the story"))
           (with-l5 (list :l5 "Vision"))
           (with-l4 (list :l4 "Goal"))
           (with-l3 (list :l3 "Work"))
           (with-project (list :project "Website"))
           (empty-horizons (list :l3 "" :l4 "" :l5 "" :l6 "" :project ""))))
  (:when (mapcar #'full-gtd-do--score-action
                 (list bare with-l6 with-l5 with-l4 with-l3 with-project empty-horizons)))
  (:then (equal ert-gwt--when-value '(0 20 15 10 5 5 0))))

(ert-gwt-deftest
  ;; A project that answers several goals at once outranks an otherwise
  ;; identical one, so multi-valued horizons break the tie on importance.
  (:given ((single (list :l3 "Work"))
           (multi (list :l3 "Work; Home"))))
  (:when (list (full-gtd-do--score-action single)
               (full-gtd-do--score-action multi)))
  (:then (> (nth 1 ert-gwt--when-value) (nth 0 ert-gwt--when-value))))

;;;; What pushes an action down

(ert-gwt-deftest
  ;; Work in someone else's hands sinks below everything, and work
  ;; scheduled for another day waits its turn.
  (:given ((delegated (list :delegated "John Smith"))
           (scheduled-later (list :scheduled (do-tests--date 3)))
           (scheduled-today (list :scheduled (do-tests--date 0)))
           (empty-delegated (list :delegated ""))))
  (:when (mapcar #'full-gtd-do--score-action
                 (list delegated scheduled-later scheduled-today empty-delegated)))
  (:then (equal ert-gwt--when-value '(-100 -50 20 0))))

;;;; Which card comes first

(ert-gwt-deftest
  ;; The session is ordered by score, and two actions that score the same
  ;; keep the one made first on top.
  (:given ((urgent (list :headline "urgent" :deadline (do-tests--date -1)))
           (soon (list :headline "soon" :deadline (do-tests--date 2)))
           (later (list :headline "later" :deadline (do-tests--date 20)))
           (old (list :headline "old" :created "2026-01-01"))
           (new (list :headline "new" :created "2026-02-01"))))
  (:when (list (do-tests--headlines
                (full-gtd-do--sort-actions (list later soon urgent)))
               (do-tests--headlines
                (full-gtd-do--sort-actions (list new old)))))
  (:then (equal (nth 0 ert-gwt--when-value) '("urgent" "soon" "later")))
  (:then (equal (nth 1 ert-gwt--when-value) '("old" "new"))))

;;;; Conditions

(ert-gwt-deftest
  ;; Contexts are written with an @ in Org and compared without one, so a
  ;; filter the person picks by name matches the tag they typed.
  (:given ((office "@office")
           (bare "office")
           (empty "")))
  (:when (list (full-gtd-do--normalize-context office)
               (full-gtd-do--normalize-context bare)
               (full-gtd-do--normalize-context empty)))
  (:then (equal ert-gwt--when-value '("office" "office" ""))))

(ert-gwt-deftest
  ;; One action may be doable in several places; the commas and the stray
  ;; spaces a person leaves between them are not part of the context.
  (:given ((one "@office, @home")
           (untidy "@office,,@home")
           (none nil)))
  (:when (list (full-gtd-do--split-contexts one)
               (full-gtd-do--split-contexts untidy)
               (full-gtd-do--split-contexts none)))
  (:then (equal ert-gwt--when-value '(("office" "home") ("office" "home") nil))))

(ert-gwt-deftest
  ;; With no condition chosen every action qualifies; with a condition
  ;; only the actions that offer it do.
  (:given ((action (list :headline "Draft" :context "@office,@home"))
           (loose (list :headline "Loose" :context ""))))
  (:when (list (and (full-gtd-do--context-matches-p action nil) t)
               (and (full-gtd-do--context-matches-p action "home") t)
               (and (full-gtd-do--context-matches-p action "errand") t)
               (and (full-gtd-do--context-matches-p loose nil) t)
               (do-tests--headlines
                (full-gtd-do--filter-actions (list action loose) "home"))))
  (:then (equal (seq-take ert-gwt--when-value 4) '(t t nil t)))
  (:then (equal (nth 4 ert-gwt--when-value) '("Draft"))))

;;;; Where the session shows itself

(ert-gwt-deftest
  ;; Each kind of session gets its own buffer, so a person can tell from
  ;; the buffer name which list they are working through.
  (:given ((types (list 'next 'delegated 'today))))
  (:when (mapcar #'full-gtd-do--session-buffer-name types))
  (:then (equal ert-gwt--when-value
                '("*Full-GTD: Do Session*"
                  "*Full-GTD: Delegated Session*"
                  "*Full-GTD: Today Session*"))))

(ert-gwt-deftest
  ;; A date on the card says how far away it is in words, because
  ;; "within a week" is the part a person actually acts on.
  (:given ((today (do-tests--date 0))
           (late (do-tests--date -3))
           (soon (do-tests--date 2))
           (far (do-tests--date 30))))
  (:when (list (full-gtd-do--format-date nil)
               (full-gtd-do--format-date late)
               (full-gtd-do--format-date today)
               (full-gtd-do--format-date soon)
               (full-gtd-do--format-date far)))
  (:then (equal ert-gwt--when-value
                (list nil
                      (format "%s (overdue 3 days)" late)
                      (format "%s (today)" today)
                      (format "%s (in 2 days)" soon)
                      far))))

;;;; The actions a session is built from

(ert-gwt-deftest
  ;; The session reads action.org, keeps the actions still to be done and
  ;; nothing else, and remembers which file each one came from.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-tests--file
                    dir
                    (do-tests--entry "Write the deck" "m1" (list (cons "PROJECT" "Website")))
                    (do-tests--entry "Water the plants" "m2" nil)
                    (concat "* DONE Old chore\n:PROPERTIES:\n:ID: m3\n:END:\n")))))
  (:when (let ((session (do-tests--session dir)))
           (list (do-tests--headlines session)
                 (plist-get (car session) :project)
                 (plist-get (cadr session) :file))))
  (:then (equal (nth 0 ert-gwt--when-value) '("Write the deck" "Water the plants")))
  (:then (equal (nth 1 ert-gwt--when-value) "Website"))
  (:then (equal (nth 2 ert-gwt--when-value) "action.org"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Finishing a card

(ert-gwt-deftest
  ;; An action that belongs to no project has nowhere to live once it is
  ;; done, so finishing it removes it and takes it off the count.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-tests--file dir (do-tests--entry "Water the plants" "n1" nil)))))
  (:when (let ((full-gtd-do--session-actions (do-tests--session dir))
               (full-gtd-do--session-total-count 1))
           (full-gtd-do--complete-current)
           (list full-gtd-do--session-total-count
                 (length full-gtd-do--session-actions))))
  (:then (equal ert-gwt--when-value '(0 0)))
  (:then (support-tests--lacks-p action "Water the plants"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; An action with a project stays in action.org as done, because the
  ;; project's history is the thing the review reads later.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-tests--file
                    dir
                    (do-tests--entry "Mark the draft" "n2" (list (cons "PROJECT" "Website")))))))
  (:when (let ((full-gtd-do--session-actions (do-tests--session dir))
               (full-gtd-do--session-total-count 1))
           (full-gtd-do--complete-current)
           full-gtd-do--session-total-count))
  (:then (equal ert-gwt--when-value 0))
  (:then (support-tests--contains-p action "\\* DONE Mark the draft"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Snoozing moves the card to tomorrow and takes it off today's list;
  ;; it does not mark anything done.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-tests--file dir (do-tests--entry "Water the plants" "n3" nil)))
           (tomorrow (format-time-string "%F" (time-add (current-time) (* 24 3600))))))
  (:when (let ((full-gtd-do--session-actions (do-tests--session dir)))
           (full-gtd-do--snooze-current)
           (list (length full-gtd-do--session-actions)
                 (full-gtd-core-with-entry-at-id "n3" "action.org"
                   (org-entry-get nil "SCHEDULED")))))
  (:then (equal (nth 0 ert-gwt--when-value) 0))
  (:then (stringp (nth 1 ert-gwt--when-value)))
  (:then (string-match-p (regexp-quote tomorrow) (nth 1 ert-gwt--when-value)))
  (:then (support-tests--lacks-p action "\\* DONE"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Renaming changes the card in front of the person straight away, so
  ;; they see their own words on the next screen rather than the old ones.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-tests--file dir (do-tests--entry "Water the plants" "n4" nil)))
           ((symbol-function 'read-string)
            (lambda (_prompt &optional _initial) "Buy the milk"))))
  (:when (let ((full-gtd-do--session-actions (do-tests--session dir)))
           (full-gtd-do--rename-current)
           (plist-get (full-gtd-do--current-action) :headline)))
  (:then (equal ert-gwt--when-value "Buy the milk"))
  (:then (support-tests--contains-p action "Buy the milk"))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Starting a session

(ert-gwt-deftest
  ;; Opening a session puts the most urgent action on the card and says
  ;; how much is behind it; the rest of the list is not on screen.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (buffer-name "*Full-GTD: Do Session*")
           (action (do-tests--file
                    dir
                    (do-tests--entry "Urgent thing" "o1"
                                     (list (cons "DEADLINE" (do-tests--date -1))))
                    (do-tests--entry "Someday thing" "o2"
                                     (list (cons "DEADLINE" (do-tests--date 30))))))
           ((symbol-function 'pop-to-buffer)
            (lambda (buffer &rest _) (set-buffer buffer)))))
  (:when (progn (full-gtd-do--start-session)
                (with-current-buffer buffer-name
                  (list (string-match-p "Urgent thing" (buffer-string))
                        (string-match-p "Backlog: 2 tasks" (buffer-string))
                        (string-match-p "Someday thing" (buffer-string))))))
  (:then (numberp (nth 0 ert-gwt--when-value)))
  (:then (numberp (nth 1 ert-gwt--when-value)))
  (:then (null (nth 2 ert-gwt--when-value)))
  (:cleanup (support-tests--cleanup-buffers (list buffer-name))
            (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Conditions are three questions with an answer for "no opinion" on
  ;; each: leaving all three blank means no filter at all.
  (:given ((answers (list "" "" ""))
           ((symbol-function 'completing-read)
            (lambda (_prompt _collection &rest _) (pop answers)))))
  (:when (full-gtd-do--prompt-conditions))
  (:then (equal ert-gwt--when-value '(nil nil nil))))

(ert-gwt-deftest
  ;; A named context, a time budget and an energy level are taken as
  ;; given, and the @ the person typed is not part of the context name.
  (:given ((answers (list "@office" "30" "high"))
           ((symbol-function 'completing-read)
            (lambda (_prompt _collection &rest _) (pop answers)))))
  (:when (full-gtd-do--prompt-conditions))
  (:then (equal ert-gwt--when-value '("office" 30 "high"))))

(ert-gwt-deftest
  ;; A delegated session is about the work waiting on other people, so
  ;; nothing else is on it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-tests--file
                    dir
                    (do-tests--entry "Waiting on Mary" "q1" (list (cons "DELEGATED" "Mary")))
                    (do-tests--entry "Plain work" "q2" nil)))))
  (:when (with-temp-buffer
           (set (make-local-variable 'full-gtd-do--session-view-type) 'delegated)
           (full-gtd-do--refresh-session nil nil nil)
           (do-tests--headlines full-gtd-do--session-actions)))
  (:then (equal ert-gwt--when-value '("Waiting on Mary")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Skipping is not finishing: the card goes away but stays in the file
  ;; and is not counted as done.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-tests--file
                    dir
                    (do-tests--entry "One" "s1" nil)
                    (do-tests--entry "Two" "s2" nil)))))
  (:when (let ((full-gtd-do--session-actions (do-tests--session dir)))
           (full-gtd-do--skip-current)
           (do-tests--headlines full-gtd-do--session-actions)))
  (:then (equal ert-gwt--when-value '("Two")))
  (:then (support-tests--contains-p action "\\* TODO One"))
  (:cleanup (support-tests--remove-dir dir)))

(provide 'do-tests)

;;; do-tests.el ends here
