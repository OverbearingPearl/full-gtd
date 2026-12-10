;;; support-tests.el --- Shared helpers for the Full-GTD stories  -*- lexical-binding: t; -*-

;;; Commentary:

;; Every Full-GTD test is one `ert-gwt-deftest' story: a :given that
;; builds the world, a :when that acts on it, and :then clauses that
;; state what a person would see afterwards.  The helpers here keep

;;; Code:

(require 'cl-lib)

(defun support-tests--temp-dir ()
  "Return a fresh, empty directory for one story.
The caller is responsible for removing it in a :cleanup clause; see
`support-tests--remove-dir'."
  (make-temp-file "full-gtd-test-" t))

(defun support-tests--kill-visiting-buffers (dir)
  "Kill every buffer visiting a file under DIR.
Drop its unsaved changes rather than ask about them, so a story that
leaves a modified buffer behind cannot block in batch."
  (let ((prefix (file-name-as-directory (expand-file-name dir))))
    (dolist (buffer (buffer-list))
      (let ((file (buffer-file-name buffer)))
        (when (and file (string-prefix-p prefix file))
          (with-current-buffer buffer
            (set-buffer-modified-p nil))
          (kill-buffer buffer))))))

(defun support-tests--remove-dir (dir)
  "Kill buffers visiting files under DIR, then delete DIR.
This is the :cleanup a story uses after `support-tests--temp-dir'.  The
buffers go first: `delete-directory' under a visiting buffer leaves a
modified buffer behind for the next story to trip over."
  (when (file-directory-p dir)
    (support-tests--kill-visiting-buffers dir)
    (delete-directory dir t)))

(defun support-tests--write-files (dir specs)
  "Create files under DIR from SPECS.
Each spec is (NAME . CONTENT).  CONTENT is either a string or a list of
lines, which are joined with newlines."
  (dolist (spec specs)
    (let ((path (expand-file-name (car spec) dir))
          (content (cdr spec)))
      (with-temp-file path
        (insert (if (stringp content)
                    content
                  (mapconcat #'identity content "\n")))))))

(defun support-tests--contents (file)
  "Return the contents of FILE as a string, or nil when FILE is absent."
  (when (file-exists-p file)
    (with-temp-buffer
      (insert-file-contents file)
      (buffer-string))))

(defun support-tests--contains-p (file pattern)
  "Return non-nil when FILE has a match for regexp PATTERN.
An absent FILE contains nothing, so this is nil rather than an error."
  (let ((contents (support-tests--contents file)))
    (and contents (string-match-p pattern contents))))

(defun support-tests--lacks-p (file pattern)
  "Return non-nil when FILE has no match for regexp PATTERN.
A file that is not there lacks everything, so an absent FILE answers t
rather than signalling: a story that asks whether something was written
should fail on the missing file, not on the helper."
  (let ((contents (support-tests--contents file)))
    (or (null contents)
        (null (string-match-p pattern contents)))))

(defun support-tests--containing (file pattern)
  "Return (FOUND . CONTENT) for regexp PATTERN in FILE.
FOUND is the match position, or nil when PATTERN is absent; CONTENT is
the whole of FILE, so a failing story can report what the file actually
held instead of only that the pattern was missing.  An absent FILE
gives (nil . nil)."
  (let ((contents (support-tests--contents file)))
    (cons (and contents (string-match-p pattern contents)) contents)))

(defvar support-tests--caught-error nil
  "The condition a `support-tests--catch' story saw, or nil.
Bound to nil in a story's :given and set by the catcher, so the :then
clause can say what the person's interruption did.")

(defmacro support-tests--catch (form)
  "Evaluate FORM, recording a quit or error in `support-tests--caught-error'.
Return the value of FORM when it finishes, else the caught symbol.  A
story about an interrupted action writes this around :when and then asks
whether the files were left alone."
  (declare (indent 0))
  `(condition-case nil
       ,form
     (quit (setq support-tests--caught-error 'quit))
     (error (setq support-tests--caught-error 'error))))

(defun support-tests--cleanup-buffers (names)
  "Kill each buffer named in NAMES, ignoring names that are not live.
A buffer left read-only by a mode is made writable first, so cleanup
cannot fail on the buffer it was meant to remove."
  (dolist (name names)
    (when-let* ((buffer (get-buffer name)))
      (with-current-buffer buffer
        (setq buffer-read-only nil)
        (set-buffer-modified-p nil))
      (condition-case nil
          (kill-buffer buffer)
        (error nil)))))

(defun support-tests--read-entry (dir name)
  "Return the contents of NAME under DIR, or nil when it is absent."
  (support-tests--contents (expand-file-name name dir)))

(defun support-tests--inbox-empty-p (dir)
  "Return non-nil when DIR's inbox.org is missing or has no content."
  (let ((inbox (expand-file-name "inbox.org" dir)))
    (or (not (file-exists-p inbox))
        (= 0 (file-attribute-size (file-attributes inbox))))))

(defun support-tests--make-entry (headline status id project &optional context)
  "Build an entry list in the shape `full-gtd-core-filter-entries' produces.
HEADLINE is the heading text, STATUS the todo keyword, ID the entry
identifier and PROJECT the project string, nil for a loose action.
CONTEXT is the optional context tag and defaults to an empty string."
  (list headline "@tag" status nil nil project "2026-01-01" id
        "action.org" nil (or context "") nil nil nil nil))

(defun support-tests--stats (&optional l6p l3)
  "Return a project statistics list (TOTAL TODO DONE L6P L6PR L5 L4 L3).
L6P and L3 stand in for the purpose and area slots so a story can vary
the horizon text it is interested in.  The numbers match what
`full-gtd-project-utils--collect-project-statistics' returns."
  (list 2 1 1 (or l6p "Purpose") "" "Vision" "Goal" (or l3 "Work")))

(defun support-tests--action (status done-p headline id &optional context)
  "Return one action alist in the shape the domain grouping produces.
STATUS is the todo keyword string, DONE-P marks completion, HEADLINE is
the text shown on the row and ID the entry identifier.  CONTEXT is the
optional context tag and defaults to an empty string."
  (list (cons 'status status)
        (cons 'done-p done-p)
        (cons 'headline headline)
        (cons 'id id)
        (cons 'context (or context ""))))

(defun support-tests--row-texts (rows)
  "Return the display text of ROWS joined with newlines.
A story that asks \"does this appear on the map\" wants this one
string rather than a walk over the rows."
  (mapconcat #'car rows "\n"))

(provide 'support-tests)

;;; support-tests.el ends here
