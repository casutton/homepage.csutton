;; -*- lisp-version: "5.0.1 [Windows/x86] (8/3/99 13:33)"; common-graphics: "1.323.2.169"; -*-

(in-package :common-graphics-user)

(defpackage :common-lisp-user (:export))

(define-project :name :octi-project
  :application-type (intern "Standard EXE" (find-package :keyword))
  :modules (list (make-instance 'module :name "octi-utilities.lisp")
                 (make-instance 'module :name "octi.lisp")
                 (make-instance 'module :name "octi-api.lisp")
                 (make-instance 'module :name "octi-strategies.lisp")
                 (make-instance 'module :name "tcp.lisp")
                 (make-instance 'module :name "octi-bias-space.lisp")
                 (make-instance 'module :name "octi-notation.lisp")
                 (make-instance 'module :name "octi-test-cases.lisp"))
  :projects nil
  :libraries nil
  :package-name "COMMON-LISP-USER"
  :main-form nil
  :compilation-unit t
  :verbose nil
  :program-name "Allegro.Program"
  :readable-program-name "Allegro Program"
  :runtime-modules '(:cg :drag-and-drop :lisp-widget
                     :multi-picture-button :common-control
                     :edit-in-place :outline :grid :lisp-group-box
                     :header-control :progress-indicator-control
                     :common-status-bar :tab-control :trackbar-control
                     :up-down-control :dde :mci :carets :hotspots
                     :menu-selection :choose-list :directory-list
                     :color-dialog :find-dialog :font-dialog
                     :string-dialog :yes-no-list-dialog
                     :list-view-control :rich-edit :drawable :ole
                     :ole-server :www :aclwin302)
  :help-file-module (make-instance 'build-module :name "")
  :splash-file-module (make-instance 'build-module :name "")
  :icon-file-module (make-instance 'build-module :name "")
  :include-flags '(:compiler :top-level)
  :build-flags '(:exit-after-build :allow-debug)
  :old-space-size 256000
  :new-space-size 6144
  :on-initialization 'default-init-function)

;; End of Project Definition
