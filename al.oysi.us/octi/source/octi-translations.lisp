;;
;;  octi-translations.lisp
;;
;;   Charles Sutton
;;
;;----------------------------------------------
;;   This software is licensed; see the file
;;   LICENSE for details.
;;----------------------------------------------


(setf (logical-pathname-translations "octi")
    `(("**;*.*.*" ,(directory-namestring *load-pathname*))))
