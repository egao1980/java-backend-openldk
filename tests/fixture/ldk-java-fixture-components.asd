;;; Component wiring only; never loaded (that would start OpenLDK).
;;; SBCL outside Windows: the classes live in src/asdf.lisp.
(defsystem "ldk-java-fixture-components"
  :defsystem-depends-on ("java-backend-openldk")
  :components ((:maven-dependencies "jars" :artifacts ("org.ldkjava.test:app:1.0"))
               (:maven-dependencies "more" :artifacts ("org.ldkjava.test:lib:1.0"))
               (:ldk-classpath "openldk")
               (:ldk-classpath "openldk-more" :from "more")
               (:ldk-classpath "openldk-missing" :from "nope")
               (:ldk-maven-jar "legacy" :coordinates "org.ldkjava.test:lib:1.0")))
