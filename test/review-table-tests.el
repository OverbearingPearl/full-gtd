;;; review-table-tests.el --- Stories for the review table  -*- lexical-binding: t; -*-

;;; Commentary:

;; The review is one big table: actions, projects, inbox, no-project work.
;; These stories build the table's data from sections, render it, and read
;; the numbers the project columns show.  None of them needs a window.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'full-gtd-review)
(require 'support-tests)

(defun review-table-tests--file (dir &rest bodies)
  "Write BODIES into DIR's action.org and return its path."
  (support-tests--write-files
   dir (list (cons "action.org" (mapconcat #'identity bodies "\n"))))
  (expand-file-name "action.org" dir))

(defun review-table-tests--task (title todo props &optional planning)
  "Return Org text for TITLE with TODO keyword TODO, PROPS and PLANNING.
PLANNING is the SCHEDULED/DEADLINE line, which Org only reads when it sits
directly under the heading, before the property drawer."
  (concat "* " (if todo (concat todo " ") "")
          title "\n"
          (or planning "")
          ":PROPERTIES:\n"
          ":ID: " (replace-regexp-in-string " " "-" (downcase title)) "\n"
          (mapconcat (lambda (prop) (format ":%s: %s\n" (car prop) (cdr prop)))
                     props "")
          ":END:\n"))

(defun review-table-tests--text (buffer)
  "Return BUFFER's text without properties."
  (with-current-buffer buffer
    (buffer-substring-no-properties (point-min) (point-max))))

;;;; Turning sections into data

(ert-gwt-deftest
  ;; Each section is labelled by its shape: a dotted tail says project or
  ;; project-tasks, the title says inbox and no-project -- and only the
  ;; ordinary sections put their rows in the map the cursor walks.
  (:given ((sections
            (list (cons "Action" '(("A" "a1" "action.org" "TODO")))
                  (cons "Inbox" '(("B" "b1" "inbox.org")))
                  (cons "No Project Actions" '(("C" "c1" "action.org")))
                  (cons "Stuck" (cons '(("P" nil "action.org")) 'project))
                  (cons "Action" (cons '(("D" "d1" "action.org")) 'project-tasks))))))
  (:when (full-gtd-review--build-table-data sections))
  (:then (equal (mapcar #'cadr (car ert-gwt--when-value))
                '(standard inbox no-project project project-tasks)))
  (:then (equal (let ((map (cdr (assq :entry-map (cdr ert-gwt--when-value)))))
                  (list (aref map 0) (aref map 1)))
                '(("a1" . "action.org") ("d1" . "action.org"))))
  (:then (equal (cdr (assq :entry-index (cdr ert-gwt--when-value))) 2)))

(ert-gwt-deftest
  ;; Nothing to review still gives a buffer that says so, and it is
  ;; read-only so a stray key cannot edit it.
  (:given ((buffer (get-buffer-create " *review empty*"))))
  (:when (list (with-current-buffer
                   (full-gtd-review--render-table buffer nil nil)
                 (buffer-substring-no-properties (point-min) (point-max)))
               (with-current-buffer buffer buffer-read-only)))
  (:then (equal ert-gwt--when-value '("(No entries to review)\n" t)))
  (:cleanup (when (buffer-live-p buffer) (kill-buffer buffer))))

(ert-gwt-deftest
  ;; A section of actions becomes a table with a header and the action in
  ;; it -- the shape the person actually reads on screen.
  (:given ((buffer (get-buffer-create " *review rows*"))
           (sections
            (list (cons "Action"
                        (list (list "Mark the draft" "mark-the-draft" "action.org"
                                    "TODO" "" "" "office" "Mary" "Website")))))))
  (:when (progn
           (full-gtd-review--create-table-buffer (buffer-name buffer) sections)
           (let ((text (review-table-tests--text buffer)))
             (list (and (string-match-p "^\\*\\* Action" text) t)
                     (and (string-match-p "Headline" text) t)
                     (and (string-match-p "Mark the draft" text) t)
                     (with-current-buffer buffer buffer-read-only)))))
  (:then (equal ert-gwt--when-value '(t t t t)))
  (:cleanup (when (buffer-live-p buffer) (kill-buffer buffer))))

;;;; Reading the files behind the table

(ert-gwt-deftest
  ;; A project named twice, and once with a semicolon, is still one
  ;; project each -- the columns must not grow duplicates.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-table-tests--file
                    dir
                    (review-table-tests--task "One" "TODO" (list (cons "PROJECT" "Alpha; Beta")))
                    (review-table-tests--task "Two" "TODO" (list (cons "PROJECT" "Beta")))))))
  (:when (full-gtd-review--collect-all-projects))
  (:then (equal ert-gwt--when-value '("Alpha" "Beta")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; The project row counts the finished work separately and shows the
  ;; soonest deadline, so a project with one action left reads honestly.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-table-tests--file
                    dir
                    (review-table-tests--task
                     "Later" "TODO"
                     (list (cons "PROJECT" "Alpha")
                           (cons "L3_AREA" "Work")
                           (cons "L4_GOAL" "Ship"))
                     "DEADLINE: <2026-03-20 Fri>\n")
                    (review-table-tests--task
                     "Sooner" "TODO" (list (cons "PROJECT" "Alpha"))
                     "DEADLINE: <2026-03-05 Thu>\n")
                    (review-table-tests--task
                     "Shipped" "DONE" (list (cons "PROJECT" "Alpha")))
                    (review-table-tests--task
                     "Elsewhere" "TODO" (list (cons "PROJECT" "Beta")))))))
  (:when (full-gtd-review--get-project-stats "Alpha"))
  (:then (equal (list (nth 0 ert-gwt--when-value)
                      (nth 1 ert-gwt--when-value)
                      (nth 2 ert-gwt--when-value))
                '("3" "2" "1")))
  (:then (string-match-p "2026-03-05" (nth 3 ert-gwt--when-value)))
  (:then (equal (list (nth 4 ert-gwt--when-value) (nth 5 ert-gwt--when-value))
                '("Work" "Ship")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A project whose every action is finished is the one that is stuck:
  ;; nothing left to do, but still holding a name.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-table-tests--file
                    dir
                    (review-table-tests--task
                     "Shipped" "DONE" (list (cons "PROJECT" "Alpha")))
                    (review-table-tests--task
                     "Still open" "TODO" (list (cons "PROJECT" "Beta")))))))
  (:when (let ((stuck (format "%S" (full-gtd-review--collect-stuck-projects))))
           (list (and (string-match-p "Alpha" stuck) t)
                 (and (string-match-p "Beta" stuck) t))))
  (:then (equal ert-gwt--when-value '(t nil)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; The daily and weekly walks through the files

(defun review-table-tests--day (days)
  "Return the date DAYS from today, as Org writes it."
  (format-time-string "%Y-%m-%d %a"
                      (time-add (current-time) (days-to-time days))))

(defun review-table-tests--heads (buffer)
  "Return the headings that appear in BUFFER, in order."
  (with-current-buffer buffer
    (let ((heads '()))
      (dolist (line (split-string
                     (buffer-substring-no-properties (point-min) (point-max))
                     "\n"))
        (when (string-prefix-p "** " line)
          (push (string-trim (substring line 3)) heads)))
      (nreverse heads))))

(defun review-table-tests--text-of (buffer)
  "Return BUFFER's text, or nil when BUFFER does not exist."
  (when (get-buffer buffer)
    (review-table-tests--text (get-buffer buffer))))

(ert-gwt-deftest
  ;; The daily review asks four questions of the files: what is scheduled
  ;; for today, what else is open, what was finished today, and what is
  ;; still in the inbox.  All four sections appear, in that order.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (files (progn
                    (support-tests--write-files
                     dir
                     (list (cons "action.org"
                                 (concat
                                  (review-table-tests--task
                                   "Ring the bell" "TODO" (list (cons "PROJECT" "Alpha"))
                                   (format "SCHEDULED: <%s>\n" (review-table-tests--day 0)))
                                  (review-table-tests--task "Clear the desk" "TODO" nil)
                                  (review-table-tests--task "Ship it" "DONE" nil)))
                           (cons "inbox.org"
                                 (review-table-tests--task "Buy stamps" nil nil))
                           (cons "someday.org" "")
                           (cons "reference.org" "")))
                    dir))))
  (:when (cl-letf (((symbol-function 'switch-to-buffer)
                    (lambda (buffer &rest _) buffer))
                   ((symbol-function 'delete-other-windows) #'ignore)
                   ((symbol-function 'full-gtd-review-view-mode) #'ignore))
           (full-gtd-review--daily)
           (let ((text (review-table-tests--text-of "*Full-GTD Daily Review*")))
             (list (review-table-tests--heads "*Full-GTD Daily Review*")
                   (with-current-buffer "*Full-GTD Daily Review*"
                     full-gtd-review--current-view-type)
                   (with-current-buffer "*Full-GTD Daily Review*" buffer-read-only)
                   (and (string-match-p "Ring the bell" text) t)
                   (and (string-match-p "Clear the desk" text) t)
                   (and (string-match-p "Buy stamps" text) t)))))
  (:then (equal (nth 0 ert-gwt--when-value)
                '("action.org - Today" "action.org - Completed Today"
                  "action.org - Next Actions" "inbox.org - Inbox")))
  (:then (eq (nth 1 ert-gwt--when-value) 'daily))
  (:then (eq (nth 2 ert-gwt--when-value) t))
  (:then (equal (nthcdr 3 ert-gwt--when-value) '(t t t)))
  (:cleanup (progn
              (when (get-buffer "*Full-GTD Daily Review*")
                (kill-buffer "*Full-GTD Daily Review*"))
              (support-tests--remove-dir dir))))

(ert-gwt-deftest
  ;; The weekly review is eleven sections in GTD order, from the inbox
  ;; that must be emptied to the reference material that just sits there.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (files (progn
                    (support-tests--write-files
                     dir
                     (list (cons "action.org"
                                 (concat
                                  (review-table-tests--task
                                   "Ring the bell" "TODO" (list (cons "PROJECT" "Alpha"))
                                   (format "DEADLINE: <%s>\n" (review-table-tests--day 2)))
                                  (review-table-tests--task
                                   "Far off" "TODO" (list (cons "PROJECT" "Alpha"))
                                   (format "DEADLINE: <%s>\n" (review-table-tests--day 40)))
                                  (review-table-tests--task
                                   "Past due" "TODO" nil
                                   (format "DEADLINE: <%s>\n" (review-table-tests--day -3)))
                                  (review-table-tests--task
                                   "Waiting" "TODO" (list (cons "DELEGATED" "Mary")))
                                  (review-table-tests--task "Clear the desk" "TODO" nil)
                                  (review-table-tests--task "Ship it" "DONE" nil)))
                           (cons "inbox.org"
                                 (review-table-tests--task "Buy stamps" nil nil))
                           (cons "someday.org"
                                 (review-table-tests--task "Learn to sail" nil nil))
                           (cons "reference.org"
                                 (review-table-tests--task "The manual" nil nil))))
                    dir))))
  (:when (cl-letf (((symbol-function 'switch-to-buffer)
                    (lambda (buffer &rest _) buffer))
                   ((symbol-function 'delete-other-windows) #'ignore)
                   ((symbol-function 'full-gtd-review-view-mode) #'ignore))
           (full-gtd-review--weekly)
           (let ((text (review-table-tests--text-of "*Full-GTD Weekly Review*"))
                 (heads (review-table-tests--heads "*Full-GTD Weekly Review*")))
             (list (length heads)
                   (cl-every (lambda (head) (and (member head heads) t))
                             '("inbox.org - Inbox"
                               "action.org - Overdue"
                               "action.org - Upcoming Deadlines"
                               "action.org - Completed"
                               "action.org - Delegated"
                               "action.org - Next Actions"
                               "Projects - Stuck"
                               "Projects - Active"
                               "action.org - No Project"
                               "someday.org - Someday"
                               "reference.org - Reference"))
                   (with-current-buffer "*Full-GTD Weekly Review*"
                     full-gtd-review--current-view-type)
                   (with-current-buffer "*Full-GTD Weekly Review*" buffer-read-only)
                   (and (string-match-p "Ring the bell" text) t)
                   (and (string-match-p "Learn to sail" text) t)
                   (and (string-match-p "The manual" text) t)))))
  (:then (equal (nth 0 ert-gwt--when-value) 11))
  (:then (eq (nth 1 ert-gwt--when-value) t))
  (:then (eq (nth 2 ert-gwt--when-value) 'weekly))
  (:then (eq (nth 3 ert-gwt--when-value) t))
  (:then (equal (nthcdr 4 ert-gwt--when-value) '(t t t)))
  (:cleanup (progn
              (when (get-buffer "*Full-GTD Weekly Review*")
                (kill-buffer "*Full-GTD Weekly Review*"))
              (support-tests--remove-dir dir))))

(provide 'review-table-tests)

;;; review-table-tests.el ends here
