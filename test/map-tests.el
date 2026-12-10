;;; map-tests.el --- Stories for the star map  -*- lexical-binding: t; -*-

;;; Commentary:

;; The star map is a renderer: a project with its horizon rows above and
;; its actions below.  Each story builds a block, renders it, and then
;; asks the questions a reader would ask -- what rows there are, which

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd-map)
(require 'support-tests)

;;;; What a block contains

(ert-gwt-deftest
  (:given ((actions (list (support-tests--action "TODO" nil "买跑鞋" "i1" "@home")
                          (support-tests--action "DONE" t "查资料" "i2")))
           (block (full-gtd-map--render-block
                   "P" (support-tests--stats) actions 'collapsed))))
  (:when (support-tests--row-texts (car block)))
  (:then (string-match-p "Project: P" ert-gwt--when-value))
  (:then (string-match-p "L6 Purpose" ert-gwt--when-value))
  (:then (string-match-p "…" ert-gwt--when-value)))

(ert-gwt-deftest
  (:given ((stats (list 1 1 0 "Purpose1" "" "Vision1; Vision2" "Goal" "Area"))))
  (:when (full-gtd-map--horizon-lines stats))
  (:then (= 5 (length ert-gwt--when-value)))
  (:then (string-match-p "Purpose1" (car (nth 0 ert-gwt--when-value))))
  (:then (string-match-p "Vision1" (car (nth 1 ert-gwt--when-value))))
  (:then (string-match-p "Vision2" (car (nth 2 ert-gwt--when-value)))))

(ert-gwt-deftest
  (:given ((block (full-gtd-map--render-block
                   "P" (support-tests--stats)
                   (list (support-tests--action "DONE" t "A" "i1"))
                   'todo))))
  (:when (support-tests--row-texts (car block)))
  (:then (string-match-p "A" ert-gwt--when-value))
  (:then (not (string-match-p "…" ert-gwt--when-value))))

;;;; Folds

(ert-gwt-deftest
  (:given ((actions (list (support-tests--action "TODO" nil "A" "i1")))))
  (:when (full-gtd-map--action-lines actions 'collapsed))
  (:then (= 1 (length ert-gwt--when-value)))
  (:then (string-match-p "…" (caar ert-gwt--when-value)))
  (:then (eq (plist-get (cdar ert-gwt--when-value) :kind) 'ellipsis)))

(ert-gwt-deftest
  (:given ((actions (list (support-tests--action "DONE" t "A" "i1")
                          (support-tests--action "TODO" nil "B" "i2")))))
  (:when (full-gtd-map--action-lines actions 'todo))
  (:then (= 1 (length ert-gwt--when-value)))
  (:then (string-match-p "B" (caar ert-gwt--when-value))))

;;;; The tree glyphs

(ert-gwt-deftest
  (:given ((stats (list 1 1 0 "P" "" "V" "G" "A1; A2"))))
  (:when (full-gtd-map--horizon-lines stats))
  (:then (= 5 (length ert-gwt--when-value)))
  (:then (string-match-p "┌──" (car (nth 0 ert-gwt--when-value))))
  (:then (string-match-p "├──" (car (nth 1 ert-gwt--when-value))))
  (:then (string-match-p "├──" (car (nth 4 ert-gwt--when-value))))
  (:then (not (string-match-p "└──"
                              (support-tests--row-texts ert-gwt--when-value)))))

(ert-gwt-deftest
  (:given ((stats (list 1 1 0 "" "" "" "" "Only"))))
  (:when (full-gtd-map--horizon-lines stats))
  (:then (= 1 (length ert-gwt--when-value)))
  (:then (string-match-p "┌──" (caar ert-gwt--when-value))))

(ert-gwt-deftest
  (:given ((actions (list (support-tests--action "TODO" nil "A" "i1")
                          (support-tests--action "TODO" nil "B" "i2")
                          (support-tests--action "TODO" nil "C" "i3")))))
  (:when (full-gtd-map--action-lines actions 'all))
  (:then (= 3 (length ert-gwt--when-value)))
  (:then (string-match-p "├──" (car (nth 0 ert-gwt--when-value))))
  (:then (string-match-p "└──" (car (nth 2 ert-gwt--when-value))))
  (:then (not (string-match-p "┌──"
                              (support-tests--row-texts ert-gwt--when-value)))))

(ert-gwt-deftest
  (:given ((single (list (support-tests--action "TODO" nil "A" "i1")))))
  (:when (full-gtd-map--action-lines single 'all))
  (:then (= 1 (length ert-gwt--when-value)))
  (:then (string-match-p "└──" (caar ert-gwt--when-value))))

(ert-gwt-deftest
  (:given ((horizon-row (car (full-gtd-map--horizon-lines
                              (list 1 1 0 "P" "" "V" "G" "A"))))
           (action-row (car (full-gtd-map--action-lines
                             (list (support-tests--action "TODO" nil "A" "i1"))
                             'all)))))
  (:when (list (string-match-p "[┌├└]" (car horizon-row))
               (string-match-p "[┌├└]" (car action-row))))
  ;; The action glyph sits further right than the horizon glyph.
  (:then (< (nth 0 ert-gwt--when-value) (nth 1 ert-gwt--when-value))))

;;;; The frame around the block

(ert-gwt-deftest
  (:given ((block (full-gtd-map--render-block
                   "P" (support-tests--stats)
                   (list (support-tests--action "TODO" nil "A" "i1"))
                   'todo))))
  (:when (mapcar #'car (car block)))
  (:then (string-prefix-p "╭─" (car ert-gwt--when-value)))
  (:then (string-prefix-p "╰─" (car (last ert-gwt--when-value))))
  (:then (not (string-match-p
               "\n[^│╭╰]"
               (mapconcat #'identity ert-gwt--when-value "\n")))))

(ert-gwt-deftest
  (:given ((stats (list 2 1 1 "长目的 Purpose" "" "Vision" "Goal" "Work"))
           (block (full-gtd-map--render-block
                   "P" stats
                   (list (support-tests--action "TODO" nil "A" "i1"))
                   'todo))))
  (:when (mapcar #'car (car block)))
  (:then (string-suffix-p "╮" (car ert-gwt--when-value)))
  (:then (string-suffix-p "╯" (car (last ert-gwt--when-value))))
  ;; Every content row closes on the right rule, and every row is the same
  ;; display width, so CJK text cannot skew the right edge.
  (:then (cl-every (lambda (line) (string-suffix-p "│" line))
                   (cdr (butlast ert-gwt--when-value))))
  (:then (= 1 (length (delete-dups
                       (mapcar #'string-width ert-gwt--when-value))))))

;;;; What the point lands on

(ert-gwt-deftest
  (:given ((block (full-gtd-map--render-block
                   "Proj" (support-tests--stats)
                   (list (support-tests--action "TODO" nil "Do" "act-1"))
                   'todo))
           (project nil)
           (project-kind nil)
           (action-kind nil)
           (action-id nil))
    (with-temp-buffer
      (full-gtd-map--insert-block block)
      (goto-char (point-min))
      (search-forward "Proj")
      (setq project (full-gtd-table-project-at-point))
      (setq project-kind (full-gtd-map-kind-at-point))
      (goto-char (point-min))
      (let ((case-fold-search nil))
        (search-forward "Do"))
      (setq action-kind (full-gtd-map-kind-at-point))
      (setq action-id (full-gtd-table--prop-at-point full-gtd-table-prop-id))))
  (:when (list project project-kind action-kind action-id))
  (:then (equal (nth 0 ert-gwt--when-value) "Proj"))
  (:then (eq (nth 1 ert-gwt--when-value) 'project))
  (:then (eq (nth 2 ert-gwt--when-value) 'action))
  (:then (equal (nth 3 ert-gwt--when-value) "act-1")))

(ert-gwt-deftest
  (:given ((block (full-gtd-map--render-block
                   "Proj" (support-tests--stats) nil 'collapsed))
           (kind nil)
           (level nil))
    (with-temp-buffer
      (full-gtd-map--insert-block block)
      (goto-char (point-min))
      (search-forward "L6 Purpose")
      (setq kind (full-gtd-map-kind-at-point))
      (setq level (full-gtd-map-level-at-point))))
  (:when (cons kind level))
  (:then (eq (car ert-gwt--when-value) 'horizon))
  (:then (eq (cdr ert-gwt--when-value) 'purpose)))

(provide 'map-tests)

;;; map-tests.el ends here
