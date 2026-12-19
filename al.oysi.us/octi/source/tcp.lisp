;;
;;  tcp.lisp
;;    Wrapper to smooth over differences between
;;    Lisps wrt tcp calls.
;;
;;  Charles Sutton
;;
;;----------------------------------------------
;;   This software is licensed; see the file
;;   LICENSE for details.
;;----------------------------------------------


(in-package "CL-USER")

#+Allegro
(defun open-tcp-connection (host port)
  (socket::make-socket :remote-host host :remote-port port :format :bivalent))

#+Allegro
(defun read-into-string (stream string &optional (start 0) (end nil))
  (unless end
    (setq end 
          (1- (length string))))
  (do ((i start (+ 1 i))
       (ch (read-char stream nil nil) (read-char stream nil nil)))
      ((or (not (characterp ch))
           (>= i end))
       (progn
         (setf (char string i) ch)
         (- i start -1)))
    (setf (char string i) ch)))

#+Allegro
(defmacro with-timeout ((seconds &body timeout-body) &body body)
  `(mp:with-timeout (,seconds ,@timeout-body)
     ,@body))
