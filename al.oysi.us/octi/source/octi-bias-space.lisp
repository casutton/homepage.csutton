;;
;;  octi-bias-space.lisp
;;
;;   Contains functions for doing bias space search,
;;   and for using bias lists during game-tree search.
;;
;;  Charles Sutton    8/5/2000
;;
;;----------------------------------------------
;;   This software is licensed; see the file
;;   LICENSE for details.
;;----------------------------------------------


(in-package "CL-USER")

;;  We evaluate positions using a polynomial like
;;   the following:
;;
;;    a0 x0 + a1 x1 + a2 x2 + ... + an xn
;;
;;  Each of the terms xi is determined by a function on
;;   the specific board position (e.g., number of prongs,
;;   number of possible moves, etc.)
;;
;;  Each of these is weighetd by the coefficients ai,
;;   which I call _biases_.  I refer to the term
;;   ai xi as a _biased_term_.  This is maintained
;;   in its own structure, below.
;;  
;;  A particular game-tree evaluation function is
;;   thus deter .
;;
;;  We learn a good value for the biases through self-play.
;;  This technique is called bias-space search.
;;
;;  All of this is based on Arthur Samuels's classic
;;  work on checkers (q.v.).
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;;  Structure for biased terms:
;;
;;    weight : integer used as coefficient to weight term.
;;    function : function of two arguments which encapsulates
;;      what criteria this term is using.  The arglist is
;;      (BOARD PLAYER).
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;


(eval-when (compile)
  (declaim (optimize (speed 3) (safety 1) (space 0) (debug 0))))


(defstruct biased-term
  weight
  function)

(defun copy-bias-list ( bias-list )
  (mapcar #'copy-biased-term bias-list))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;  Utilities for creating and using bias-list evaluation
;;   functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;s;;;;;;;;;;;;;;;;;

(defun bias-eval-fn (board player bias-list)
  "Uses a Samuels-like polynomial given by BIAS-LIST to
    evaluate the position BOARD for player PLAYER.
   Bias list should be a list of structures of type
    BIASED-TERM."
  (loop
    for bias in bias-list
    summing
    (* (biased-term-weight bias)
       (funcall
        (biased-term-function bias)
        board player))))

(defun explain-bias-choice (board player bias-list)
  (format t "Evaluation of board:~%")
  (let ((total 0))
    (dolist (bias bias-list)
      (let* ((fn (biased-term-function bias))
             (wt (biased-term-weight bias))
             (value (funcall fn board player))
             (weighted-value (* wt value)))
        (format t "   ~a (~a) * ~a (coeff) => ~a~%" 
          value fn wt weighted-value)
        (incf total weighted-value)))
    (format t "TOTAL: ~a~%" total)))

(defun gen-bias-list-eval-fn (bias-list)
  "Returns a polynomial evaluation function, with the
   polynomial fixed to BIAS-LIST."
  (difference-fn 
   #'(lambda (board player)
       (bias-eval-fn board player bias-list))))

(defun bias-list-searcher (depth bias-list)
  "Returns a strategy that does an alpha-beta search to DEPTH,
   evaluating a position using BIAS-LIST."
  (alpha-beta-searcher depth
                       (gen-bias-list-eval-fn bias-list)))

(defparameter *simple-player*
  (list
   (make-biased-term :weight 4 :function #'neg-octi-square-distance)
   (make-biased-term :weight 1 :function #'material-eval-fn))
  "Bias list for a rudimentary player.")

(defparameter *cas* 
  (list
   (make-biased-term :weight 32 :function #'neg-octi-square-distance)
   (make-biased-term :weight 16 :function #'leaps-eval-fn)
   (make-biased-term :weight -4 :function #'bounding-box-size)
   (make-biased-term :weight 4 :function #'material-eval-fn)
   (make-biased-term :weight 4 :function #'captured-pods-eval-fn)
   (make-biased-term :weight 4 :function #'pods-eval-fn))
  "A sample bias list.")


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;  Bias space search
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;


(defun learn-biases ( bias-list )
  "Returns a bias list learned through self play.
   BIAS-LIST gives an initial list of biases."
  (bias-space-search bias-list #'compare-biases #'successor-biases))

(defun compare-biases ( bias-list-1 bias-list-2 &optional (depth 2))
  "Compares the given two biases using self-play to determine
   which is better.  Returns the better bias list."
  (let ((strategy-1 (bias-list-searcher depth bias-list-1))
        (strategy-2 (bias-list-searcher depth bias-list-2)))
    (if (equal (compare-strategies strategy-1 strategy-2)
               strategy-1)
        bias-list-1
      bias-list-2)))

(defun successor-biases ( bias-list )
  "Returns a list of biases which are 'close to' BIAS-LIST."
  (let ((result nil))
    (dotimes (i (length bias-list) result)
      (let ((bl1 (copy-bias-list bias-list))
            (bl2 (copy-bias-list bias-list)))
        (incf (biased-term-weight (nth i bl1)))
        (decf (biased-term-weight (nth i bl2)))
        (push bl1 result)
        (push bl2 result)))))

(defun bias-space-search (bias-list compare-fn successor-fn)
  (hill-climbing-search bias-list compare-fn successor-fn))

(defun hill-climbing-search (init-elem compare-fn successor-fn &key (equal-fn #'equal) (max-iter most-positive-fixnum))
  "Runs a hill-climbing search.
    INIT-ELEM is the starting value,
    COMPARE-FN a function that compares two values, returning -1 if x < y,
     0 if x = y, and 1 if x > y.
    SUCCESSOR-FN generates a list of successors given an element.
    MAX-ITER specifies that maximum search depth (nil for infinite).
    Note that this is slightly different from standard hill-climbing in that the
     only evaluation function we have compares two elements, rather than just
     assigning a goodness value to a single element."
  (do*
      ((best init-elem)
       (open-list (list init-elem)
                  (append children (cdr open-list)))
       (closed-list nil)
       (children nil nil)
       (current init-elem
                (car open-list))
       (iter 0 (1+ iter)))
      ((or (null open-list)
           (> iter max-iter))
       best)
    (push current closed-list)
    (when (<= (funcall compare-fn current best) 0)
      (setq 
       children (remove-if 
                 #'(lambda (elem)
                     (member elem closed-list :test equal-fn))
                 (funcall successor-fn current))
        best current))))
        
;; test functions for searches

(defun test-succesor-fn ( integer )
  (list (1- integer) (1+ integer)))

(defun test-compare-fn ( x y )
  (let ((fx (* (- x 10) (- x 10)))
        (fy (* (- y 10) (- y 10))))
    (cond
     ((< fx fy) -1)
     ((= fx fy) 0)
     ((> fx fy) 1)
     (t (error "Error! (test-compare-fn ~a ~a)" x y)))))
        
  
