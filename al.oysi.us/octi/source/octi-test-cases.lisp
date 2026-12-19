;;
;;  octi-test-cases.lisp
;;
;;   Contains test cases for the Octi alpha-beta routine.
;;
;;   Charles Sutton                   12 Oct 2000
;;
;;----------------------------------------------
;;   This software is licensed; see the file
;;   LICENSE for details.
;;----------------------------------------------


(in-package "CL-USER")

;;

(defstruct test-case
  id
  board
  eval-fn
  depth
  to-move
  expected-move)

(defvar *octi-test-cases* nil)

(defun clear-test-cases ()
  (setq *octi-test-cases* nil))

(defun add-test-case ( id red-pieces blue-pieces depth eval-fn to-move expected-move )
  (let* ((board (define-board red-pieces blue-pieces))
         (moving-player (find-player board to-move)))
    (setf (board-to-move board) moving-player)
    (push
     (make-test-case
      :id id
      :board board
      :depth depth
      :eval-fn eval-fn
      :to-move moving-player
      :expected-move expected-move)
     *octi-test-cases*)))

(defun run-test-case ( test-case )
  (let ((searcher (alpha-beta-searcher 
                   (test-case-depth test-case)
                   (test-case-eval-fn test-case))))
    (print test-case)
    (print-board (test-case-board test-case))
    (format t "Expected move: ~a~%" (test-case-expected-move test-case))
    (format t "Actual move: ")
    (let* ((b (copy-board (test-case-board test-case)))
           (player (board-to-move b))
           (move (funcall searcher player b)))
      (write-octi-move move 
                       (test-case-board test-case)
                       *standard-output*)
      move)))

(defun debug-test-case ( test-case )
  (let ((explorer (alpha-beta-explorer 
                   (test-case-depth test-case)
                   (test-case-eval-fn test-case))))
    (funcall explorer
             (test-case-to-move test-case)
             (test-case-board test-case))))

(defun define-board ( red-pieces blue-pieces )
  (let* ((board (empty-board-w-players))
         (red-player (find-player board red))
         (blue-player (find-player board blue)))
    (dolist (piece-spec red-pieces)
      (add-piece-string board red-player piece-spec))
    (dolist (piece-spec blue-pieces)
      (add-piece-string board blue-player piece-spec))
    board))

(defun add-piece-string (board player piece-spec)
  (add-octi-piece board player (make-string-input-stream piece-spec)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;  Other tests not related to the RUN-TEST-CASE test.
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defun readable-legal-moves (player-name board)
  "Debugging function to output legal moves from a board in octi notation."
  (let ((player (find-player board player-name)))
    (mapc 
        #'(lambda (move)
            (write-octi-move move board *standard-output*)
            (terpri *standard-output*))
      (legal-moves player board t))
    player))

(defun legal-moves-valid? ( board )
  "Verifies that each move returned by LEGAL-MOVES for BOARD also
   passes the VALID-MOVE-P test."
  (every 
   #'(lambda (player)
       (every 
        #'(lambda (move) (valid-move-p move player board))
        (legal-moves player board)))
   (board-players board)))

#| 
(defun serialize-board ( board ) 
   (mapcar
    #'(lambda (player)
        (list
         (player-prongs player)
         (player-reserve-pods player)
         (player-captured-pods player)))
    (board-players board))
   (let ((player (find-player board blue)))
     (apply #'nconc
            (map 
             #'(lambda (square)
                 (and (square-occupied board player square)
                      (stack-all-pieces
                       (bref board square)))))))
|#

(defun random-board ( num &key (print t))
  "Returns a board that has had two random movers make NUM moves each.
   If PRINT is T, then print each intermediate board."
  (let* ((board (initial-board))
         (blue-player (find-player board blue))
         (red-player (find-player board red)))
    (loop
     for i from 1 to num
     for player = red-player then (next-to-play board player nil)
     do
     (setq board (get-move #'random-strategy player board t))
     (when print
       (format t "~%~%MOVE ~a~%" i)
       (print-board board)
       (format t " ~a ~a ~a ~a ~a ~a~%~%"
               (player-prongs blue-player)
               (player-reserve-pods blue-player)
               (player-captured-pods blue-player)
               (player-prongs red-player)
               (player-reserve-pods red-player)
               (player-captured-pods red-player))))
    board))

(defun undo-test (&optional (num 50))
  "Test of the undo facility.  Lets two random movers make 50 moves each on an initial board, then
undoes all the moves.  You should end up with an initial board."
  (let* ((board (random-board num))
         (blue-player (find-player board blue))
         (red-player (find-player board red)))
    (print-board board)
    (loop
     for i from num downto 1 
     for player = blue-player then (next-to-play board player nil)
     do
     (let ((move (pop (board-undo-list board))))
       (undo-move move player board)
       (format t "MOVE ~a~%" i)
       (print-board board)
       (format t "~a ~a ~a ~a ~a ~a ~a~%~%"
               move
               (player-prongs blue-player)
               (player-reserve-pods blue-player)
               (player-captured-pods blue-player)
               (player-prongs red-player)
               (player-reserve-pods red-player)
               (player-captured-pods red-player))))
    (print-board board)
    board))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; list of test cases
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(clear-test-cases)

;;  A searcher using material-eval-fn should take
;;   any good jump it sees....
(add-test-case
 0
 (list
  "33bcdef")
 (list
  "44bc"
  "56e")
 1
 (difference-fn #'material-eval-fn)
 red
 "33bcdef-55x")

;; ...unless a worse capture would happen afterward
(add-test-case 
 0
 (list
  "33bcdef")
 (list
  "44bc"
  "56e")
 3
 (difference-fn #'material-eval-fn)
 red
 "33bcdef+g")

;;  If the search sees really far ahead,
;;   it will try to set up future captures.
(add-test-case 
 0
 (list
  "33bcdef")
 (list
  "44bc"
  "56e")
 4
 (difference-fn #'material-eval-fn)
 red
 "33bcdef+a")

;; To explore heap overflow with undo alpha-beta
(add-test-case
 :overflow
 (list
  "73")
 (list 
  "68afgh"
  "68cfd")
 4
 (difference-fn #'material-eval-fn)
 red
 "not determined")

;;  Following tests bug with legal-moves and stacks
;;   (legal-jump-moves would return moves that move
;;    every pod in the stack but not any others)
(add-test-case
 4
 (list
  "37adef"
  "38ae"
  "57a"
  "73"
  )
 (list 
  "68afgh"
  "68cfd")
 4
 (difference-fn #'material-eval-fn)
 red
 "not determined")
