;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;;  octi-utilities.lisp
;;
;;   General utilities useful throughout the Octi program.
;;
;;   File organization:
;;     Mathematical utilities
;;     Hook utilities
;;
;;   Charles Sutton          9/4/2000
;;
;;----------------------------------------------
;;   This software is licensed; see the file
;;   LICENSE for details.
;;----------------------------------------------
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(in-package "USER")

;; translation utilities

(defparameter *octi-path*
  (pathname-directory *load-pathname*))

;; mathematical-type utilities

#| 

Example:
(cartesian-product (list 1 2) (list 2 3))
=>
((1 2) (1 3) (2 2) (2 3))

|#

 
(defun cartesian-product ( &rest lists )
  "Returns the cartesian product of all the lists in LISTS."
  (let ((result (list NIL)))
    (dolist (lst lists result)
      (setq result
	(let ((new-result ()))
	  (dolist (new-elem lst new-result)
	    (dolist (old-elem result)
	      (push (cons new-elem old-elem)
		    new-result))))))))

(defun power-set ( set )
  "Returns the power set of SET."
  (cond
   ((null set) (list NIL))
   (t
    (nconc
     (power-set (cdr set))
     (mapcar
      #'(lambda (x) (cons 
		     (car set)
		     x))
      (power-set (cdr set)))))))

(defun set-equal ( set1 set2 )
  (null (set-exclusive-or set1 set2)))

(defun random-elt ( seq )
  (elt seq (random (length seq))))

(defun insert! ( item list pos )
  "Adds ITEM to LIST such that (nth POS LIST) returns ITEM.
   Destructive."
  (when (> pos (length list))
    (setq pos (length list)))
  (cond
   ((= pos 0) (cons item list))
   (t
    (let* ((prev (nthcdr (1- pos) list))
           (next (cdr prev)))
      (setf (cdr prev)
            (cons item next))
      list))))

;;  stuff for hooks

(defun new-hook ()
  nil)

(defmacro add-hook ( hook fn )
  `(push ,fn ,hook))

(defun run-hook ( hook &rest args )
  (dolist (fn hook)
    (apply fn args)))

;;  random utilites

(defmacro defenum (type-name value-names)
  (loop 
      for name in value-names
      for i = 0 then (+ i 1)
      collect `(defconstant ,name ,i) into forms
      finally (return 
		`(progn
		   (deftype ,type-name ()
		     '(integer ,0 ,i))
     ,@forms))))

(defun write-time (stream time)
  "Return a string representing this internal time in min:secs."
  (multiple-value-bind (min sec)
      (floor (round time internal-time-units-per-second) 60)
    (format stream "~2d:~2,'0d" min sec)))
