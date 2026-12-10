;;; ci.el --- Project policy for the check suite  -*- lexical-binding: t; -*-

;;; Commentary:

;; Written by ci/bootstrap.sh and owned by this repository: the suite in ci/
;; is shared and gets replaced, this file does not.  It is loaded after
;; ci/config.el, so anything set here wins.
;;
;; Only the keys a project usually differs in are listed; the rest come from
;; ci/config.el.  Delete a form to take the default back.

;;; Code:

;; Declared by ci/config.el; declared here as well so this file can be
;; byte-compiled on its own without a free-variable warning, which is what a
;; reviewer's byte-compile step would otherwise report.
(defvar p/config)

;; full-gtd keeps its implementation in lisp/ and its entry point at the root,
;; which is the layout the suite already assumes: `:submodule-dir' is "lisp",
;; `:test-dir' is "test", `:tooling-dir' is "ci".  Nothing to override there.

;; The floor is the one the package declares in Package-Requires, not the one
;; the suite runs on: a package that claims a newer Emacs than its tests run on
;; fails this check, so the two have to be kept together.
(setq p/config
      (plist-put p/config :emacs-versions '("29.1")))

;; The tests tell their stories with `ert-gwt', which is a test-only
;; dependency: the package itself does not require it, so it belongs here
;; rather than in Package-Requires.  It comes from MELPA like any other
;; dependency, into the project cache, so the version the suite compiles
;; against does not depend on what the machine happened to install.
(setq p/config
      (plist-put p/config :test-packages '(ert-gwt)))

(provide 'ci)

;;; ci.el ends here
