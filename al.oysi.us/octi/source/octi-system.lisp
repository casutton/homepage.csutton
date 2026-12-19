
#+LispWorks
(defsystem octi (:package "USER")
  :members  ("octi-utilities"
             "octi"
             "octi-strategies"
             "octi-notation"
             "octi-bias-space"
             "octi-test-cases")
  :rules
  ((:in-order-to :compile :all
    (:caused-by (:compile "octi-utilities"))
    (:requires (:load "octi-utilities")))))

