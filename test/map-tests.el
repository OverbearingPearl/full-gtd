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

;;;; Counting what is left to do

(ert-gwt-deftest
  (:given ((actions (list (support-tests--action "TODO" nil "A" "i1")
                          (support-tests--action "DONE" t "B" "i2")
                          (support-tests--action "NEXT" nil "C" "i3")))))
  (:when (full-gtd-map--todo-count actions))
  (:then (= 2 ert-gwt--when-value)))

(ert-gwt-deftest
  (:given ((actions nil)))
  (:when (full-gtd-map--todo-count actions))
  (:then (= 0 ert-gwt--when-value)))

;;;; The tree prefixes on their own

(ert-gwt-deftest
  (:given ((none (full-gtd-map--close-tree-lines 0))
           (one (full-gtd-map--close-tree-lines 1))
           (three (full-gtd-map--close-tree-lines 3))))
  (:when (list none one three))
  ;; No rows, no prefixes: a caller that maps over them gets nothing back.
  (:then (null (nth 0 ert-gwt--when-value)))
  (:then (equal '("  └── ") (nth 1 ert-gwt--when-value)))
  (:then (equal '("  ├── " "  ├── " "  └── ") (nth 2 ert-gwt--when-value))))

(ert-gwt-deftest
  (:given ((none (full-gtd-map--open-tree-lines 0))
           (negative (full-gtd-map--open-tree-lines -2))
           (three (full-gtd-map--open-tree-lines 3 0))))
  (:when (list none negative three))
  ;; No rows, no prefixes -- zero and a negative count behave the same.
  (:then (null (nth 0 ert-gwt--when-value)))
  (:then (null (nth 1 ert-gwt--when-value)))
  ;; Indent 0 is honoured rather than treated as the default 2.
  (:then (equal '("┌── " "├── " "├── ") (nth 2 ert-gwt--when-value))))

(ert-gwt-deftest
  (:given ((single (full-gtd-map--open-tree-lines 1 4))))
  (:when single)
  (:then (equal '("    ┌── ") ert-gwt--when-value)))

;;;; Rows on their own

(ert-gwt-deftest
  (:given ((row (full-gtd-map--action-row "    └── "
                                          (support-tests--action
                                           "TODO" nil "买跑鞋" "i1" "@home")))))
  (:when row)
  (:then (string-match-p "@home" (car ert-gwt--when-value)))
  (:then (string-match-p "买跑鞋" (car ert-gwt--when-value)))
  (:then (eq (plist-get (cdr ert-gwt--when-value) :kind) 'action))
  (:then (equal (plist-get (cdr ert-gwt--when-value) :id) "i1")))

(ert-gwt-deftest
  (:given ((row (full-gtd-map--action-row
                 "  " (support-tests--action "TODO" nil "A" "i1")))))
  (:when (car row))
  ;; A blank context leaves no stray space on the row.
  (:then (not (string-match-p "A +$" ert-gwt--when-value))))

(ert-gwt-deftest
  (:given ((row (cons "买跑鞋" nil))))
  (:when (full-gtd-map--frame-row row 4))
  ;; The text is wider than the inner width: pad clamps at zero rather than
  ;; asking for a negative number of spaces.
  (:then (equal "│ 买跑鞋 │" (car ert-gwt--when-value))))

;;;; Folds that meet the empty case

(ert-gwt-deftest
  (:given ((lines (full-gtd-map--action-lines nil 'all))))
  (:when lines)
  (:then (= 1 (length ert-gwt--when-value)))
  (:then (eq (plist-get (cdar ert-gwt--when-value) :kind) 'ellipsis)))

(ert-gwt-deftest
  (:given ((actions (list (support-tests--action "DONE" t "A" "i1")))
           (block (full-gtd-map--render-block
                   "Q" (list 1 0 1 "P" "" "V" "G" "W") actions 'todo))))
  (:when (support-tests--row-texts (car block)))
  ;; Nothing is left to do, so the project shows its actions rather than an
  ;; ellipsis that hides a finished story.
  (:then (string-match-p "A" ert-gwt--when-value))
  (:then (not (string-match-p "…" ert-gwt--when-value))))

(ert-gwt-deftest
  (:given ((stats nil)))
  (:when (full-gtd-map--horizon-lines stats))
  (:then (null ert-gwt--when-value)))

(ert-gwt-deftest
  (:given ((rows (full-gtd-map--horizon-lines
                  (list 1 0 1 "" "" "" "" "A1; A2; A3")))))
  (:when rows)
  (:then (= 3 (length ert-gwt--when-value)))
  (:then (string-match-p "┌──" (caar ert-gwt--when-value)))
  ;; The branch stays open: the rows after the first use ├──, never └──.
  (:then (string-match-p "├──" (car (nth 2 ert-gwt--when-value))))
  (:then (not (string-match-p "└──" (car (nth 2 ert-gwt--when-value))))))

;;;; The point, carried across a redraw

(ert-gwt-deftest
  (:given ((block (full-gtd-map--render-block
                   "Proj" (support-tests--stats)
                   (list (support-tests--action "TODO" nil "Do" "act-1"))
                   'todo))))
  ;; The setup runs inside :when: the temporary buffer has to be alive while
  ;; the anchor is read and put back, so :given binds values only.
  (:when
   (with-temp-buffer
     (let (anchor found lost)
       (full-gtd-map--insert-block block)
       (goto-char (point-min))
       (search-forward "Project: Proj")
       (setq anchor (full-gtd-map--anchor-at-point))
       ;; Somewhere else in the buffer, then ask for the anchor back.
       (goto-char (point-min))
       (setq found (full-gtd-map--goto-anchor anchor))
       (setq lost (full-gtd-map--goto-anchor (list "Nope" 'project)))
       (list anchor found lost))))
  (:then (equal (nth 0 ert-gwt--when-value) '("Proj" project)))
  ;; The anchor lands back on the project line.
  (:then (eq (nth 1 ert-gwt--when-value) t))
  ;; An anchor that is no longer in the buffer moves nowhere and says so.
  (:then (null (nth 2 ert-gwt--when-value))))

(ert-gwt-deftest
  (:given ((block (full-gtd-map--render-block
                   "Proj" (support-tests--stats)
                   (list (support-tests--action "DONE" t "Finished" "act-9"))
                   'all))))
  (:when
   (with-temp-buffer
     (let (done-face frame-face)
       (full-gtd-map--insert-block block)
       (goto-char (point-min))
       (search-forward "Finished")
       (setq done-face (get-text-property (1- (point)) 'face))
       (goto-char (point-min))
       (setq frame-face (get-text-property (point) 'face))
       (list (if (listp done-face) done-face (list done-face))
             (if (listp frame-face) frame-face (list frame-face))))))
  ;; A finished action is struck through; the frame around it is not.
  (:then (memq 'full-gtd-map-done-face (nth 0 ert-gwt--when-value)))
  (:then (not (memq 'full-gtd-map-done-face (nth 1 ert-gwt--when-value)))))

(provide 'map-tests)

;;; map-tests.el ends here
