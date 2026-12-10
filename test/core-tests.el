;;; core-tests.el --- Stories for the core layering  -*- lexical-binding: t; -*-

;;; Commentary:

;; The core layer splits and joins multi-value properties, filters the
;; entries of an org file, reads a date out of a single keystroke, and
;; edits the body under a heading.  The date stories stub `read-key' in

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'support-tests)

;;;; Splitting and joining values

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "Project A; Project B; Project C"))
  (:then (equal ert-gwt--when-value '("Project A" "Project B" "Project C"))))

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "Project A；Project B；Project C"))
  (:then (equal ert-gwt--when-value '("Project A" "Project B" "Project C"))))

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "Project A; Project B；Project C; Project D"))
  (:then (equal ert-gwt--when-value
                '("Project A" "Project B" "Project C" "Project D"))))

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "Website Redesign; Marketing Campaign"))
  (:then (equal ert-gwt--when-value '("Website Redesign" "Marketing Campaign"))))

(ert-gwt-deftest
  (:when (list (full-gtd-core--split-values nil)
               (full-gtd-core--split-values "")
               (full-gtd-core--split-values "   ")))
  (:then (cl-every #'null ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "  Project A  ;  Project B  ;  "))
  (:then (equal ert-gwt--when-value '("Project A" "Project B"))))

(ert-gwt-deftest
  ;; A comma is part of the name, not a separator.
  (:when (full-gtd-core--split-values "Company, Inc.; Project B"))
  (:then (equal ert-gwt--when-value '("Company, Inc." "Project B"))))

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "Project A\t;\tProject B  ;\t\tProject C"))
  (:then (equal ert-gwt--when-value '("Project A" "Project B" "Project C"))))

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "Project A;; Project B；;Project C"))
  (:then (equal ert-gwt--when-value '("Project A" "Project B" "Project C"))))

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "  Single Project  "))
  (:then (equal ert-gwt--when-value '("Single Project"))))

(ert-gwt-deftest
  (:when (full-gtd-core--split-values "  Project A ; Project B ； Project C ;Project D  "))
  (:then (equal ert-gwt--when-value
                '("Project A" "Project B" "Project C" "Project D"))))

(ert-gwt-deftest
  (:when (full-gtd-core--join-values '("Project A" "Project B")))
  (:then (string= ert-gwt--when-value "Project A; Project B")))

(ert-gwt-deftest
  (:when (full-gtd-core--join-values '("Project A")))
  (:then (string= ert-gwt--when-value "Project A")))

(ert-gwt-deftest
  (:when (full-gtd-core--join-values '()))
  (:then (string= ert-gwt--when-value "")))

(ert-gwt-deftest
  (:when (full-gtd-core--join-values '("Project A" "B" "C")))
  (:then (string= ert-gwt--when-value "Project A; B; C")))

;;;; Normalizing what the user typed

(ert-gwt-deftest
  (:when (full-gtd-core--normalize-project-input "Project A；Project B；Project C"))
  (:then (string= ert-gwt--when-value "Project A; Project B; Project C")))

(ert-gwt-deftest
  (:when (full-gtd-core--normalize-project-input nil))
  (:then (null ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (full-gtd-core--normalize-project-input ""))
  (:then (null ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (list (full-gtd-core--normalize-project-input "   ")
               (full-gtd-core--normalize-project-input "\t\n  ")
               (full-gtd-core--normalize-project-input "   \t  \n  ")))
  (:then (cl-every #'null ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (full-gtd-core--normalize-project-input "  Project A; Project B  "))
  (:then (string= ert-gwt--when-value "Project A; Project B")))

(ert-gwt-deftest
  (:when (full-gtd-core--normalize-project-input "Project A；Project B;Project C"))
  (:then (string= ert-gwt--when-value "Project A; Project B; Project C")))

(ert-gwt-deftest
  (:when (full-gtd-core--normalize-project-input "P1 \t ; \t P2 ；  P3"))
  (:then (string= ert-gwt--when-value "P1; P2; P3")))

;;;; Completing a property value

(ert-gwt-deftest
  (:given (((symbol-function 'completing-read-multiple)
            (lambda (_prompt _collection &rest _) '("ProjA" "ProjB" "ProjC")))
           ((symbol-function 'full-gtd-domain--collect-project-candidates)
            (lambda () '("ProjA" "ProjB" "ProjC")))))
  (:when (full-gtd-core-read-property-with-completion "Project: " 'project))
  (:then (string= ert-gwt--when-value "ProjA; ProjB; ProjC")))

(ert-gwt-deftest
  (:given (((symbol-function 'completing-read)
            (lambda (_prompt _collection &rest _) "@office"))
           ((symbol-function 'completing-read-multiple)
            (lambda (&rest _) (error "Context must not use crm")))
           ((symbol-function 'full-gtd-domain--collect-context-candidates)
            (lambda () '("@office" "@home")))))
  (:when (full-gtd-core-read-property-with-completion "Context: " 'context))
  (:then (string= ert-gwt--when-value "@office")))

(ert-gwt-deftest
  (:given (((symbol-function 'completing-read-multiple)
            (lambda (_prompt _collection &rest _) '("Area1" "Area2")))
           ((symbol-function 'full-gtd-domain--collect-horizon-candidates)
            (lambda (_) '("Area1" "Area2" "Area3")))))
  (:when (full-gtd-core-read-property-with-completion "Area: " 'l3))
  (:then (string= ert-gwt--when-value "Area1; Area2")))

(ert-gwt-deftest
  (:given ((seen-initial nil)
           ((symbol-function 'completing-read-multiple)
            (lambda (_prompt _collection &optional _predicate _require-match
              initial-input &rest _)
              (setq seen-initial initial-input)
              '("Old1" "Old2" "New3")))
           ((symbol-function 'full-gtd-domain--collect-project-candidates)
            (lambda () '("Old1" "Old2" "New3")))))
  (:when (full-gtd-core-read-property-with-completion
          "Project: " 'project " Old1；Old2 "))
  ;; The initial input reaches `completing-read-multiple' normalized.
  (:then (equal seen-initial "Old1; Old2"))
  (:then (string= ert-gwt--when-value "Old1; Old2; New3")))

