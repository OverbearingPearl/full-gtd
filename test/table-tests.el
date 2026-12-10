;;; table-tests.el --- Stories for the Org tables Full-GTD draws  -*- lexical-binding: t; -*-

;;; Commentary:

;; A long column value must stay in the buffer and only be narrowed on
;; screen.  Every story here draws a table with one cell deliberately
;; longer than its column and then asks what the person can still see

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'ert-gwt)
(require 'org)
(require 'full-gtd)
(require 'support-tests)

(defconst table-tests--long-cell
  "This horizon value is substantially longer than twenty characters"
  "A cell longer than the twenty characters its column is given.")

(defun table-tests--display-state (start end)
  "Return the display properties between START and END, one entry each.
An entry is (DISPLAY INVISIBLE), so a story can ask whether anything
at all is being hidden and whether it changed after a toggle."
  (let ((position start)
        (state '()))
    (while (< position end)
      (push (list (get-char-property position 'display)
                  (get-char-property position 'invisible))
            state)
      (setq position (1+ position)))
    (nreverse state)))

(defun table-tests--anything-hidden-p (state)
  "Return non-nil when any entry of STATE carries a display property."
  (cl-some (lambda (properties) (cl-some #'identity properties)) state))

(full-gtd-table-define-navigators "table-tests")

;;;; Narrowing a column without losing the cell

(ert-gwt-deftest
  (:given ((buffer (generate-new-buffer " *full-gtd-table*")))
    (with-current-buffer buffer
      (org-mode)
      (full-gtd-table-insert-header
       '("Headline" ("L3 Area" . 20) "Unconstrained"))
      (full-gtd-table-insert-row
       "Task"
       "task-id"
       "action.org"
       (list table-tests--long-cell
             "This unconstrained value must remain fully visible"))))
  (:when (with-current-buffer buffer (full-gtd-table-finalize)))
  (:then (with-current-buffer buffer
           (string-match-p "|[ \t]*<[ \t]*20[ \t]*>[ \t]*|"
                           (buffer-substring-no-properties (point-min) (point-max)))))
  (:then (with-current-buffer buffer
           (goto-char (point-min))
           (get-char-property (point) 'invisible)))
  ;; The narrowing is a display matter only: both cells are still there
  ;; to be found, saved, searched and exported.
  (:then (with-current-buffer buffer
           (string-match-p (regexp-quote table-tests--long-cell)
                           (buffer-substring-no-properties (point-min) (point-max)))))
  (:then (with-current-buffer buffer
           (string-match-p (regexp-quote
                            "This unconstrained value must remain fully visible")
                           (buffer-substring-no-properties (point-min) (point-max))))))

(ert-gwt-deftest
  ;; The field boundaries are captured in a setup form, not in a `:given'
  ;; binding: `ert-gwt' evaluates every binding of every `:given' before it
  ;; runs any setup form, so a binding that searched for the surrounding `|'
  ;; saw an empty buffer and signalled `search-failed'.  The boundaries come
  ;; from the field itself rather than from wherever point happens to be.
  (:given ((buffer (generate-new-buffer " *full-gtd-table*"))
           (text-before nil)
           (field-start nil)
           (field-end nil)
           (display-before nil))
    (with-current-buffer buffer
      (org-mode)
      (full-gtd-table-insert-header '("Headline" ("L3 Area" . 20)))
      (full-gtd-table-insert-row
       "Task" "task-id" "action.org" (list table-tests--long-cell))
      (full-gtd-table-finalize)
      (goto-char (point-min))
      (re-search-forward (regexp-quote table-tests--long-cell))
      ;; `org-table-goto-column' leaves point at the start of field 2, and
      ;; `org-table-beginning-of-field' moves *back* one field when point is
      ;; already at a field start, so the start is point itself.
      (org-table-goto-column 2)
      (setq field-start (point))
      (setq field-end
            (save-excursion (org-table-end-of-field 1) (point)))
      (setq text-before
            (buffer-substring-no-properties (point-min) (point-max)))
      (setq display-before
            (table-tests--display-state field-start field-end))))
  (:when (with-current-buffer buffer (org-table-toggle-column-width)))
  (:then (table-tests--anything-hidden-p display-before))
  ;; Showing the whole column again must not have rewritten the buffer.
  (:then (equal text-before
                (with-current-buffer buffer
                  (buffer-substring-no-properties (point-min) (point-max)))))
  (:then (not (equal display-before
                     (with-current-buffer buffer
                       (table-tests--display-state field-start field-end)))))
  (:then (with-current-buffer buffer
           (org-table-toggle-column-width)
           (equal text-before
                  (buffer-substring-no-properties (point-min) (point-max))))))

(ert-gwt-deftest
  ;; Finalising is Full-GTD's own step; it must not quietly widen the
  ;; columns the person asked to keep narrow.
  (:given ((buffer (generate-new-buffer " *full-gtd-table*"))
           (toggle-count 0)
           ((symbol-function 'org-table-toggle-column-width)
            (lambda () (setq toggle-count (1+ toggle-count)))))
    (with-current-buffer buffer
      (org-mode)
      (full-gtd-table-insert-header '("Headline" ("L3 Area" . 20)))
      (full-gtd-table-insert-row
       "Task" "task-id" "action.org" (list table-tests--long-cell))))
  (:when (with-current-buffer buffer (full-gtd-table-finalize)))
  (:then (= toggle-count 0)))

(ert-gwt-deftest
  ;; The Weekly Review and the Horizon View put many tables in one
  ;; buffer at the same column positions; each must start narrowed.
  (:given ((buffer (generate-new-buffer " *full-gtd-table*")))
    (with-current-buffer buffer
      (org-mode)
      (dotimes (_ 2)
        (full-gtd-table-insert-header '("Headline" ("L3 Area" . 20)))
        (full-gtd-table-insert-row
         "Task" "task-id" "action.org" (list table-tests--long-cell))
        (full-gtd-table-finalize)
        (goto-char (point-max))
        (insert "\n"))))
  (:when (with-current-buffer buffer (goto-char (point-min))))
  (:then (with-current-buffer buffer
           (goto-char (point-min))
           (let ((all-hidden t))
             (dotimes (_ 2)
               (re-search-forward (regexp-quote table-tests--long-cell))
               (let ((field-end (save-excursion (search-forward "|") (1- (point)))))
                 (unless (table-tests--anything-hidden-p
                          (table-tests--display-state (point) field-end))
                   (setq all-hidden nil))))
             all-hidden))))

(ert-gwt-deftest
  (:given ((buffer (generate-new-buffer " *full-gtd-table*")))
    (with-current-buffer buffer
      (org-mode)
      (full-gtd-table-insert-header '("Headline" ("L3 Area" . 20)))
      (full-gtd-table-insert-row
       "Task" "task-id" "action.org" (list table-tests--long-cell))
      (full-gtd-table-finalize)
      (remove-list-of-text-properties
       (point-min) (point-max) '(display invisible))))
  (:when (with-current-buffer buffer (full-gtd-table-shrink-buffer)))
  (:then (with-current-buffer buffer
           (re-search-backward (regexp-quote table-tests--long-cell))
           (let ((field-end (save-excursion (search-forward "|") (1- (point)))))
             (table-tests--anything-hidden-p
              (table-tests--display-state (point) field-end))))))

;;;; Moving around a table

(ert-gwt-deftest
  (:given ((buffer (generate-new-buffer " *full-gtd-table*")))
    (with-current-buffer buffer
      (org-mode)
      (full-gtd-table-insert-header '("First" "Second" "Third"))
      (full-gtd-table-insert-row
       "Task" "task-id" "action.org" '("Value 2" "Value 3"))
      (full-gtd-table-finalize)
      (goto-char (point-min))
      (while (not (eq (full-gtd-table-line-type) 'data))
        (forward-line 1))
      (org-table-goto-column 1)
      (setq row (line-number-at-pos))))
  (:given ((row nil)))
  (:when (with-current-buffer buffer (table-tests--next-column)))
  (:then (= (with-current-buffer buffer (org-table-current-column)) 2))
  (:then (with-current-buffer buffer
           (table-tests--next-column)
           (= (org-table-current-column) 3)))
  ;; Stepping past the last column stays in it rather than wrapping.
  (:then (with-current-buffer buffer
           (table-tests--next-column)
           (and (= (org-table-current-column) 3)
                (= (line-number-at-pos) row))))
  (:then (with-current-buffer buffer
           (table-tests--previous-column)
           (= (org-table-current-column) 2)))
  (:then (with-current-buffer buffer
           (table-tests--previous-column)
           (= (org-table-current-column) 1)))
  (:then (with-current-buffer buffer
           (table-tests--previous-column)
           (and (= (org-table-current-column) 1)
                (= (line-number-at-pos) row)))))

(ert-gwt-deftest
  (:given ((buffer (generate-new-buffer " *full-gtd-table*")))
    (with-current-buffer buffer
      (org-mode)
      (full-gtd-table-insert-header '("Headline" ("L3 Area" . 20)))
      (goto-char (point-min))))
  (:when (with-current-buffer buffer (full-gtd-table-line-type)))
  (:then (eq ert-gwt--when-value 'cookie))
  (:then (with-current-buffer buffer
           (forward-line 1)
           (eq (full-gtd-table-line-type) 'header)))
  (:then (with-current-buffer buffer
           (forward-line 1)
           (eq (full-gtd-table-line-type) 'separator))))

(ert-gwt-deftest
  (:given ((buffer (generate-new-buffer " *full-gtd-table*")))
    (with-current-buffer buffer
      (insert "Header\n")
      (let ((start (point)))
        (insert "Project A\n")
        (put-text-property start (1- (point))
                           full-gtd-table-prop-project "Project A"))
      (insert "Separator\n")
      (let ((start (point)))
        (insert "Project B\n")
        (put-text-property start (1- (point))
                           full-gtd-table-prop-project "Project B"))
      (goto-char (point-min))
      (search-forward "Project A")
      (beginning-of-line)))
  (:when (with-current-buffer buffer (table-tests--next-row)))
  (:then (string=
          (with-current-buffer buffer
            (buffer-substring-no-properties
             (line-beginning-position) (line-end-position)))
          "Project B"))
  (:then (with-current-buffer buffer
           (table-tests--previous-row)
           (string=
            (buffer-substring-no-properties
             (line-beginning-position) (line-end-position))
            "Project A"))))

(ert-gwt-deftest
  (:given ((buffer (generate-new-buffer " *full-gtd-table*")))
    (with-current-buffer buffer
      (org-mode)
      (full-gtd-table-insert-header '("Headline" "Status"))
      (full-gtd-table-insert-row "Task A" "id-a" "action.org" '("TODO"))
      (full-gtd-table-insert-row "Task B" "id-b" "someday.org" '("TODO"))
      (full-gtd-table-insert-row "ProjX" nil "action.org" '("3") t)
      (goto-char (point-min))))
  (:when (with-current-buffer buffer (full-gtd-table--goto-entry "id-b" "someday.org")))
  (:then ert-gwt--when-value)
  (:then (with-current-buffer buffer
           (string-match-p
            "Task B"
            (buffer-substring (line-beginning-position) (line-end-position)))))
  (:then (with-current-buffer buffer
           (goto-char (point-min))
           (and (full-gtd-table--goto-project "ProjX")
                (string-match-p
                 "ProjX"
                 (buffer-substring (line-beginning-position)
                                   (line-end-position))))))
  ;; An entry that is no longer in the buffer is reported, not signalled.
  (:then (with-current-buffer buffer
           (goto-char (point-min))
           (null (full-gtd-table--goto-entry "missing" "action.org")))))

(ert-gwt-deftest
  ;; ANCHOR must be captured in a setup form, not in a `:given' binding:
  ;; `ert-gwt' puts every binding of every `:given' into one `cl-letf*' and
  ;; runs the setup forms afterwards, so a later binding sees the buffer
  ;; before its rows are inserted and the anchor comes back nil.
  (:given ((buffer (generate-new-buffer " *full-gtd-table*"))
           (anchor nil))
    (with-current-buffer buffer
      (org-mode)
      (full-gtd-table-insert-header '("Project" "Total"))
      (full-gtd-table-insert-row "ProjA" nil "action.org" '("1") t)
      (full-gtd-table-insert-row "ProjB" nil "action.org" '("2") t)
      (goto-char (point-min))
      (search-forward "ProjA"))
    (setq anchor (with-current-buffer buffer (full-gtd-table-anchor-at-point))))
  (:then (string-match-p "ProjA" (nth 1 anchor)))
  (:when (with-current-buffer buffer
           (goto-char (point-max))
           (full-gtd-table-restore-point-anchor anchor)))
  (:then (with-current-buffer buffer (null (nth 0 anchor))))
  (:then (with-current-buffer buffer
           (string-match-p
            "ProjA"
            (buffer-substring-no-properties
             (line-beginning-position) (line-end-position))))))

(provide 'table-tests)

;;; table-tests.el ends here
