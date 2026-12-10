;;; domain-tests.el --- Stories for the domain layer  -*- lexical-binding: t; -*-

;;; Commentary:

;; The domain layer answers questions about values that are already in
;; memory: is this planning input usable, which horizon values do these
;; actions agree on, and how do actions fall into projects.  Most stories

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd-domain)
(require 'support-tests)

;;;; Validating planning input

(ert-gwt-deftest
  (:when (full-gtd-domain--planning-input-valid-p
          "Proj" "Purpose" "Vision" "Goal"))
  (:then (consp ert-gwt--when-value))
  (:then (car ert-gwt--when-value))
  (:then (null (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--planning-input-valid-p
          "" "Purpose" "Vision" "Goal"))
  (:then (not (car ert-gwt--when-value)))
  (:then (string-match-p "Project name" (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--planning-input-valid-p
          nil "Purpose" "Vision" "Goal"))
  (:then (not (car ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--planning-input-valid-p
          "Proj" "" "Vision" "Goal"))
  (:then (not (car ert-gwt--when-value)))
  (:then (string-match-p "Purpose" (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--planning-input-valid-p
          "Proj" "Purpose" "Vision" ""))
  (:then (not (car ert-gwt--when-value)))
  (:then (string-match-p "Goal" (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--planning-input-valid-p
          "Proj" "Purpose" "" "Goal"))
  (:then (not (car ert-gwt--when-value)))
  (:then (string-match-p "Vision" (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--require-next-action-p 0))
  (:then ert-gwt--when-value))

(ert-gwt-deftest
  (:when (list (full-gtd-domain--require-next-action-p 1)
               (full-gtd-domain--require-next-action-p 5)))
  ;; A list of nils is non-nil, so the stories that collect several
  ;; answers ask `cl-every' rather than `null'.
  (:then (cl-every #'null ert-gwt--when-value)))

;;;; The horizon hierarchy

(ert-gwt-deftest
  (:when (full-gtd-domain--check-hierarchy-constraint '() 'area))
  (:then (car ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (full-gtd-domain--check-hierarchy-constraint '() 'goal))
  (:then (car ert-gwt--when-value))
  (:then (null (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--check-hierarchy-constraint
          '((L4_GOAL . "Existing")) 'goal))
  (:then (car ert-gwt--when-value))
  (:then (null (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--check-hierarchy-constraint '((L4_GOAL . "")) 'vision))
  (:then (not (car ert-gwt--when-value)))
  (:then (string-match-p "L4 Goal" (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--check-hierarchy-constraint '((L4_GOAL . "Goal")) 'vision))
  (:then (car ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (full-gtd-domain--check-hierarchy-constraint '((L5_VISION . "")) 'purpose))
  (:then (not (car ert-gwt--when-value)))
  (:then (string-match-p "L5 Vision" (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--check-hierarchy-constraint '((L6_PURPOSE . "")) 'principle))
  (:then (not (car ert-gwt--when-value)))
  (:then (string-match-p "L6 Purpose" (cdr ert-gwt--when-value))))

(ert-gwt-deftest
  (:when (full-gtd-domain--check-hierarchy-constraint
          '((L6_PURPOSE . "Purpose")) 'principle))
  (:then (car ert-gwt--when-value)))

;;;; Intersecting horizons across actions

(ert-gwt-deftest
  (:given ((entries (list (cons '("ProjA") '(("L3_AREA" . "Area1; Area2")
                                             ("L4_GOAL" . "Goal1")))
                         (cons '("ProjA" "ProjB") '(("L3_AREA" . "Area2; Area3")
                                                    ("L4_GOAL" . "Goal1; Goal2")))))))
  (:when (list (full-gtd-domain--compute-project-horizon "ProjA" "L3_AREA" entries)
               (full-gtd-domain--compute-project-horizon "ProjA" "L4_GOAL" entries)
               (full-gtd-domain--compute-project-horizon "ProjB" "L3_AREA" entries)))
  (:then (equal (nth 0 ert-gwt--when-value) '("Area2")))
  (:then (equal (nth 1 ert-gwt--when-value) '("Goal1")))
  (:then (equal (nth 2 ert-gwt--when-value) '("Area2" "Area3"))))

(ert-gwt-deftest
  (:given ((entries (list (cons '("ProjA") '(("L3_AREA" . "Area1; Area2")))
                         (cons '("ProjA") '(("L3_AREA" . "")))
                         (cons '("ProjA") '(("L3_AREA" . nil)))))))
  (:when (full-gtd-domain--compute-project-horizon "ProjA" "L3_AREA" entries))
  (:then (equal ert-gwt--when-value '("Area1" "Area2"))))

(ert-gwt-deftest
  (:given ((entries (list (cons '("ProjA") '(("L3_AREA" . "Area1")))
                         (cons '("ProjA") '(("L3_AREA" . "Area2")))))))
  (:when (full-gtd-domain--compute-project-horizon "ProjA" "L3_AREA" entries))
  (:then (null ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (full-gtd-domain--compute-project-horizon "ProjA" "L3_AREA" '()))
  (:then (null ert-gwt--when-value)))

(ert-gwt-deftest
  (:given ((entries (list (cons '("ProjB") '(("L3_AREA" . "Area1")))))))
  (:when (full-gtd-domain--compute-project-horizon "ProjA" "L3_AREA" entries))
  (:then (null ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (full-gtd-domain--combine-project-horizons
          '(("Area1" "Area2") ("Area2" "Area3"))))
  (:then (equal ert-gwt--when-value '("Area1" "Area2" "Area3"))))

(ert-gwt-deftest
  (:when (full-gtd-domain--combine-project-horizons '(nil ("Area2") ("Area3"))))
  (:then (equal ert-gwt--when-value '("Area2" "Area3"))))

(ert-gwt-deftest
  (:when (list (full-gtd-domain--combine-project-horizons '(nil nil))
               (full-gtd-domain--combine-project-horizons '())))
  (:then (cl-every #'null ert-gwt--when-value)))

;;;; Horizons of a single entry

(ert-gwt-deftest
  (:given ((entries '((("ProjA")
                       ("L3_AREA" . "Area1; Area2")
                       ("L4_GOAL" . "Goal1")
                       ("L5_VISION" . "Vision1")
                       ("L6_PURPOSE" . "Purpose1")
                       ("L6_PRINCIPLE" . "Principle1"))
                      (("ProjA")
                       ("L3_AREA" . "Area2; Area3")
                       ("L4_GOAL" . "Goal1; Goal2")
                       ("L5_VISION" . "Vision1; Vision2")
                       ("L6_PURPOSE" . "Purpose2")
                       ("L6_PRINCIPLE" . "Principle1; Principle2"))))))
  (:when (full-gtd-domain--compute-entry-horizons '("ProjA") entries))
  (:then (equal (cdr (assoc "L3_AREA" ert-gwt--when-value)) "Area2"))
  (:then (equal (cdr (assoc "L4_GOAL" ert-gwt--when-value)) "Goal1"))
  (:then (equal (cdr (assoc "L5_VISION" ert-gwt--when-value)) "Vision1"))
  ;; Purpose is the one level the two actions disagree on, so it drops out.
  (:then (null (assoc "L6_PURPOSE" ert-gwt--when-value)))
  (:then (equal (cdr (assoc "L6_PRINCIPLE" ert-gwt--when-value)) "Principle1")))

(ert-gwt-deftest
  (:given ((entries '((("ProjA") ("L3_AREA" . "Area1; Area2") ("L4_GOAL" . "GoalA"))
                      (("ProjB") ("L3_AREA" . "Area2; Area3") ("L4_GOAL" . "GoalB"))))))
  (:when (full-gtd-domain--compute-entry-horizons '("ProjA" "ProjB") entries))
  (:then (equal (cdr (assoc "L3_AREA" ert-gwt--when-value))
                "Area1; Area2; Area3"))
  (:then (equal (cdr (assoc "L4_GOAL" ert-gwt--when-value)) "GoalA; GoalB")))

(ert-gwt-deftest
  (:given ((entries '((("ProjA") ("L3_AREA" . "Area1"))))))
  (:when (full-gtd-domain--compute-entry-horizons nil entries))
  (:then (null ert-gwt--when-value)))

(ert-gwt-deftest
  (:given ((entries '((("OtherProj") ("L3_AREA" . "AreaX"))))))
  (:when (full-gtd-domain--compute-entry-horizons '("ProjA") entries))
  (:then (null ert-gwt--when-value)))

;;;; Falling into projects

(ert-gwt-deftest
  (:given ((org-done-keywords '("DONE"))
           (entries (list (support-tests--make-entry "A" "TODO" "id-a" "ProjA")
                          (support-tests--make-entry "B" "DONE" "id-b" "ProjA")))))
  (:when (full-gtd-domain--group-actions-by-project entries))
  (:then (= 1 (length ert-gwt--when-value)))
  (:then (string= (caar ert-gwt--when-value) "ProjA"))
  (:then (= 2 (length (cdar ert-gwt--when-value))))
  (:then (string= (cdr (assq 'headline (car (cdar ert-gwt--when-value)))) "A"))
  (:then (string= (cdr (assq 'headline (cadr (cdar ert-gwt--when-value)))) "B"))
  (:then (string= (cdr (assq 'status (car (cdar ert-gwt--when-value)))) "TODO"))
  (:then (cdr (assq 'done-p (cadr (cdar ert-gwt--when-value))))))

(ert-gwt-deftest
  (:given ((org-done-keywords '("DONE"))
           (entries (list (support-tests--make-entry "Shared" "TODO" "id-1" "Alpha; Beta")))))
  (:when (full-gtd-domain--group-actions-by-project entries))
  (:then (= 2 (length ert-gwt--when-value)))
  (:then (string= (caar ert-gwt--when-value) "Alpha"))
  (:then (string= (caadr ert-gwt--when-value) "Beta"))
  ;; The same action appears under each of its projects.
  (:then (cl-every (lambda (pair)
                     (and (= 1 (length (cdr pair)))
                          (string= (cdr (assq 'id (car (cdr pair)))) "id-1")))
                   ert-gwt--when-value)))

(ert-gwt-deftest
  (:given ((entries (list (support-tests--make-entry "NoProj" "TODO" "id-x" nil)
                          (support-tests--make-entry "WithProj" "TODO" "id-y" "ProjA")))))
  (:when (full-gtd-domain--group-actions-by-project entries))
  (:then (= 1 (length ert-gwt--when-value)))
  (:then (string= (caar ert-gwt--when-value) "ProjA"))
  (:then (string= (cdr (assq 'headline (car (cdar ert-gwt--when-value))))
                  "WithProj")))

(ert-gwt-deftest
  (:when (list (full-gtd-domain--group-actions-by-project nil)
               (full-gtd-domain--group-actions-by-project '())))
  (:then (cl-every #'null ert-gwt--when-value)))

;;;; Candidates come from the files on disk

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO A\n:PROPERTIES:\n:ID: cand-a\n:PROJECT: Alpha; Beta\n:END:\n* TODO B\n:PROPERTIES:\n:ID: cand-b\n:PROJECT: Beta\n:END:\n* DONE C\n:PROPERTIES:\n:ID: cand-c\n:PROJECT: Gamma\n:END:\n"))))
  (:when (full-gtd-domain--collect-project-candidates))
  (:then (equal ert-gwt--when-value '("Alpha" "Beta" "Gamma")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:given ((dir (support-tests--temp-dir))
           (full-gtd-init-base-directory dir))
    (support-tests--write-files
     dir '(("action.org" .
            "* TODO A\n:PROPERTIES:\n:ID: cand-d\n:DELEGATED: Bob\n:END:\n* TODO B\n:PROPERTIES:\n:ID: cand-e\n:DELEGATED: Alice\n:END:\n"))))
  (:when (full-gtd-domain--collect-delegate-candidates))
  (:then (equal ert-gwt--when-value '("Alice" "Bob")))
  (:cleanup (support-tests--remove-dir dir)))

(ert-gwt-deftest
  (:when (condition-case nil
             (full-gtd-domain--collect-horizon-candidates "L2_AREA")
           (error 'rejected)))
  (:then (eq ert-gwt--when-value 'rejected)))

;;;; More than one value

(ert-gwt-deftest
  (:when (list (full-gtd-domain--multi-valued-p "A; B")
               (full-gtd-domain--multi-valued-p "A；B")
               (full-gtd-domain--multi-valued-p "A; B; C")
               (full-gtd-domain--multi-valued-p "Work; Personal; Health")))
  (:then (cl-every #'identity ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (list (full-gtd-domain--multi-valued-p "A")
               (full-gtd-domain--multi-valued-p "A;")
               (full-gtd-domain--multi-valued-p "A; ;\t")
               (full-gtd-domain--multi-valued-p ";")
               (full-gtd-domain--multi-valued-p "")
               (full-gtd-domain--multi-valued-p "   ")
               (full-gtd-domain--multi-valued-p nil)))
  (:then (cl-every #'null ert-gwt--when-value)))

(ert-gwt-deftest
  (:when (full-gtd-domain--multi-valued-p "A; B"))
  ;; A predicate, not a value list: the answer is t itself.
  (:then (eq ert-gwt--when-value t)))

(provide 'domain-tests)

;;; domain-tests.el ends here
