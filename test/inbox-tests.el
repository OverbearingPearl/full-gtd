;;; inbox-tests.el --- Stories for the inbox routines  -*- lexical-binding: t; -*-

;;; Commentary:

;; An inbox entry has not been given a home yet.  These stories cover
;; turning answers into properties, reading a destination key, the staging
;; table, and the moves that empty the file.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'support-tests)

(defvar inbox-tests--keys nil
  "Keys the destination prompt will see, in the order it asks.")

(defvar inbox-tests--answers nil
  "Answers the clarify prompt will see, in the order it asks.")

(defvar inbox-tests--captured nil
  "The value a story's :when wants to keep for its :then clauses.")

(defvar inbox-tests--prompts nil
  "The prompts a story's stubs were asked, most recent first.")

(defvar inbox-tests--moves nil
  "The moves a story's `full-gtd-inbox--do-move' stub was asked to make.")

;;;; Turning answers into properties

(ert-gwt-deftest
  (:given ((fields '((context . " office ")
                     (schedule . "2026-03-01")
                     (deadline . "")
                     (delegate . " Sam ")
                     (project . "Website")))))
  (:when (setq inbox-tests--captured (full-gtd-inbox--fields-to-props fields)))
  ;; Note: an empty answer is NOT left out -- the function tests `when', and
  ;; "" is non-nil, so it still writes the property with no value.  The
  ;; order below is the order the caller passes the fields in, not the order
  ;; the alist is written in.
  (:then (string= inbox-tests--captured
                  "office\n:SCHEDULED:2026-03-01:\n:DEADLINE::\n:DELEGATED:Sam:\n:PROJECT:Website:")))

(ert-gwt-deftest
  (:given ((fields '((context . "") (schedule . "") (deadline . "")
                     (delegate . "") (project . "")))))
  (:when (setq inbox-tests--captured (full-gtd-inbox--fields-to-props fields)))
  ;; All-empty answers still produce every property, with blank values.
  (:then (string= inbox-tests--captured
                  "\n:SCHEDULED::\n:DEADLINE::\n:DELEGATED::\n:PROJECT::")))

(ert-gwt-deftest
  ;; The properties string is applied to the entry the headline names.
  (:given ((buffer (generate-new-buffer " *inbox parse*"))))
  (:when (with-current-buffer buffer
           (org-mode)
           (insert "* TODO Task\n:PROPERTIES:\n:ID: p1\n:END:\n")
           (goto-char (point-min))
           (full-gtd-inbox--parse-properties-string
            ":SCHEDULED:2026-03-01:\n:DELEGATED:Sam:Park:\n@office")))
  (:then (with-current-buffer buffer
           (org-entry-get nil "DELEGATED")))
  (:then (with-current-buffer buffer
           (buffer-substring-no-properties (point-min) (point-max))))
  (:cleanup (kill-buffer buffer)))

;;;; Reading the destination

(ert-gwt-deftest
  ;; An upper-case key is the same answer as the lower-case one.
  (:given ((inbox-tests--keys (list [?A]))
           ((symbol-function 'read-key-sequence)
            (lambda (&optional _) (pop inbox-tests--keys)))
           ((symbol-function 'message) (lambda (&rest _) nil))
           ((symbol-function 'sit-for) (lambda (&optional _ _) nil))
           ((symbol-function 'redisplay) (lambda (&optional _ _) nil))))
  (:when (setq inbox-tests--captured
               (full-gtd-inbox--read-destination-key "Buy milk")))
  (:then (eq inbox-tests--captured ?a)))

(ert-gwt-deftest
  ;; A key that means nothing re-asks instead of guessing.
  (:given ((inbox-tests--keys (list [?z] [?t]))
           ((symbol-function 'read-key-sequence)
            (lambda (&optional _) (pop inbox-tests--keys)))
           ((symbol-function 'message) (lambda (&rest _) nil))
           ((symbol-function 'sit-for) (lambda (&optional _ _) nil))
           ((symbol-function 'redisplay) (lambda (&optional _ _) nil))))
  (:when (setq inbox-tests--captured
               (full-gtd-inbox--read-destination-key "Buy milk")))
  (:then (eq inbox-tests--captured ?t))
  (:then (null inbox-tests--keys)))

(ert-gwt-deftest
  ;; C-g is refusal, not an invalid key: it is not retried.
  (:given ((inbox-tests--keys (list [7] [?t]))
           (support-tests--caught-error nil)
           ((symbol-function 'read-key-sequence)
            (lambda (&optional _) (pop inbox-tests--keys)))
           ((symbol-function 'message) (lambda (&rest _) nil))
           ((symbol-function 'sit-for) (lambda (&optional _ _) nil))
           ((symbol-function 'redisplay) (lambda (&optional _ _) nil))))
  (:when (support-tests--catch
           (setq inbox-tests--captured
                 (full-gtd-inbox--read-destination-key "Buy milk"))))
  (:then (eq support-tests--caught-error 'quit))
  (:then (equal inbox-tests--keys (list [?t]))))

(ert-gwt-deftest
  ;; A window command typed at the prompt is carried out, then the
  ;; question is asked again.
  (:given ((inbox-tests--keys (list [?\C-x ?o] [?s]))
           (inbox-tests--moves nil)
           ((symbol-function 'read-key-sequence)
            (lambda (&optional _) (pop inbox-tests--keys)))
           ((symbol-function 'execute-kbd-macro)
            (lambda (seq &optional _ _) (push seq inbox-tests--moves)))
           ((symbol-function 'message) (lambda (&rest _) nil))
           ((symbol-function 'sit-for) (lambda (&optional _ _) nil))
           ((symbol-function 'redisplay) (lambda (&optional _ _) nil))))
  (:when (setq inbox-tests--captured
               (full-gtd-inbox--read-destination-key "Buy milk")))
  (:then (eq inbox-tests--captured ?s))
  (:then (equal inbox-tests--moves (list [?\C-x ?o]))))

;;;; Clarifying

(ert-gwt-deftest
  (:given ((inbox-tests--answers (list "  Buy organic milk  " ""))
           ((symbol-function 'read-string)
            (lambda (&rest _) (pop inbox-tests--answers)))))
  (:when (setq inbox-tests--captured
               (full-gtd-inbox--clarify-entry "milk" "Old note")))
  ;; A blank notes answer clears the note rather than keeping it.
  (:then (equal inbox-tests--captured (cons "Buy organic milk" nil))))

(ert-gwt-deftest
  (:given ((inbox-tests--answers (list "   " "Check the brand"))
           ((symbol-function 'read-string)
            (lambda (&rest _) (pop inbox-tests--answers)))))
  (:when (setq inbox-tests--captured
               (full-gtd-inbox--clarify-entry "milk" nil)))
  ;; A blank title keeps the old one, which is what nil says.
  (:then (equal inbox-tests--captured (cons nil "Check the brand"))))

;;;; Contexts and attributes

(ert-gwt-deftest
  ;; The context just given is offered again on the next entry.
  (:given ((full-gtd-inbox--last-context nil)
           (inbox-tests--answers (list "office" ""))
           ((symbol-function 'full-gtd-core-read-property-with-completion)
            (lambda (&rest _) (pop inbox-tests--answers)))))
  (:when (setq inbox-tests--captured
               (list (full-gtd-inbox--read-context)
                     (full-gtd-inbox--read-context)
                     full-gtd-inbox--last-context)))
  (:then (equal inbox-tests--captured '("office" "" "office"))))

(ert-gwt-deftest
  ;; With a context and a project already decided, only the planning
  ;; questions are asked.
  (:given ((inbox-tests--prompts nil)
           ((symbol-function 'full-gtd-inbox--read-context)
            (lambda () (push 'context inbox-tests--prompts) ""))
           ((symbol-function 'full-gtd-core-read-date)
            (lambda (kind) (push kind inbox-tests--prompts) "2026-03-01"))
           ((symbol-function 'full-gtd-inbox--read-delegate)
            (lambda () (push 'delegate inbox-tests--prompts) "Sam"))
           ((symbol-function 'full-gtd-inbox--read-project)
            (lambda () (push 'project inbox-tests--prompts) "Website"))))
  (:when (setq inbox-tests--captured
               (full-gtd-inbox--collect-action-attrs nil "office" "Website")))
  (:then (equal inbox-tests--captured
                '((context . "office") (schedule . "2026-03-01")
                  (deadline . "2026-03-01") (delegate . "Sam")
                  (project . "Website"))))
  (:then (equal (reverse inbox-tests--prompts) '(schedule deadline delegate))))

(ert-gwt-deftest
  ;; With nothing decided, every question is asked.
  (:given ((inbox-tests--prompts nil)
           ((symbol-function 'full-gtd-inbox--read-context)
            (lambda () (push 'context inbox-tests--prompts) "office"))
           ((symbol-function 'full-gtd-core-read-date)
            (lambda (kind) (push kind inbox-tests--prompts) ""))
           ((symbol-function 'full-gtd-inbox--read-delegate)
            (lambda () (push 'delegate inbox-tests--prompts) ""))
           ((symbol-function 'full-gtd-inbox--read-project)
            (lambda () (push 'project inbox-tests--prompts) "Website"))))
  (:when (setq inbox-tests--captured
               (full-gtd-inbox--collect-action-attrs nil "" "")))
  (:then (equal (reverse inbox-tests--prompts)
                '(context schedule deadline delegate project)))
  (:then (cdr (assoc 'project inbox-tests--captured))))

;;;; The staging table

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           (staging nil)))
  (:when (progn
           (full-gtd-init-initialize)
           (support-tests--write-files
            dir '(("inbox.org" .
                   "* Call the plumber
:PROPERTIES:
:CREATED: [2020-01-01 Wed 10:00]
:END:
* Idea with a | pipe
")))
           (setq staging (full-gtd-inbox--create-staging-buffer
                          inbox " *story staging*"))))
  (:then (equal (buffer-name staging) " *story staging*"))
  (:then (string-match-p "Call the plumber" (support-tests--contents inbox)))
  (:then (with-current-buffer staging
           (string-match-p "\\\\vert{}" (buffer-substring-no-properties
                                          (point-min) (point-max)))))
  (:then (with-current-buffer staging
           (string-match-p "N/A" (buffer-substring-no-properties
                                   (point-min) (point-max)))))
  (:cleanup
   (support-tests--cleanup-buffers (list " *story staging*"))
   (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A filter keeps only the entries the story cares about.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           (staging nil)))
  (:when (progn
           (full-gtd-init-initialize)
           (support-tests--write-files
            dir '(("inbox.org" .
                   "* Brainstormed idea
:PROPERTIES:
:BRAINSTORM: t
:END:
* Ordinary task
")))
           (setq staging (full-gtd-inbox--create-staging-buffer
                          inbox " *story staging*"
                          (lambda () (equal (org-entry-get nil "BRAINSTORM") "t"))))))
  (:then (with-current-buffer staging
           (buffer-substring-no-properties (point-min) (point-max))))
  (:cleanup
   (support-tests--cleanup-buffers (list " *story staging*"))
   (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           (staging nil)
           (seen nil)))
  (:when (progn
           (full-gtd-init-initialize)
           (support-tests--write-files
            dir '(("inbox.org" . "* One\n* Two\n* Three\n")))
           (setq staging (full-gtd-inbox--create-staging-buffer
                          inbox " *story staging*"))
           (full-gtd-inbox--map-entries
            staging (lambda (headline ref tags)
                      (push (list headline (cdr ref) tags) seen)))))
  (:then (equal (mapcar #'car (reverse seen)) '("One" "Two" "Three")))
  (:then (equal (mapcar #'cadr (reverse seen)) '(3 4 5)))
  (:cleanup
   (support-tests--cleanup-buffers (list " *story staging*"))
   (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Marking an entry says what became of it, and the mark survives a
  ;; later edit to the same row.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           (staging nil)))
  (:when (progn
           (full-gtd-init-initialize)
           (support-tests--write-files
            dir '(("inbox.org" . "* Trash me\n* Do me now\n")))
           (setq staging (full-gtd-inbox--create-staging-buffer
                          inbox " *story staging*"))
           (with-current-buffer staging
             (full-gtd-inbox--mark-deleted-impl 3)
             (full-gtd-inbox--mark-executed-impl 4)
             (full-gtd-inbox--stage-change-impl 3 1 "Trash me later"))))
  (:then (with-current-buffer staging
           (list full-gtd-inbox--marked-deleted-rows
                 full-gtd-inbox--marked-executed-rows)))
  (:then (with-current-buffer staging
           (buffer-substring-no-properties (point-min) (point-max))))
  (:cleanup
   (support-tests--cleanup-buffers (list " *story staging*"))
   (support-tests--remove-dir dir)))

;;;; Capturing and emptying

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           ((symbol-function 'read-string)
            (lambda (&rest _) "Buy milk; Call the bank；Pay tax"))))
  (:when (progn (full-gtd-init-initialize)
                (full-gtd-inbox--capture)))
  (:then (support-tests--contains-p inbox "\\* Buy milk"))
  (:then (support-tests--contains-p inbox "\\* Call the bank"))
  (:then (support-tests--contains-p inbox "\\* Pay tax"))
  (:then (support-tests--contains-p inbox ":CREATED: "))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (inbox (expand-file-name "inbox.org" dir))
           (inbox-tests--moves nil)
           ((symbol-function 'full-gtd-inbox--do-move)
            (lambda (&rest args) (push args inbox-tests--moves)))))
  (:when (progn
           (full-gtd-init-initialize)
           (support-tests--write-files dir '(("inbox.org" . "")))
           (setq inbox-tests--captured
                 (progn
                   (setq full-gtd-inbox--pending-moves
                         '(("Raw task" "action.org" "" nil nil nil)))
                   (full-gtd-inbox--apply-pending-moves)))))
  ;; The last move leaves the inbox empty, and an empty inbox is removed.
  (:then (eq inbox-tests--captured t))
  (:then (null (file-exists-p inbox)))
  (:then (equal (car inbox-tests--moves)
                '("Raw task" "action.org" "" nil nil nil nil)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; A task that becomes an action leaves the inbox and shows up in
  ;; action.org, still an ordinary todo.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir))))
  (:when (progn
           (full-gtd-init-initialize)
           (support-tests--write-files
            dir '(("inbox.org" . "* Raw task\n:PROPERTIES:\n:ID: d1\n:END:\n")))
           (full-gtd-inbox--do-move "Raw task" "action.org" "" nil nil nil)))
  (:then (support-tests--contains-p action "Raw task"))
  (:then (support-tests--inbox-empty-p dir))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Trash is the one move with nowhere to go.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)))
  (:when (progn
           (full-gtd-init-initialize)
           (support-tests--write-files
            dir '(("inbox.org" . "* Forgotten idea\n:PROPERTIES:\n:ID: d2\n:END:\n")))
           (full-gtd-inbox--do-move "Forgotten idea" nil "" nil nil nil)))
  (:then (support-tests--lacks-p (expand-file-name "inbox.org" dir)
                                 "Forgotten idea"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  ;; Nothing to process still says so, rather than opening an empty table.
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)))
  (:when (progn (full-gtd-init-initialize)
                (full-gtd-inbox--process)))
  (:then (with-current-buffer "*Full-GTD: Inbox*"
           (buffer-substring-no-properties (point-min) (point-max))))
  (:cleanup
   (support-tests--cleanup-buffers (list "*Full-GTD: Inbox*"))
   (support-tests--remove-dir dir)))

(provide 'inbox-tests)

;;; inbox-tests.el ends here
