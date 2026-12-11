;;; review-tests.el --- Stories for the review views  -*- lexical-binding: t; -*-

;;; Commentary:

;; Review is where a person looks at everything at once.  The stories read one
;; entry, change one property, then look at the file -- where the person looks
;; next.  Two are about removal, the only part of review that loses something.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'full-gtd-review)
(require 'support-tests)

(defun review-tests--entry (title todo props)
  "Return Org text for one entry titled TITLE.
TODO is the keyword in front of the heading or nil, and PROPS an alist
of property names to values."
  (let ((id (review-tests--id title)))
    (concat "* " (if todo (concat todo " ") "")
            title "\n"
            ":PROPERTIES:\n"
            ":ID: " id "\n"
            (mapconcat (lambda (prop) (format ":%s: %s\n" (car prop) (cdr prop)))
                       props "")
            ":END:\n")))

(defun review-tests--id (title)
  "Return the ID the stories file TITLE under."
  (replace-regexp-in-string " " "-" (downcase title)))

(defun review-tests--file (dir &rest entries)
  "Write ENTRIES into DIR's action.org and return its path."
  (support-tests--write-files
   dir (list (cons "action.org" (mapconcat #'identity entries "\n"))))
  (expand-file-name "action.org" dir))

(defun review-tests--roughly (value)
  "Return VALUE printed, for stories that only care what is in it."
  (format "%S" value))

(defun review-tests--until (&optional days)
  "Return an Org timestamp for today plus DAYS, with no clock time."
  (format-time-string "<%F %a>" (time-add (current-time) (* 86400 (or days 0)))))

;;;; Reading one entry

(ert-gwt-deftest
  ;; The review finds an entry by its ID and reads the properties the
  ;; table shows, without touching the file.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-tests--file
                    dir
                    (review-tests--entry "Mark the draft" "TODO"
                                         (list (cons "PROJECT" "Website")
                                               (cons "DELEGATED" "Mary")))))))
  (:when (list (full-gtd-review--get-property-by-id
                "mark-the-draft" "action.org" "PROJECT")
               (full-gtd-review--get-property-by-id
                "mark-the-draft" "action.org" "DELEGATED")
               (full-gtd-review--get-headline-by-id "mark-the-draft" "action.org")))
  (:then (equal ert-gwt--when-value '("Website" "Mary" "Mark the draft")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Writing a property from the table lands in the file, and removing it
  ;; afterwards leaves no blank property behind.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-tests--file
                    dir
                    (review-tests--entry "Mark the draft" "TODO"
                                         (list (cons "DELEGATED" "Mary")))))))
  (:when (progn
           (full-gtd-review--set-property-by-id
            "mark-the-draft" "action.org" "DELEGATED" "Sam")
           (full-gtd-review--remove-property-by-id
            "mark-the-draft" "action.org" "DELEGATED")
           (full-gtd-review--get-property-by-id
            "mark-the-draft" "action.org" "DELEGATED")))
  (:then (null ert-gwt--when-value))
  (:then (support-tests--lacks-p action ":DELEGATED:"))
  (:then (support-tests--contains-p action "Mark the draft"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A date column shows the day and not the weekday or the clock,
  ;; because a column of full timestamps does not fit on screen.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (support-tests--write-files
                    dir
                    '(("action.org"
                       . "* TODO Mark the draft\nSCHEDULED: <2026-03-02 Mon> DEADLINE: <2026-03-05 Thu>\n:PROPERTIES:\n:ID: mark-the-draft\n:END:\n"))))))
  (:when (list (full-gtd-review--get-scheduled-by-id "mark-the-draft" "action.org")
               (full-gtd-review--get-deadline-by-id "mark-the-draft" "action.org")))
  (:then (equal ert-gwt--when-value '("2026-03-02" "2026-03-05")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; An action with no dates leaves the columns empty rather than showing
  ;; the empty string Org hands back.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-tests--file dir (review-tests--entry "Loose work" "TODO" nil)))))
  (:when (list (full-gtd-review--get-scheduled-by-id "loose-work" "action.org")
               (full-gtd-review--get-deadline-by-id "loose-work" "action.org")))
  (:then (equal ert-gwt--when-value '(nil nil)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Removing an entry

(ert-gwt-deftest
  ;; Deleting an entry takes its subtree and leaves its neighbours where
  ;; they were.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-tests--file
                    dir
                    (review-tests--entry "First" "TODO" nil)
                    (review-tests--entry "Second" "TODO" nil)
                    (review-tests--entry "Third" "TODO" nil)))))
  (:when (progn (full-gtd-review--delete-entry-by-id "second" "action.org")
                (mapcar (lambda (title) (and (support-tests--contains-p action title) t))
                        '("First" "Second" "Third"))))
  (:then (equal ert-gwt--when-value '(t nil t)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Which actions may be removed when finished

(ert-gwt-deftest
  ;; Work that belongs to a project stays in the file; loose work, and an
  ;; action whose PROJECT is blank, has nowhere to keep it and goes.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (support-tests--write-files
                    dir
                    '(("action.org"
                       . "* TODO Mark the draft\n:PROPERTIES:\n:ID: a1\n:PROJECT: Website\n:END:\n\n* TODO Water the plants\n:PROPERTIES:\n:ID: a2\n:END:\n\n* TODO Old chore\n:PROPERTIES:\n:ID: a3\n:PROJECT:\n:END:\n"))))))
  (:when (list (and (full-gtd-review--should-delete-on-completion-p "a1" "action.org") t)
               (and (full-gtd-review--should-delete-on-completion-p "a2" "action.org") t)
               (and (full-gtd-review--should-delete-on-completion-p "a3" "action.org") t)))
  (:then (equal ert-gwt--when-value '(nil t t)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; What the project sections count

(ert-gwt-deftest
  ;; A name in a PROJECT property may hold several projects, and each one
  ;; counts this action as its own.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-tests--file
                    dir
                    (review-tests--entry "Draft the copy" "TODO"
                                         (list (cons "PROJECT" "Website; Marketing")))
                    (review-tests--entry "Book the venue" "TODO"
                                         (list (cons "PROJECT" "Marketing")))
                    (review-tests--entry "Water the plants" "TODO" nil)))))
  (:when (review-tests--roughly (full-gtd-review--collect-all-projects)))
  (:then (string-match-p "Website" ert-gwt--when-value))
  (:then (string-match-p "Marketing" ert-gwt--when-value))
  (:then (null (string-match-p "Water the plants" ert-gwt--when-value)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A project is stuck when it has actions and none of them is still to
  ;; be done, and active while at least one is.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (review-tests--file
                    dir
                    (review-tests--entry "Draft the copy" "DONE"
                                         (list (cons "PROJECT" "Website")))
                    (review-tests--entry "Send the deck" "TODO"
                                         (list (cons "PROJECT" "Launch")))
                    (review-tests--entry "Old chore" "DONE"
                                         (list (cons "PROJECT" "Closed")))))))
  (:when (list (review-tests--roughly (full-gtd-review--collect-stuck-projects))
               (review-tests--roughly (full-gtd-review--collect-active-projects))))
  (:then (string-match-p "Website" (nth 0 ert-gwt--when-value)))
  (:then (string-match-p "Closed" (nth 0 ert-gwt--when-value)))
  (:then (null (string-match-p "Launch" (nth 0 ert-gwt--when-value))))
  (:then (string-match-p "Launch" (nth 1 ert-gwt--when-value)))
  (:then (null (string-match-p "Website" (nth 1 ert-gwt--when-value))))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Deadlines and the week ahead

