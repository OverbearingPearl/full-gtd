;;; entry-tests.el --- Stories for the entry commands  -*- lexical-binding: t; -*-

;;; Commentary:

;; Every `full-gtd-...' command in full-gtd.el is a thin delegate onto a
;; worker in another file.  These stories stand in for the workers and check
;; which function was asked for, with which arguments.

;;; Code:

(require 'ert)
(require 'ert-gwt)
(require 'full-gtd)
(require 'support-tests)

;; The one-line delegates each call their worker once.

(ert-gwt-deftest
  (:given ((calls nil)
           (record (lambda (name)
                     (lambda (&rest _) (push name calls) (list name))))))
  (:when (let ((result nil))
           (cl-letf (((symbol-function 'full-gtd-inbox--capture)
                      (funcall record 'capture))
                     ((symbol-function 'full-gtd-inbox--process)
                      (funcall record 'process))
                     ((symbol-function 'full-gtd-init--initialize)
                      (funcall record 'initialize))
                     ((symbol-function 'full-gtd-review--daily)
                      (funcall record 'daily))
                     ((symbol-function 'full-gtd-review--weekly)
                      (funcall record 'weekly))
                     ((symbol-function 'full-gtd-horizons--view)
                      (funcall record 'view))
                     ((symbol-function 'full-gtd-planning--start)
                      (funcall record 'start)))
             (setq result (list (full-gtd-capture)
                                (full-gtd-process-inbox)
                                (full-gtd-init-initialize)
                                (full-gtd-review-daily)
                                (full-gtd-review-weekly)
                                (full-gtd-horizons-view)
                                (full-gtd-planning-start))))
           (cons (nreverse calls) result)))
  (:then (equal (car ert-gwt--when-value)
                '(capture process initialize daily weekly view start)))
  (:then (equal (cdr ert-gwt--when-value)
                '((capture) (process) (initialize)
                  (daily) (weekly) (view) (start))))
  (:then (equal (mapcar #'commandp '(full-gtd-capture
                                     full-gtd-process-inbox
                                     full-gtd-init-initialize
                                     full-gtd-review-daily
                                     full-gtd-review-weekly
                                     full-gtd-horizons-view
                                     full-gtd-planning-start))
                (make-list 7 t))))

;; Do is the one delegate that shapes its arguments.

(ert-gwt-deftest
  (:given ((seen nil)))
  (:when (cl-letf (((symbol-function 'full-gtd-do--prompt-conditions)
                    (lambda () (list "office" 30 "high")))
                   ((symbol-function 'full-gtd-do--start-session)
                    (lambda (&rest args) (setq seen args) 'session)))
          (list (full-gtd-do) seen)))
  (:then (equal (car ert-gwt--when-value) 'session))
  (:then (equal (cadr ert-gwt--when-value) '(next "office" 30 "high"))))

(ert-gwt-deftest
  (:given ((asked nil)
           (seen nil)))
  (:when (cl-letf (((symbol-function 'completing-read)
                    (lambda (prompt &rest _) (push prompt asked) "delegated"))
                   ((symbol-function 'full-gtd-do--prompt-conditions)
                    (lambda () (list "calls" 15 "low")))
                   ((symbol-function 'full-gtd-do--start-session)
                    (lambda (&rest args) (setq seen args) 'session)))
          (list (let ((current-prefix-arg '(4))) (full-gtd-do))
                seen asked)))
  (:then (equal (car ert-gwt--when-value) 'session))
  (:then (equal (cadr ert-gwt--when-value) '(delegated "calls" 15 "low")))
  (:then (equal (nth 2 ert-gwt--when-value) '("View type: "))))

;; The package root keeps lisp/ on the load path.

(ert-gwt-deftest
  (:when (let ((lisp-dir (expand-file-name "lisp" full-gtd--package-root)))
           (list (file-directory-p lisp-dir)
                 (car (member lisp-dir load-path)))))
  (:then (equal (car ert-gwt--when-value) t))
  (:then (equal (cadr ert-gwt--when-value)
                (expand-file-name "lisp" full-gtd--package-root))))

(provide 'entry-tests)

;;; entry-tests.el ends here
