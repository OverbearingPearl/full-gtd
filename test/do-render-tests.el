;;; do-render-tests.el --- Stories for the Do card and its commands -*- lexical-binding: t; -*-

;;; Commentary:

;; `full-gtd-do--render-card' is the screen the person works from.  These
;; stories read that screen back, press the keys that change it, and check
;; what landed on disk in a real base directory.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'full-gtd-do)
(require 'support-tests)

(defun do-render-tests--org-date (&optional days)
  "Return an Org timestamp for today plus DAYS."
  (format-time-string "<%F %a>" (time-add (current-time) (* 86400 (or days 0)))))

(defun do-render-tests--write (dir &rest entries)
  "Write ENTRIES into DIR's action.org and return its path."
  (support-tests--write-files
   dir (list (cons "action.org" (mapconcat #'identity entries "\n"))))
  (expand-file-name "action.org" dir))

(defun do-render-tests--text (buffer)
  "Return the whole text of BUFFER."
  (with-current-buffer buffer (buffer-string)))

(defun do-render-tests--read-only-p (buffer)
  "Return non-nil when BUFFER is read-only."
  (with-current-buffer buffer (and buffer-read-only t)))

(defun do-render-tests--card (&optional headline)
  "Return an action plist for the card, headed HEADLINE."
  (list :id "r1" :file "action.org"
        :headline (or headline "Draft the deck")
        :status "TODO" :project "Website" :context "@office"
        :deadline (do-render-tests--org-date -2)
        :scheduled (do-render-tests--org-date 0)
        :delegated "Mary" :created "[2026-01-02 Fri]"
        :l3 "Work" :l4 "Get the deal" :l5 "A good talk" :l6 "Tell the story"))

;;;; What the card says

(ert-gwt-deftest
  ;; The card carries every fact the person needs to decide: how much is
  ;; left, the conditions they chose, both dates in words, who it waits
  ;; on, every horizon, and the notes they wrote on the entry.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir
                    (concat "* TODO Draft the deck\n"
                            "DEADLINE: " (do-render-tests--org-date -2) "\n"
                            "SCHEDULED: " (do-render-tests--org-date 0) "\n"
                            ":PROPERTIES:\n:ID: r1\n:PROJECT: Website\n"
                            ":CONTEXT: @office\n:DELEGATED: Mary\n"
                            ":CREATED: [2026-01-02 Fri]\n"
                            ":L6_PURPOSE: Tell the story\n"
                            ":L5_VISION: A good talk\n"
                            ":L4_GOAL: Get the deal\n"
                            ":L3_AREA: Work\n:END:\n"
                            "Open with the numbers.\n")))
           (buffer (get-buffer-create "*Full-GTD: Do Session*"))
           (full-gtd-do--session-actions (list (do-render-tests--card)))
           (full-gtd-do--session-total-count 3)
           (full-gtd-do--session-context "office")
           (full-gtd-do--session-energy "high")
           (full-gtd-do--session-time-budget 30)))
  (:when (progn (full-gtd-do--render-card buffer)
                (let ((text (do-render-tests--text buffer)))
                  (list (and (string-match-p "\\* Draft the deck" text) t)
                        (and (string-match-p "Backlog: 3 tasks remaining" text) t)
                        (and (string-match-p "Context.[ ]*|[ ]*office" text) t)
                        (and (string-match-p "Energy.[ ]*|[ ]*high" text) t)
                        (and (string-match-p "Time.[ ]*|[ ]*30 min" text) t)
                        (and (string-match-p "Website" text) t)
                        (and (string-match-p "overdue 2 days" text) t)
                        (and (string-match-p "(today)" text) t)
                        (and (string-match-p "Mary" text) t)
                        (and (string-match-p "Tell the story" text) t)
                        (and (string-match-p "A good talk" text) t)
                        (and (string-match-p "Get the deal" text) t)
                        (and (string-match-p "Work" text) t)
                        (and (string-match-p "Open with the numbers." text) t)
                        (and (string-match-p "Done (mark complete)" text) t)
                        (do-render-tests--read-only-p buffer)))))
  (:then (null (memq nil ert-gwt--when-value)))
  (:cleanup (support-tests--cleanup-buffers (list "*Full-GTD: Do Session*"))
            (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; The last card is not a card: with nothing left the buffer says the
  ;; session is complete and how much was finished, and still shows the
  ;; conditions so the person knows what they had chosen.
  (:given ((buffer (get-buffer-create "*Full-GTD: Do Session*"))
           (full-gtd-do--session-actions nil)
           (full-gtd-do--session-total-count 4)
           (full-gtd-do--session-context nil)
           (full-gtd-do--session-energy nil)
           (full-gtd-do--session-time-budget nil)))
  (:when (progn (full-gtd-do--render-card buffer)
                (let ((text (do-render-tests--text buffer)))
                  (list (and (string-match-p "\\* Session Complete" text) t)
                        (and (string-match-p "Completed: 4 / 4 tasks" text) t)
                        (and (string-match-p "No more actions matching" text) t)
                        (and (string-match-p "Context.[ ]*|[ ]*All" text) t)
                        (and (string-match-p "Energy.[ ]*|[ ]*Any" text) t)
                        (and (string-match-p "Time.[ ]*|[ ]*Unlimited" text) t)
                        (do-render-tests--read-only-p buffer)))))
  (:then (null (memq nil ert-gwt--when-value)))
  (:cleanup (support-tests--cleanup-buffers (list "*Full-GTD: Do Session*"))))

(ert-gwt-deftest
  ;; A count of one is singular, and an action with no project, context,
  ;; deadline or horizon rows shows none of those rows rather than empty
  ;; ones.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir "* TODO Nothing else\n:PROPERTIES:\n:ID: m1\n:END:\n"))
           (buffer (get-buffer-create "*Full-GTD: Do Session*"))
           (full-gtd-do--session-actions (list (list :id "m1" :file "action.org"
                                                     :headline "Nothing else"
                                                     :status "TODO")))
           (full-gtd-do--session-total-count 1)
           (full-gtd-do--session-context nil)
           (full-gtd-do--session-energy nil)
           (full-gtd-do--session-time-budget nil)))
  (:when (progn (full-gtd-do--render-card buffer)
                (let ((text (do-render-tests--text buffer)))
                  (list (and (string-match-p "Backlog: 1 task remaining" text) t)
                        (null (string-match-p "| Project" text))
                        (and (string-match-p "\\* Nothing else" text) t)
                        (and (string-match-p "Status.[ ]*|[ ]*TODO" text) t)))))
  (:then (null (memq nil ert-gwt--when-value)))
  (:cleanup (support-tests--cleanup-buffers (list "*Full-GTD: Do Session*"))
            (support-tests--remove-dir dir)))

;;;; The commands that move the session forward

(ert-gwt-deftest
  ;; Finishing an action that has no project deletes it -- there is
  ;; nowhere to file a done action without a project -- and the backlog
  ;; count comes down with it.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir "* TODO Two\n:PROPERTIES:\n:ID: c2\n:END:\n"))
           (full-gtd-do--session-actions (list (list :id "c2" :file "action.org"
                                                     :headline "Two" :status "TODO")))
           (full-gtd-do--session-total-count 2)))
  (:when (progn (full-gtd-do--complete-current)
                (list full-gtd-do--session-total-count
                      full-gtd-do--session-actions)))
  (:then (equal ert-gwt--when-value '(1 nil)))
  (:then (support-tests--lacks-p action "TODO Two"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Finishing an action that has a project keeps the entry and marks it
  ;; done, so the project's history stays in the file.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir (concat "* TODO One\n:PROPERTIES:\n:ID: c3\n"
                                ":PROJECT: Website\n:END:\n")))
           (full-gtd-do--session-actions (list (list :id "c3" :file "action.org"
                                                     :headline "One" :status "TODO"
                                                     :project "Website")))
           (full-gtd-do--session-total-count 1)))
  (:when (progn (full-gtd-do--complete-current)
                (list full-gtd-do--session-total-count
                      full-gtd-do--session-actions)))
  (:then (equal ert-gwt--when-value '(0 nil)))
  (:then (support-tests--contains-p action "DONE One"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Skipping is not finishing: the action leaves the list but stays in
  ;; the file exactly as it was.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir "* TODO One\n:PROPERTIES:\n:ID: s1\n:END:\n"))
           (full-gtd-do--session-actions (list (list :id "s1" :file "action.org"
                                                     :headline "One" :status "TODO")
                                               (list :id "s2" :file "action.org"
                                                     :headline "Two" :status "TODO")))))
  (:when (progn (full-gtd-do--skip-current)
                (mapcar (lambda (a) (plist-get a :headline))
                        full-gtd-do--session-actions)))
  (:then (equal ert-gwt--when-value '("Two")))
  (:then (support-tests--contains-p action "TODO One"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Renaming writes the new headline to the file and to the card's own
  ;; copy, so the drawn card and the entry do not disagree afterwards.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir "* TODO One\n:PROPERTIES:\n:ID: rn\n:END:\n"))
           (full-gtd-do--session-actions (list (list :id "rn" :file "action.org"
                                                     :headline "One" :status "TODO")))))
  (:when (cl-letf (((symbol-function 'read-string)
                    (lambda (&rest _) "Renamed")))
           (full-gtd-do--rename-current)
           (plist-get (car full-gtd-do--session-actions) :headline)))
  (:then (equal ert-gwt--when-value "Renamed"))
  (:then (support-tests--contains-p action "TODO Renamed"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; An empty answer to the rename prompt is not a rename, and neither is
  ;; answering nothing at all.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir "* TODO One\n:PROPERTIES:\n:ID: rn2\n:END:\n"))
           (full-gtd-do--session-actions (list (list :id "rn2" :file "action.org"
                                                     :headline "One" :status "TODO")))))
  (:when (cl-letf (((symbol-function 'read-string) (lambda (&rest _) "")))
           (full-gtd-do--rename-current)
           (list (plist-get (car full-gtd-do--session-actions) :headline)
                 (and (support-tests--contains-p action "TODO One") t))))
  (:then (equal ert-gwt--when-value '("One" t)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Jumping lands on the action's own heading, found by id -- not at the
  ;; top of the file.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir
                    "* TODO First\n:PROPERTIES:\n:ID: j1\n:END:\n"
                    "* TODO Second\n:PROPERTIES:\n:ID: j2\n:END:\n"))
           (full-gtd-do--session-actions (list (list :id "j2" :file "action.org"
                                                     :headline "Second" :status "TODO")))))
  (:when (cl-letf (((symbol-function 'pop-to-buffer)
                    (lambda (b &rest _) (set-buffer b))))
           (full-gtd-do--jump-to-current)
           (list (buffer-substring-no-properties
                  (line-beginning-position) (line-end-position))
                 (org-entry-get nil "ID"))))
  (:then (equal ert-gwt--when-value '("* TODO Second" "j2")))
  (:cleanup (support-tests--kill-visiting-buffers dir)
            (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; The conditions prompt reads an empty answer as "no filter", turns the
  ;; minutes answer into a number, and offers the contexts that exist.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir (concat "* TODO One\n:PROPERTIES:\n:ID: pc\n:END:\n"
                                "  @office\n")))
           (answers (list "office" "60" "high"))))
  (:when (cl-letf (((symbol-function 'completing-read)
                    (lambda (&rest _) (pop answers))))
           (full-gtd-do--prompt-conditions)))
  (:then (equal ert-gwt--when-value '("office" 60 "high")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Three blank answers mean no filtering at all, and a time budget of
  ;; nil is what the card prints as unlimited.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir "* TODO One\n:PROPERTIES:\n:ID: pc2\n:END:\n"))))
  (:when (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "")))
           (full-gtd-do--prompt-conditions)))
  (:then (equal ert-gwt--when-value '(nil nil nil)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Rebuilding the session keeps only the actions matching the chosen
  ;; context, sets the backlog to how many are left, and remembers the
  ;; conditions on the buffer it redraws.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (do-render-tests--write
                    dir
                    (concat "* TODO In the office :office:\n:PROPERTIES:\n"
                            ":ID: f1\n:PROJECT: Website\n:END:\n")
                    (concat "* TODO At home :home:\n:PROPERTIES:\n"
                            ":ID: f2\n:PROJECT: Website\n:END:\n")))))
  (:when (with-temp-buffer
           (org-mode)
           (full-gtd-do--refresh-session "office" 60 "low")
           (list full-gtd-do--session-context
                 full-gtd-do--session-time-budget
                 full-gtd-do--session-energy
                 full-gtd-do--session-total-count
                 (mapcar (lambda (a) (plist-get a :headline))
                         full-gtd-do--session-actions))))
  (:then (equal (seq-take ert-gwt--when-value 4) '("office" 60 "low" 1)))
  (:then (equal (nth 4 ert-gwt--when-value) '("In the office")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; The help line and the keymap are the same list of keys; if one is
  ;; edited without the other the person is told about a key that does
  ;; nothing.
  (:given ((messages nil)))
  (:when (cl-letf (((symbol-function 'message)
                    (lambda (fmt &rest args) (push (apply #'format fmt args) messages))))
           (full-gtd-do--session-help)
           (car messages)))
  (:then (string-match-p "C: done" ert-gwt--when-value))
  (:then (string-match-p "RET: jump" ert-gwt--when-value))
  (:then (string-match-p "q: quit" ert-gwt--when-value)))

(provide 'do-render-tests)

;;; do-render-tests.el ends here