(ert-gwt-deftest
  ;; The weekly review looks a week ahead: a deadline in two days is on
  ;; the list and one next month is not.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (initialized (full-gtd-init-initialize))
           (action (support-tests--write-files
                    dir
                    (list
                     (cons "action.org"
                           (concat "* TODO Soon\nDEADLINE: " (review-tests--until 2)
                                   "\n:PROPERTIES:\n:ID: d1\n:END:\n\n"
                                   "* TODO Far\nDEADLINE: " (review-tests--until 30)
                                   "\n:PROPERTIES:\n:ID: d2\n:END:\n\n"
                                   "* TODO Undated\n:PROPERTIES:\n:ID: d3\n:END:\n")))))))
  (:when (review-tests--roughly (full-gtd-review--collect-upcoming-deadlines)))
  (:then (string-match-p "Soon" ert-gwt--when-value))
  (:then (null (string-match-p "Far" ert-gwt--when-value)))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Activating a someday item

(ert-gwt-deftest
  ;; Turning a someday item into work asks the person for the conditions
  ;; it needs, and takes their answers as given.
  (:given ((answers (list "office" "" "Website"))
           ((symbol-function 'full-gtd-core-read-property-with-completion)
            (lambda (&rest _) (pop answers)))
           ((symbol-function 'full-gtd-core-read-date)
            (lambda (&rest _) nil))))
  (:when (full-gtd-review--collect-activation-attributes nil))
  (:then (equal (alist-get 'context ert-gwt--when-value) "office"))
  (:then (equal (alist-get 'project ert-gwt--when-value) "Website"))
  (:then (equal (or (alist-get 'schedule ert-gwt--when-value) "") "")))

;;;; Refreshing

(ert-gwt-deftest
  ;; Refreshing outside a review view says so rather than guessing which
  ;; view to rebuild.
  (:given ((full-gtd-review--current-view-type nil)
           (messages nil)
           ((symbol-function 'message)
            (lambda (text &rest _) (push text messages) nil))))
  (:when (progn (full-gtd-review--refresh-view) messages))
  (:then (member "Cannot refresh this view" ert-gwt--when-value))
  (:then (equal (length ert-gwt--when-value) 1)))

(provide 'review-tests)

;;; review-tests.el ends here
