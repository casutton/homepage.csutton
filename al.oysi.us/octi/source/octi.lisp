;;
;;  octi.lisp
;;
;;   Main functions for Octi program.
;;
;;  Charles Sutton      March 2000
;;
;;----------------------------------------------
;;   This software is licensed; see the file
;;   LICENSE for details.
;;----------------------------------------------



#-LispWorks
(in-package "USER")

#+Release
(eval-when (compile)
  (declaim (optimize (speed 3) (safety 1) (space 0) (debug 0))))

#-Release
(eval-when (compile)
  (declaim (optimize safety debug)))

;; directions and players

(defparameter all-directions #(-9 1 11 -10 10 -11 -1 9))
(defenum direction-symbols   (nw n ne   w  e  sw  s se))

(defmacro do-directions ((var &optional retform) &body body)
  `(dolist (,var (list n ne e se s sw w nw) ,retform)
     ,@body))

;;  Structure that encapsulates the state of a player in the game.
(defstruct player
  (name #\?)
  (time 0)               ; player's time remaining in internal time units
  (prongs 25)
  (max-pods 7)           ; not strictly necessary, placed here for
                         ; convenience when writing evaluation functions
  (reserve-pods 4)
  (captured-pods 0))	 ; pods captured *from* player, not by player.

(defvar blue #\B)
(defvar red #\R)

(defun player-equal (player1 player2)
  "Returns T if two player structures represent the same
   player, although possibly at different points in time."
  (eql
   (player-name player1)
   (player-name player2)))

(defun player-equiv (player1 player2)
  (and
   (= (player-prongs player1)
      (player-prongs player2))
   (= (player-reserve-pods player1)
      (player-reserve-pods player2))
   (= (player-captured-pods player1)
      (player-captured-pods player2))
   (eql (player-name player1)
        (player-name player2))))

(defun set-player-time (player minutes)
  (setf (player-time player)
    (* 60 minutes
       internal-time-units-per-second)))

(deftype direction ()
  '(integer 0 7))

(defun line-for-direction ( dir )
  "Returns an ASCII line drawing character to represent DIR.
   DIR must be of type direction."
  (char "\\|/--/|\\" dir))


;; pieces

(defstruct (piece (:print-function print-piece)
                  (:copier nil))
  (prongs (make-array 8 :element-type 'boolean :initial-element nil))
  player)

(defun piece-num-prongs (piece)
  (count t (piece-prongs piece)))

(defun piece-has-prong-p (piece dir)
  (aref (piece-prongs piece) dir))

(defun all-prong-dirs ( piece )
  (let ((result ()))
    (dotimes (i (length (piece-prongs piece)) result)
      (when (aref (piece-prongs piece) i)
	(push i result)))))

(defun piece-add-prong (piece dir)
  (setf (aref (piece-prongs piece) dir) t)
  piece)

(defun piece-move-prong (piece old-dir new-dir)
  (setf (aref (piece-prongs piece) old-dir) nil)
  (setf (aref (piece-prongs piece) new-dir) t)
  piece)

(defun piece-remove-prong (piece dir)
  (setf (aref (piece-prongs piece) dir) nil)
  piece)

(defun copy-piece ( piece )
  (make-piece
   :prongs (copy-seq (piece-prongs piece))
   :player (piece-player piece)))

(defun piece-equal ( piece1 piece2 )
  (and
   (eql (piece-player piece1)
        (piece-player piece2))
   (equalp
    (piece-prongs piece1)
    (piece-prongs piece2))))
  
(defun prong-char ( piece dir )
  (if (piece-has-prong-p piece dir)
      (line-for-direction dir)
    #\Space))

(defun piece-print-top-row ( piece stream )
  (format stream "~c~c~c "
	  (prong-char piece nw)
	  (prong-char piece n)
	  (prong-char piece ne)))

(defun piece-print-mid-row ( piece stream )
  (format stream "~c~c~c "
	  (prong-char piece w)
	  (piece-player piece)
	  (prong-char piece e)))

(defun piece-print-bot-row ( piece stream )
  (format stream "~c~c~c "
	  (prong-char piece sw)
	  (prong-char piece s)
	  (prong-char piece se)))
    
(defun print-piece (piece stream depth)
  (declare (ignore depth))
  (terpri stream)
  (piece-print-top-row piece stream) (terpri stream)
  (piece-print-mid-row piece stream) (terpri stream)
  (piece-print-bot-row piece stream) (terpri stream)
  (terpri stream)
  piece)

(defun opponent (player board)
  (find-if
   #'(lambda (p)
       (not (player-equal p player)))
   (board-players board)))

;; piece stack

(defstruct (stack (:copier nil))
  (pieces))

(defun stack-first-piece ( stack )
  (first (stack-pieces stack)))

(defun stack-all-pieces ( stack )
  (copy-list (stack-pieces stack)))

(defun stack-num-pieces ( stack )
  (length (stack-pieces stack)))

(defun stack-equal ( stack1 stack2 )
  (every #'piece-equal
         (stack-pieces stack1)
         (stack-pieces stack2)))

(defun stack-add-piece ( stack piece )
  (push piece (stack-pieces stack))
  stack)

(defun stack-add-piece-at ( stack piece pos )
  (setf (stack-pieces stack)
        (insert! piece (stack-pieces stack) pos))
  stack)

(defun stack-remove-piece ( stack piece )
  (setf (stack-pieces stack)
    (delete piece (stack-pieces stack)))
  stack)

(defun stack-pop-piece ( stack )
  (pop (stack-pieces stack)))

(defun stack-position ( stack piece )
  (position piece (stack-pieces stack)))

(defun stack-empty (stack)
  (null (stack-pieces stack)))

(defun stack-make-empty ( stack )
  (setf (stack-pieces stack) ()))

(defmacro do-stack ((var stack &optional result) &body body)
  `(dolist (,var (stack-pieces ,stack) ,result)
      ,@body))

(defun copy-stack ( stack )
  (make-stack
   :pieces
   (mapcar #'copy-piece
	   (stack-pieces stack))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Board
;;  A board encompasses the entire state of the game
;;   at a given time: the position of the pieces on the
;;   board, and the amount of resources each player has.
;;   So a better name for this would be 'GAME-STATE', but
;;   we're stuck with board for historical reasons.
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defconstant board-size 121)

(defstruct (board (:copier nil)
                  (:print-function print-board-unreadably))
  
  ;;  A list of player structures that contains
  ;;  the state of everyone playing the game
  (players nil :type list)

  ;;  An array of size BOARD-SIZE (q.v.) which
  ;;  containts the state of the board per se.
  (squares (make-array board-size :element-type 'stack)
           :type (simple-array stack (121)))

  (to-move nil)
  (undo-list nil)
  )

(defun first-player (board)
  (first
   (board-players board)))

(defun find-player (board player-name)
  (find player-name 
        (board-players board)
        :key #'player-name))

(defun bref (board square) 
  (aref 
   (board-squares board)
   square))

(defsetf bref (board square) (val)
  `(setf (aref 
          (board-squares ,board)
          ,square)
     ,val))

(defun bref-coords (board row col) 
  (aref (board-squares board)
        (+ row (* 10 col))))

(defsetf bref-coords (board row col) (val)
  `(setf (aref 
          (board-squares ,board)
          ,(+ row (* 10 col)))
     ,val))

(defun board-equal ( board1 board2 )
  (and
   (every #'player-equiv
          (board-players board1)
          (board-players board2))
   (player-equiv
    (board-to-move board1)
    (board-to-move board2))
   (every #'(lambda (x y)
              (cond
               ((null x) (eql x y))
               (t (stack-equal x y))))
          (board-squares board1)
          (board-squares board2))))

(defun squarep ( square )
  (and (integerp square)
       (<= 11 square 99)))

(defun square-valid (board square)
  (bref board square))

(defun square-empty (board square)
  (and
   (square-valid board square)
   (stack-empty
    (bref board square))))

(defun square-occupied (board square player)
  (let ((piece (stack-first-piece
		(bref board square))))
    (and
     piece
     (eql (piece-player piece)
          (player-name player)))))

(defmacro do-board ((var square board &optional result) &body body)
  `(dotimes (,square (length (board-squares ,board)) ,result)
     (let ((,var (bref ,board ,square)))
       (when ,var
	 ,@body))))

(defun copy-board (board)
  ;; Note that the undo list is not copied.  This is a feature.
  (let ((new-board (make-board
                    :players (mapcar #'copy-player
                               (board-players board))
                    :squares (copy-seq
                              (board-squares board)))))
    (setf (board-to-move new-board)
          (find-player new-board
                       (player-name 
                        (board-to-move board))))
    (dotimes (i (length (board-squares new-board)) new-board)
      (let ((item (bref new-board i)))
        (setf (bref new-board i)
          (when item
            (copy-stack item)))))))
  
(defconstant all-squares
    (loop for i from 11 to 99 when (<= 1 (mod i 10) 9) collect i))

(defvar all-players (list blue red))

(defparameter default-octi-squares
    '((#\R . (33 53 73))
      (#\B . (37 57 77))))

(declaim (inline square-x))
(defun square-x ( square )
  (floor square 10))

(declaim (inline square-y))
(defun square-y ( square )
  (mod square 10))

(defun all-octi-squares ()
  (loop 
      for (elem) on default-octi-squares
      appending (cdr elem)))

(defun octi-squares-for-player ( player )
  (cdr (assoc (player-name player)
              default-octi-squares)))

(defun player-squares-occupied ( board player )
  (remove-if-not 
   #'(lambda (square)
       (square-occupied board square player))
   all-squares))

(defun empty-board ()
  (let ((board (make-board)))
    (dolist (square all-squares)
      (setf (bref board square) (make-stack)))
    board))

(defun empty-board-w-players (&key (minutes 10))
  (let ((board (empty-board))
        (time (* 60 internal-time-units-per-second minutes)))
    (dolist (player-name all-players)
      (let ((player (make-player :name player-name :time time)))
        (push player (board-players board))))
    board))

(defun initial-board (&optional (minutes 10))
  (let ((board (empty-board)))
    (dolist (player-name all-players)
      (let ((player (make-player :name player-name
                                 :time (* 60 internal-time-units-per-second minutes))))
        (push player (board-players board))
        (setf (board-to-move board)
              (first 
               (board-players board)))
        (dolist (octi-square (octi-squares-for-player player))
          (stack-add-piece 
           (bref board octi-square) 
           (make-piece :player (player-name player))))))
    board))

(defun print-board-unreadably (board stream depth)
  (declare (ignore depth))
  (terpri stream)
  (format stream "#<BOARD :PLAYERS ~D>" 
    (board-players board)))

(defun print-board (board)
  (dolist (player (board-players board))
    (format t "~2&~c: ~a free pods   ~a captured   ~a prongs  time: "
      (player-name player)
      (player-reserve-pods player)
      (player-captured-pods player)
      (player-prongs player))
    (write-time t (player-time player)))
  (format t "~2&      10  20  30  40  50  60  70  80  90   ")
  (loop for row from 9 downto 1 do
	(format t "~&     ")
	(loop for col from 1 to 9
	    for piece = (stack-first-piece 
			 (bref-coords board row col))
	    do (if piece
		   (piece-print-top-row piece t)
		 (write-string "    ")))
	(terpri)
	(format t "~&  ~d  " row)
	(loop for col from 1 to 9
	    for piece = (stack-first-piece 
			 (bref-coords board row col))
	    do (if piece
		   (piece-print-mid-row piece t)
		 (write-string "    ")))
	(terpri)
	(format t "~&     ")
	(loop for col from 1 to 9
	    for piece = (stack-first-piece 
			 (bref-coords board row col))
	    do (if piece
		   (piece-print-bot-row piece t)
		 (write-string "    "))))
  (format t "~2&      10  20  30  40  50  60  70  80  90   ")
  (format t "~2&"))


(defun find-piece (board directions square)
  "Finds a piece on BOARD on square SQUARE with prongs in directions
   DIRECTIONS.  DIRECTIONS should be a list of DIRECTIONS saying
   which directions the piece should have prongs in."
  (let ((stack (bref board square)))
    (do-stack (piece stack)
       (when (set-equal (all-prong-dirs piece)
                        directions)
         (return piece)))))

(defun find-piece-loc (board directions square)
  "Similar to FIND-PIECE, but returns a piece locator rather than
   the actual piece datastructure."
  (let ((stack (bref board square)))
    (do-stack (piece stack)
      (when (set-equal (all-prong-dirs piece)
                       directions)
        (return 
          (list square (stack-position stack piece)))))))

(defun player-owns-piece-p (player board piece)
  (eql
   (piece-player piece)
   (player-name player)))

;;  moves
;;
;;    a move may either jump, add a pod, add a prong
;;    or reposition a prong
;;

;; functions for dealing with piece locators.
;;  a piece locator is a list (square num) that designates
;;   a piece in a board datastruct without actually containing
;;   a pointer to the piece.  This allows the same move datastructure
;;   to be used with two boards that are the same but not eq.

(defun make-piece-loc ( square piece-num )
  (list square piece-num))

(defun piece-loc-square ( piece-loc )
  (first piece-loc))

;;  defstructs for each move type

(defstruct jump-move
  piece-loc
  from-square
  to-squares       ; List of squares the pod hits during the jump
  capture-squares  ; List of squares from which the pod captures
                   ;  squares during the jump.
  captured-pieces  ; List of captured-piece objects removed during the
                   ;  jump, used for undoing.
  )
;;  hack: keeping track of squares captured (rather than
;;   pieces) does not allow capturing only one pod out of a
;;   stack.
;; CAS 5/12 -- Turns out this is fine, because according to Octimon
;;  Octi rules don't allow it either.

(defstruct add-pod-move
  square
  captured?)

(defstruct add-prong-move
  piece-loc
  dir)

(defstruct reposition-prong-move
  piece-loc
  from-dir
  to-dir)

(defun jump-move-piece (board move)
  (lookup-piece-location board 
                         (jump-move-piece-loc move)))

(defun add-prong-move-piece (board move)
  (lookup-piece-location board
                         (add-prong-move-piece-loc move)))

(defun reposition-prong-move-piece (board move)
   (lookup-piece-location board
                          (reposition-prong-move-piece-loc move)))

(defun lookup-piece-location (board piece-loc)
  (get-piece board 
    (first piece-loc)
    (second piece-loc)))

(defun move-p (move)
  ;;  Ordered in approximate order of frequency
  (or
   (jump-move-p move)
   (add-prong-move-p move)
   (add-pod-move-p move)
   (reposition-prong-move-p move)))

(defun jump-move-list-p ( move-list )
  (and (listp move-list)
       (every #'jump-move-p move-list)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;  do-move
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defun do-move (move player board)
  "Destructive"
;;  (push move (board-undo-list board))
  (cond
   ((jump-move-list-p move) (do-jump-move-list move player board))
   ((add-prong-move-p move) (do-add-prong-move move player board))
   ((add-pod-move-p move) (do-add-pod-move move player board))
   ((reposition-prong-move-p move) (do-reposition-prong-move move player board))
   (t (cerror "Return NIL" "Invalid move type: ~S" move)
      nil))
  board)

(defun do-jump-move-list (move-list player board)
  (let ((piece-list ()))
    (dolist (move move-list)
      (push (jump-move-piece board move) piece-list))
    (loop
       for move in move-list
       for piece in (nreverse piece-list)
       do (do-jump-move move piece player board))))

(defun do-jump-move (move piece player board)
;;  (break "ok2")
    (stack-add-piece
      (bref board 
	     (car
	      (last 
	       (jump-move-to-squares move))))
      piece)
    (stack-remove-piece 
     (bref board (jump-move-from-square move))
     piece)
    (dolist (square (jump-move-capture-squares move))
      (dolist (cap-piece (stack-all-pieces (bref board square)))
        (incf (player-prongs player)
              (piece-num-prongs cap-piece))
        (incf (player-captured-pods
               (find-player board
                            (piece-player cap-piece))))
        ;;  This is bad.  We store the captured pieces in the
        ;;   jump-move structure for undoing, but the jump-move
        ;;   structure should really be read only.
        ;;  (What happens is that a in list of jumps returned by LEGAL-MOVES,
        ;;    different alternatives for a stack may share jump-move structures!
        ;;    This is because the stack expansion, which uses CARTESIAN-PRODUCT,
        ;;    doesn't copy over jump structures.  We'll hack for now by clearing
        ;;    this field in the undo routine, but a better solution would be nice.)
        (push (make-captured-piece
               :piece cap-piece
               :square square)
              (jump-move-captured-pieces move)))
      (stack-make-empty 
       (bref board square))))

(defun do-add-prong-move (move player board)
  (piece-add-prong
   (add-prong-move-piece board move)
   (add-prong-move-dir move))
  (decf (player-prongs player)))

(defun do-add-pod-move (move player board)
  (stack-add-piece
   (bref board (add-pod-move-square move))
   (make-piece :player (player-name player)))
;;  (print-board board)
  (if (add-pod-move-captured? move)
      (decf (player-captured-pods player))
    (decf (player-reserve-pods player)))
;;  (print-board board)
#+a  (break "ok"))

(defun do-reposition-prong-move (move player board)
  (declare (ignore player))
  (piece-move-prong
   (reposition-prong-move-piece board move)
   (reposition-prong-move-from-dir move)
   (reposition-prong-move-to-dir move)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; captured-piece
;;  (This hack is necessary because we need the piece's former
;;   location, its player, & its prongs.  No datastructure
;;   or using Octi notation currently gives us this.)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defstruct captured-piece
  piece
  square)

(defun uncapture-piece (board capturing-player piece)
  (let ((restore-piece (captured-piece-piece piece))) ;whew!
    ;; restore the number of captured pods for the captured player
    (decf (player-captured-pods
           (find-player board
                        (piece-player restore-piece))))
    ;; restore the prongs for the capturing player
    (decf (player-prongs capturing-player)
          (piece-num-prongs restore-piece))
    ;; and finally put the captured piece back where it was
    (stack-add-piece
     (bref board (captured-piece-square piece))
     restore-piece)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; undo-move
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defgeneric undo-move (move player board)
  (:documentation "Undoes MOVE for PLAYER on BOARD.  Assumes that MOVE is the immediately previous
move made to BOARD.  (Will probably fail miserably otherwise.)  Destructive; not guaranteed
to return any useful value."))

(defmethod undo-move ((move add-pod-move) (player player) (board board))
  (stack-remove-piece
   (bref board (add-pod-move-square move))
   (find-piece board nil
               (add-pod-move-square move)))
  (if (add-pod-move-captured? move)
      (incf (player-captured-pods player))
    (incf (player-reserve-pods player))))
  
(defmethod undo-move ((move add-prong-move) (player player) (board board))
  (piece-remove-prong 
   (add-prong-move-piece board move)
   (add-prong-move-dir move))
  (incf (player-prongs player)))

(defmethod undo-move ((move reposition-prong-move) (player player) (board board))
  (declare (ignore player))
  (piece-move-prong
   (reposition-prong-move-piece board move)
   (reposition-prong-move-to-dir move)
   (reposition-prong-move-from-dir move)))

;; Undoing jumps is pretty hairy, because we ensure that pieces in a stack
;;  stay in the same order as when they originally jumped.  (Otherwise,
;;  we'd have to scrap the piece-loc system of denoting pieces entirely.)

;; We have to undo each jump in the reverse order in which it was made.
;;  Otherwise, undo-move for JUMP-MOVE isn't guaranteed to work correctly.
(defmethod undo-move ((move list) (player player) (board board))
;;  (dolist (m (sort (copy-list move) #'>
;;                   :key #'(lambda (move)
;;                           (second (jump-move-piece-loc move)))))
  (dolist (m (reverse move))
    (undo-move m player board))
#+a  (break "ok")
  board)

;; This function assumes that the piece that was jumped is at the top
;;  of whatever stack it ended up on.  In addition, it replaces the piece
;;  with STACK-ADD-PIECE-AT in order to ensure that undo perserves the
;;  stack ordering of the original board.
(defmethod undo-move ((move jump-move) (player player) (board board))
  (let ((piece (stack-pop-piece
                (bref board 
                      (car (last (jump-move-to-squares move)))))))
    (unless piece (error "Error in undo..."))
    (stack-add-piece-at
     (bref board (jump-move-from-square move))
     piece
     (second
      (jump-move-piece-loc move)))
    (dolist (piece (jump-move-captured-pieces move))
      (uncapture-piece board player piece))
    (setf (jump-move-captured-pieces move) nil)))

;;  Debugging method to find out when undo-move screws up
#+no-need
(defmethod undo-move :after (move player board)
  (let ((bad-player (some 
                     #'(lambda (player)
                         (> (+ (player-captured-pods player)
                               (player-reserve-pods player)
                               (pods-for-player board player))
                            7))
                     (board-players board))))
    (when bad-player
      (break "Player ~a exceeds max pods!" bad-player))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;  valid-move-p
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(defun valid-move-p (move player board)
  "Destructive"
  (cond
   ((jump-move-list-p move) (valid-jump-move-list-p move player board))
   ((add-prong-move-p move) (valid-add-prong-move-p move player board))
   ((add-pod-move-p move) (valid-add-pod-move-p move player board))
   ((reposition-prong-move-p move) (valid-reposition-prong-move-p move player board))
   (t (cerror "Consider the move invalid" "Invalid move type: ~S" move)
      nil)))

(defun valid-add-prong-move-p (move player board)
  (let ((piece (add-prong-move-piece board move))
	(dir (add-prong-move-dir move)))
    (and
     (piece-p piece)
     (player-owns-piece-p player board piece)
     (plusp (player-prongs player))
     (not (piece-has-prong-p piece dir)))))

(defun valid-reposition-prong-move-p (move player board)
  (let ((piece (reposition-prong-move-piece board move)))
    (and
     (piece-p piece)
     (player-owns-piece-p player board piece)
     (piece-has-prong-p piece
                        (reposition-prong-move-from-dir move))
     (not 
      (piece-has-prong-p piece
			 (reposition-prong-move-to-dir move))))))

(defun valid-add-pod-move-p (move player board)
  (if (add-pod-move-captured? move)
      (valid-add-captured-pod-move-p move player board)
    (valid-add-noncaptured-pod-move-p move player board)))

(defun valid-add-noncaptured-pod-move-p (move player board)
  (let ((square (add-pod-move-square move)))
    (and
     (plusp (player-reserve-pods player))
     (cond
      ((member square (octi-squares-for-player player))
       (not (square-occupied
	     board square
	     (opponent player board))))
      ((member square (octi-squares-for-player
		       (opponent player board)))
       (square-occupied board square player))
      (t nil)))))

(defun valid-add-captured-pod-move-p (move player board)
  (let ((square (add-pod-move-square move)))
    (and (member square (all-octi-squares))
         (some #'(lambda (sq) (square-occupied board sq player))
               (octi-squares-for-player
                (opponent player board)))
         (plusp (player-captured-pods player))
         (square-occupied board square player))))
     
      
(defun valid-jump-move-list-p (move-list player board)
  (and
   (every 
    #'(lambda (x)
	(eql (jump-move-from-square x)
	     (jump-move-from-square 
	      (car move-list))))
    (cdr move-list))
   (every
    #'(lambda (move)
	(if (leaping-move-p move)
	    (valid-leaping-move-p move player board)
	  (valid-non-leaping-move-p move player board)))
    move-list)))

(defun leaping-move-p (move)
  (not
   (find (- (first (jump-move-to-squares move))
	    (jump-move-from-square move))
	 all-directions 
	 :test #'=)))

(defun valid-non-leaping-move-p (move player board)
  (let* ((piece (jump-move-piece board move))
	 (from-square (jump-move-from-square move))
	 (to-square (first (jump-move-to-squares move)))
	 (move-dir (step-direction from-square to-square)))
    (and
     (piece-p piece)
     (= (length (jump-move-to-squares move)) 1)
     (player-owns-piece-p player board piece)
     move-dir
     (piece-has-prong-p piece move-dir)
     (or (square-empty board to-square)
         (player-owns-piece-p player board
                              (stack-first-piece
                               (bref board to-square))))
     (null (jump-move-capture-squares move)))))

(defun valid-leaping-move-p (move player board)
  (let ((squares-jumped ())
        (piece (jump-move-piece board move)))
    (and
     (piece-p piece)
     (player-owns-piece-p player board piece)
     (do*
	 ((to-squares (jump-move-to-squares move)
		      (cdr to-squares))
	  (square1 (jump-move-from-square move) square2)
	  (square2 (car to-squares) (car to-squares))
	  (valid-so-far? t))
	 ((or (not valid-so-far?)
	      (null to-squares))
	  valid-so-far?)
       (setq valid-so-far? (valid-leap? piece board square1 square2))
       (push (square-jumped square1 square2)
	     squares-jumped))
     (subsetp (jump-move-capture-squares move) squares-jumped))))

(defun leap-direction (from-square to-square)
  (position to-square
            all-directions
            :key #'(lambda (dir)
		     (+ (* dir 2)
          from-square))))

(defun step-direction (from-square to-square)
  (position (- to-square from-square)
	    all-directions
	    :test #'=))

(defun square-jumped (from-square to-square)
  (let ((direction (leap-direction from-square to-square)))
    (and direction
	 (+ (aref all-directions direction)
	    from-square))))

(defun valid-leap? (piece board from-square to-square)
  (let ((direction (leap-direction from-square to-square)))
    (and
     direction
     (piece-has-prong-p piece direction)
     (square-empty board to-square)
     (not (square-empty board
			(square-jumped from-square to-square))))))

  

;;; TODO: Does this make it possible to 'split' a piece by
;;;       jumping it in two separate directions?

(defun final-score (board move)
  (if (player-won-p board 
                    (find-player board red))
      move
    (- move)))

;;  main function

(defparameter *octi-debugger* nil
  "Function to call with two arguments (PLAYER BOARD) which will
   invoke an interactive debugger that will let one figure out
   what the AI is doing.")

(define-condition undo (condition)
  ())

(defun octi (red-strategy blue-strategy &key debugger (print t) (prompt nil) (minutes 120) (board nil))
  (let* ((board (or board
                    (initial-board minutes)))
         (red-player (find-player board red))
         (blue-player (find-player board blue)))
    (when print
      (format t "R strategy: ~A  B strategy: ~A~%" red-strategy blue-strategy)   
      (add-hook *ab-search-done-hook* #'print-ab-statistics))
    (let ((*octi-debugger* debugger))
      (catch :octi-quit
             (loop 
                 for move = 0 then (+ move 1)
                 for player = (board-to-move board)
                 for strategy = (if (player-equal player blue-player)
                                    blue-strategy
                                  red-strategy)
                 until (final-state-p board)
                 do
                 (when (or (eq print t)
                           (and (integerp print)
                                (= 0 (mod move print))))
                   (print-board board)
                   (when (and prompt
                              (not (y-or-n-p "Continue? ")))
                     (throw :octi-quit nil)))
                 (setq board (get-move strategy player board print))
                 finally
                   (progn
                     (when print
                       (format t "~&The game is over.  Final result:")
                       (print-board board)
                       (push board *boards*))
                     (return (values (final-score board move) board))))))))

(defun octi-debug (player board)
  (if *octi-debugger*
      (funcall *octi-debugger* player board)
    (warn "Sorry, no debugger set.")))

(defun hocti (&optional board)
  (octi #'human #'human :board board))

(defun octi-tourney ( comp-plays )
  (let ((human-strategy #'human)
        (computer-strategy 
         (bias-list-searcher 5 *simple-player*)))
    (if (eql comp-plays red)
        (octi computer-strategy human-strategy
              :minutes 240)
      (octi human-strategy computer-strategy
            :minutes 240))))

(defun octi-tourney-rs ( comp-plays )
  (let ((human-strategy #'human)
        (computer-strategy #'random-strategy))
    (if (eql comp-plays red)
        (octi computer-strategy human-strategy
              :minutes 240)
      (octi human-strategy computer-strategy
            :minutes 240))))

(defun cocti (&key (depth 1) (eval-fn #'material-eval-fn) (board (initial-board)))
  (octi (alpha-beta-searcher depth eval-fn) #'human 
        :debugger (alpha-beta-explorer depth eval-fn)
        :board board))

(defun compare-ab-strategies (eval-fn-1 depth-1 eval-fn-2 depth-2)
  (compare-strategies
   (alpha-beta-searcher depth-1 eval-fn-1)
   (alpha-beta-searcher depth-2 eval-fn-2)))

(defun compare-strategies (strategy-1 strategy-2 &key (minutes 30))
  (+ (octi strategy-1 strategy-2 :print 10 :minutes minutes :prompt nil)
     (- (octi strategy-2 strategy-1 :print 10 :minutes minutes :prompt nil))))

(defun next-to-play (board previous-player print)
  (declare (ignore print))
  (opponent previous-player board))

;; This assumes a two player game.  Would have to be changed
;;  to support four-player.
(defun last-to-play (board player)
  (next-to-play board player nil))

(defun get-move (strategy player board print)
  (handler-case
      (let* ((t0 (get-internal-real-time))
             (move (funcall strategy player board))
             (t1 (get-internal-real-time)))
        (decf (player-time player) (- t1 t0))
        (setf (board-to-move board)
              (next-to-play board player print))
        (if (valid-move-p move player board)
	    (progn
	      (when print
                (format t "~&~c moves to " (player-name player))
                (write-octi-move move board *standard-output*))
	      (do-move move player board)
              (push move (board-undo-list board)))
          (progn
            (terpri)
            (princ "Illegal move: ")
            (write-octi-move move board *standard-output*)
            (get-move strategy player board print))))
    (undo (c)
          (undo-move (pop (board-undo-list board))
                     (last-to-play board player)
                     board)
          board))
  board)


;; utilities

(defun legal-moves (player board &optional (reposition? nil))
  (nconc
   (legal-add-pod-moves player board)
   (loop 
       for square in all-squares
       when (square-occupied board square player)
       nconc (all-legal-moves player board square reposition?))))

(defun all-legal-moves (player board square reposition?)
  (nconc 
   (legal-jump-moves player board square)
   (legal-add-prong-moves player board square)
   (when reposition?
     (legal-reposition-prong-moves player board square))))

(defun legal-add-prong-moves (player board square)
  (loop
      for piece-num from 0 to (- (stack-num-pieces 
                                   (bref board square))
                                  1)
      nconc (legal-piece-add-prongs player board square piece-num)))

(defun legal-piece-add-prongs (player board square piece-num)
  (if (<= (player-prongs player) 0)
      nil
    (let ((piece (get-piece board square piece-num))
          (result ()))
      (dotimes (i (length all-directions) result)
        (unless (piece-has-prong-p piece i)
          (push 
           (make-add-prong-move
            :piece-loc (list square piece-num)
            :dir i)
           result))))))
  
(defun legal-reposition-prong-moves (player board square)
  (loop
      for piece-num from 0 to (- (stack-num-pieces
                                   (bref board square))
                                  1)
      nconc (legal-piece-reposition-prongs player board square piece-num)))

(defun legal-piece-reposition-prongs (player board square piece-num)
  (declare (ignore player))
  (let ((piece (get-piece board square piece-num))
        (has-prongs ())
	(no-prongs ())
	(result ()))
    (dotimes (i (length all-directions))
      (if (piece-has-prong-p piece i)
	  (push i has-prongs)
	(push i no-prongs)))
    (dolist (from-dir has-prongs result)
      (dolist (to-dir no-prongs)
	(push 
	 (make-reposition-prong-move
	  :piece-loc (list square piece-num)
	  :from-dir from-dir
	  :to-dir to-dir)
	 result)))))

(defun legal-add-pod-moves (player board)
  (nconc
   (legal-add-reserve-pod-moves player board)
   (legal-add-captured-pod-moves player board)))

(defun legal-add-reserve-pod-moves (player board)
  (let ((result ()))
    (when (plusp (player-reserve-pods player))
      (dolist (own-octi (octi-squares-for-player player))
	(unless (square-occupied board own-octi 
				 (opponent player board))
	  (push
	   (make-add-pod-move :square own-octi)
	   result)))
      (dolist (opponent-octi (octi-squares-for-player 
                              (opponent player board)))
	(when (square-occupied board opponent-octi player)
	  (push
	   (make-add-pod-move :square opponent-octi)
	   result))))
    result))

(defun legal-add-captured-pod-moves (player board)
  (let ((result ()))
    (when (and 
	   (plusp (player-captured-pods player))
	   (some 
	   #'(lambda (square)
	       (square-occupied board square player))
	   (octi-squares-for-player (opponent player board))))
      (dolist (own-octi (octi-squares-for-player player))
	(when (square-occupied board own-octi player)
	  (push
	   (make-add-pod-move 
	    :square own-octi
	    :captured? t)
	   result)))
      (dolist (opponent-octi (octi-squares-for-player 
                              (opponent player board)))
	(when (square-occupied board opponent-octi player)
	  (push
	   (make-add-pod-move 
	    :square opponent-octi
	    :captured? t)
	   result))))
    result))
    
      

(defun legal-player-jump-moves (player board)
  ;;  Although this isn't used for legal move
  ;;   generation, it's useful for evaluation
  ;;   functions
  (loop
    for square in all-squares 
    nconc 
    (delete nil
            (legal-jump-moves player board square))))
    

(defun legal-player-leap-moves (player board)
  ;; Not used for legal move generation.  Useful for
  ;; evaluation functions
  (loop
    for square in all-squares
    nconc
    (loop
      for piece-num from 0 to (1- (stack-num-pieces
                                   (bref board square)))
      nconc
      (delete nil
              (legal-piece-leaps player board square piece-num)))))

(defun legal-jump-moves (player board square)
  (delete nil
          (mapcar 
              #'(lambda (l) (delete nil l))
            (apply 
             #'cartesian-product
             (loop  
               for piece-num from 0 to (1- (stack-num-pieces
                                            (bref board square)))
               for jumps = (legal-piece-jumps player board square piece-num)
               when jumps
               collect (cons nil jumps))))))

(defun legal-piece-jumps (player board square piece-num)
  (nconc
   (legal-piece-steps player board square piece-num)
   (legal-piece-leaps player board square piece-num)))

(defun legal-piece-steps (player board square piece-num)
  (delete nil
          (mapcar
              #'(lambda (dir)
                  (let* ((offset (aref all-directions dir))
                         (to-square (+ square offset)))
                    (when (square-valid board to-square)
                      (when (or (square-empty board to-square)
                                (square-occupied board to-square player))
                        (make-jump-move 
                         :piece-loc (list square piece-num)
                         :from-square square
                         :to-squares (list (+ square offset)))))))
            (all-prong-dirs 
             (get-piece board square piece-num)))))

(defun expand-move-captures ( move )
  (let ((all-jumped-squares 
	 (loop
	     for first-square = (jump-move-from-square move) then second-square
	     and second-square in (jump-move-to-squares move)
	     while second-square
;;;;		   do (format t "EMC: ~a ~A~&" first-square second-square)
	     collect (square-jumped first-square second-square))))

    (mapcar
     #'(lambda (square-list)
	 (make-jump-move 
	  :piece-loc (jump-move-piece-loc move)
	  :from-square (jump-move-from-square move)
	  :to-squares (jump-move-to-squares move)
	  :capture-squares square-list))
     (power-set all-jumped-squares))))

(defun legal-piece-leaps (player board square piece-num)
  (mapcan 
   #'expand-move-captures
   (legal-piece-leaps-helper player board square piece-num)))
   
   
(defun legal-piece-leaps-helper
    (player board square piece-num 
     &optional the-piece
               (from-square square)
	       jumped-squares
	       to-squares)
  (let ((piece (if the-piece
                   the-piece
                   (get-piece board square piece-num)))
        (moves ()))
    (dolist (dir (all-prong-dirs piece))
      (let* ((offset (aref all-directions dir))
	     (jumped (+ square offset))
	     (final-square (+ square offset offset)))
	(when (and
	       (possible-leap? board square dir)
	       (not (member jumped jumped-squares)))
	      (progn
; 	(format t "~%LPL: ~S ~S ~S ~S" offset jumped final-square dir)
		(push (make-jump-move
		       :piece-loc (list from-square piece-num)
		       :from-square from-square
		       :to-squares (reverse (cons final-square to-squares)))
		      moves)
		(setf moves
		  (nconc moves
			 (legal-piece-leaps-helper
			  player board final-square piece-num
                          piece
			  from-square 
			  (cons jumped jumped-squares)
			  (cons final-square to-squares))))))))
    moves))

(defun possible-leap? (board square dir)
  "Returns t iff, based on the board position, a piece with a prong
   in DIR could leap that way from square."
;  (format t "~%PL: ~S ~S ~S" square dir
	;  (and (not (square-empty board (+ square 
		;		   (aref all-directions dir))))
;       (square-empty board (+ square 
	;		      (aref all-directions dir)
		;	      (aref all-directions dir)))))
  (let ((leap-over 
	 (+ square 
	    (aref all-directions dir)))
	(leap-to
	 (+ square 
	    (aref all-directions dir)
	    (aref all-directions dir))))
  (and 
   (square-valid board leap-over)
   (square-valid board leap-to)
   (not (square-empty board leap-over))
   (square-empty board leap-to))))

;; octi-specific utilities


(defun any-legal-move? (board player)
  "Quick test to determine whether PLAYER has any legal moves.  Assumes
   that PLAYER has an open Octi square."
  (or
   (> (player-reserve-pods player) 0)
   (some #'(lambda (square)
             (square-occupied board square player))
         all-squares)))

(defun player-won-p (board player)
  (or
   (every
    #'(lambda (square)
        (square-occupied board square player))
    (octi-squares-for-player (opponent player board)))
   (<=
    (player-time (opponent player board))
    0)
   (not
    (any-legal-move? board (opponent player board)))))

(defun pods-for-player (board player)
  (let ((result 0))
    (do-board (stack square board result)
       (when (square-occupied board square player)
         (incf result (stack-num-pieces stack))))))

(defun captured-pods-for-player (board player)
  (declare (ignore board))
  (player-captured-pods player))
   
(defun prongs-for-player (board player)
  (let ((result 0))
    (do-board (stack square board result)
      (incf result
	    (if (square-occupied board square player)
		(prongs-in-stack stack)
	      0)))))

(defun prongs-in-stack (stack)
  (let ((result 0))
    (do-stack (piece stack result)
       (incf result
          (piece-num-prongs piece)))))

(defun min-distance (square square-list)
  "Returns the distance between SQUARE and the closest square
   in SQUARE-LIST."
  (let ((min-distance most-positive-fixnum))
    (dolist (square-2 square-list min-distance)
      (let ((dist (distance square square-2)))
        (when (< dist min-distance)
          (setq min-distance dist))))))

(defun average-distance (square square-list)
  "Returns the average distance between SQUARE and all
   the squares in SQUARE-LIST."
  (let ((distance 0)
        (num 0))
    (dolist (square-2 square-list)
      (incf distance (distance square square-2))
      (incf num 1))
    (unless (null square-list)
      (/ distance num))))

(defun distance (square square-2)
  "Returns the distance between SQUARE and SQUARE-2."
  (let ((row-1 (floor square 10))
        (col-1 (mod square 10))
        (row-2 (floor square-2 10))
        (col-2 (mod square-2 10)))
    (+ (abs (- row-2 row-1))
       (abs (- col-2 col-1)))))









