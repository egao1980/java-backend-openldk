;;; Resolved from the local Maven repository tests/classpath-test.lisp builds.
(defsystem "ldk-java-fixture"
  :defsystem-depends-on ("java-backend-openldk")
  :components ((:maven-dependencies "java" :artifacts ("org.ldkjava.test:app:1.0"))))