(ert-gwt-deftest
  (:given (((symbol-function 'completing-read-multiple)
            (lambda (&rest _) nil))
           ((symbol-function 'full-gtd-domain--collect-project-candidates)
            (lambda () '("ProjA")))))
  (:when (full-gtd-core-read-property-with-completion "Project: " 'project))
  (:then (string= ert-gwt--when-value "")))

(ert-gwt-deftest
  (:when (condition-case nil
             (full-gtd-core-read-property-with-completion "X: " 'bogus)
           (error 'rejected)))
  (:then (eq ert-gwt--when-value 'rejected)))

;;;; Reading a date from one keystroke

(ert-gwt-deftest
  (:given (((symbol-function 'read-key) (lambda () ?t))))
  (:when (full-gtd-core-read-date 'schedule))
  (:then (string= ert-gwt--when-value (format-time-string "%F"))))

(ert-gwt-deftest
  (:given (((symbol-function 'read-key) (lambda () ?T))))
  (:when (full-gtd-core-read-date 'schedule))
  (:then (string= ert-gwt--when-value
                  (format-time-string "%F"
                                      (time-add (current-time) (* 24 3600))))))

(ert-gwt-deftest
  (:given (((symbol-function 'read-key) (lambda () ?w))))
  (:when (full-gtd-core-read-date 'schedule))
  (:then (string= ert-gwt--when-value
                  (format-time-string "%F"
                                      (time-add (current-time) (* 7 24 3600))))))

(ert-gwt-deftest
  (:given (((symbol-function 'read-key) (lambda () ?h))))
  (:when (full-gtd-core-read-date 'schedule))
  (:then (string-match-p
          "^[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\} [0-2][0-9]:[0-5][0-9]$"
          ert-gwt--when-value)))

(ert-gwt-deftest
  (:given ((keys (list ?h ?t))
           ((symbol-function 'read-key) (lambda () (pop keys)))))
  (:when (full-gtd-core-read-date 'deadline))
  ;; "h" is not offered for a deadline, so the second key wins.
  (:then (string= ert-gwt--when-value (format-time-string "%F")))
  (:then (null keys)))

(ert-gwt-deftest
  (:given (((symbol-function 'read-key) (lambda () ?2))
           ((symbol-function 'read-string) (lambda (&rest _) "2026-08-15"))))
  (:when (full-gtd-core-read-date 'deadline))
  (:then (string= ert-gwt--when-value "2026-08-15")))

(ert-gwt-deftest
  (:given ((keys (list ?1 ?t))
           (reads 0)
           ((symbol-function 'read-key) (lambda () (pop keys)))
           ((symbol-function 'read-string)
            (lambda (&rest _) (setq reads (1+ reads)) "garbage"))))
  (:when (full-gtd-core-read-date 'deadline))
  ;; "garbage" is refused once, then "t" answers.
  (:then (string= ert-gwt--when-value (format-time-string "%F")))
  (:then (= reads 1)))

(ert-gwt-deftest
  (:given (((symbol-function 'read-key) (lambda () ?5))
           ((symbol-function 'read-string) (lambda (&rest _) (signal 'quit nil)))))
  (:when (condition-case nil
             (progn (full-gtd-core-read-date 'schedule) 'answered)
           (quit 'quit)))
  (:then (eq ert-gwt--when-value 'quit)))

;;;; Relative offsets

(ert-gwt-deftest
  (:when (list (full-gtd-core--parse-relative-offset "+1h")
               (full-gtd-core--parse-relative-offset "4d")
               (full-gtd-core--parse-relative-offset "+5w")
               (full-gtd-core--parse-relative-offset "0h")))
  (:then (equal (nth 0 ert-gwt--when-value) (cons 3600 "h")))
  (:then (equal (nth 1 ert-gwt--when-value) (cons (* 4 86400) "d")))
  (:then (equal (nth 2 ert-gwt--when-value) (cons (* 5 604800) "w")))
  (:then (equal (nth 3 ert-gwt--when-value) (cons 0 "h"))))

(ert-gwt-deftest
  (:when (list (full-gtd-core--parse-relative-offset "h")
               (full-gtd-core--parse-relative-offset "+1x")
               (full-gtd-core--parse-relative-offset "1.5h")
               (full-gtd-core--parse-relative-offset "")
               (full-gtd-core--parse-relative-offset nil)))
  (:then (cl-every #'null ert-gwt--when-value)))

(ert-gwt-deftest
  (:given (((symbol-function 'read-key) (lambda () ?+))
           ((symbol-function 'read-string) (lambda (&rest _) "+1h"))
           ((symbol-function 'current-time)
            (lambda () (encode-time 0 0 12 1 1 2026)))))
  (:when (full-gtd-core-read-date 'schedule))
  (:then (string= ert-gwt--when-value "2026-01-01 13:00")))

(ert-gwt-deftest
  (:given (((symbol-function 'read-key) (lambda () ?+))
           ((symbol-function 'read-string) (lambda (&rest _) "+4d"))
           ((symbol-function 'current-time)
            (lambda () (encode-time 0 0 12 1 1 2026)))))
  (:when (full-gtd-core-read-date 'deadline))
  (:then (string= ert-gwt--when-value "2026-01-05")))

(ert-gwt-deftest
  (:given ((keys (list ?+ ?t))
           ((symbol-function 'read-key) (lambda () (pop keys)))
           ((symbol-function 'read-string) (lambda (&rest _) "bad"))
           ((symbol-function 'current-time)
            (lambda () (encode-time 0 0 12 1 1 2026)))))
  (:when (full-gtd-core-read-date 'deadline))
  ;; "bad" is refused, and the loop takes the next key.
  (:then (string= ert-gwt--when-value "2026-01-01"))
  (:then (null keys)))

;;;; The body under a heading

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Test\n:PROPERTIES:\n:ID: notes-1\n:END:\nInitial body\n"))))
  (:when (full-gtd-core-with-entry-at-id "notes-1" "action.org"
           (full-gtd-core--get-entry-notes)))
  (:then (string= ert-gwt--when-value "Initial body"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Test\n:PROPERTIES:\n:ID: notes-1\n:END:\nInitial body\n"))))
  (:when (full-gtd-core-with-entry-at-id "notes-1" "action.org"
           (full-gtd-core--set-entry-notes "Changed")
           (full-gtd-core--get-entry-notes)))
  (:then (string= ert-gwt--when-value "Changed"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Test\n:PROPERTIES:\n:ID: notes-1\n:END:\nInitial body\n"))))
  (:when (full-gtd-core-with-entry-at-id "notes-1" "action.org"
           (full-gtd-core--set-entry-notes "")
           (full-gtd-core--get-entry-notes)))
  (:then (null ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Test entry with subheadings\n:PROPERTIES:\n:ID: notes-sub-1\n:END:\nThis is the main body text.\n\n** Subheading 1\nContent under subheading 1.\n\n** Subheading 2\nContent under subheading 2.\n"))))
  (:when (full-gtd-core-with-entry-at-id "notes-sub-1" "action.org"
           (full-gtd-core--get-entry-notes)))
  ;; The body stops at the first subheading.
  (:then (string= (string-trim ert-gwt--when-value) "This is the main body text."))
  (:then (not (string-match-p "Subheading 1" ert-gwt--when-value)))
  (:then (not (string-match-p "Subheading 2" ert-gwt--when-value)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Simple entry\n:PROPERTIES:\n:ID: notes-simple-1\n:END:\nThis is the main body text.\n\nSome more notes here.\n"))))
  (:when (full-gtd-core-with-entry-at-id "notes-simple-1" "action.org"
           (full-gtd-core--get-entry-notes)))
  (:then (string= (string-trim ert-gwt--when-value)
                  "This is the main body text.\n\nSome more notes here."))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO First entry\n:PROPERTIES:\n:ID: notes-sibling-1\n:END:\nThis is the body of first entry.\n\n* TODO Second entry\n:PROPERTIES:\n:ID: notes-sibling-2\n:END:\nThis is second entry.\n"))))
  (:when (full-gtd-core-with-entry-at-id "notes-sibling-1" "action.org"
           (full-gtd-core--get-entry-notes)))
  ;; The body stops before the next heading at the same level.
  (:then (string= (string-trim ert-gwt--when-value) "This is the body of first entry."))
  (:then (not (string-match-p "Second entry" ert-gwt--when-value)))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Empty notes entry\n:PROPERTIES:\n:ID: notes-empty-1\n:END:\n"))))
  (:when (full-gtd-core-with-entry-at-id "notes-empty-1" "action.org"
           (full-gtd-core--get-entry-notes)))
  (:then (null ert-gwt--when-value))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Empty entry\n:PROPERTIES:\n:ID: empty-sib-1\n:END:\n* TODO Next sibling\n:PROPERTIES:\n:ID: empty-sib-2\n:END:\nBody of sibling\n"))))
  (:when (full-gtd-core-with-entry-at-id "empty-sib-1" "action.org"
           (let ((bounds (full-gtd-core--entry-notes-bounds)))
             (list (full-gtd-core--get-entry-notes)
                   (< (car bounds) (cdr bounds))
                   (buffer-substring (car bounds) (cdr bounds))))))
  (:then (null (nth 0 ert-gwt--when-value)))
  (:then (nth 1 ert-gwt--when-value))
  (:then (string= (string-trim (nth 2 ert-gwt--when-value)) ""))
  (:then (not (string-match-p "Next sibling" (nth 2 ert-gwt--when-value))))
  (:then (not (string-match-p "Body of sibling" (nth 2 ert-gwt--when-value))))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Task\n:PROPERTIES:\n:ID: residual-1\n:END:Residual text\n"))))
  (:when (full-gtd-core-with-entry-at-id "residual-1" "action.org"
           (full-gtd-core--get-entry-notes)))
  ;; Text left on the :END: line still belongs to the entry.
  (:then (string= ert-gwt--when-value "Residual text"))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir)
           (action (expand-file-name "action.org" dir)))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO Task\n:PROPERTIES:\n:ID: same-line-1\n:END:Existing text\n"))))
  (:when (full-gtd-core-with-entry-at-id "same-line-1" "action.org"
           (full-gtd-core--set-entry-notes "New body")))
  (:then (support-tests--contains-p action ":END:\nNew body\n"))
  (:then (not (support-tests--contains-p action "Existing text")))
  (:cleanup (support-tests--remove-dir dir)))

;;;; Filtering the entries of a file

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (action (expand-file-name "action.org" dir))
           (entries nil))
    (support-tests--write-files
     dir '(("action.org" .
            "* Heading One\n:PROPERTIES:\n:ID: id-level-one\n:END:\n\
** Sub Heading\n:PROPERTIES:\n:ID: id-level-two\n:END:\n\
* Heading Two\n:PROPERTIES:\n:ID: id-level-three\n:END:\n")))
    (setq entries (full-gtd-core-filter-entries action nil)))
  (:when (list (length entries)
               (mapcar #'car entries)
               (mapcar (lambda (entry) (nth 7 entry)) entries)))
  ;; Only the level-1 headings are entries; the subheading is not.
  (:then (= 2 (nth 0 ert-gwt--when-value)))
  (:then (equal (sort (copy-sequence (nth 1 ert-gwt--when-value)) #'string<)
                '("Heading One" "Heading Two")))
  (:then (equal (sort (copy-sequence (nth 2 ert-gwt--when-value)) #'string<)
                '("id-level-one" "id-level-three")))
  (:cleanup (support-tests--remove-dir dir)))

(provide 'core-tests)

;;; core-tests.el ends here
