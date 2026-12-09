(in-package #:java-backend-openldk)

(defclass asdf::ldk-maven-jar (asdf:component)
  ((coordinates :initarg :coordinates :reader ldk-maven-jar-coordinates)
   (sha256 :initarg :sha256 :initform nil :reader ldk-maven-jar-sha256)
   (repository :initarg :repository :initform nil :reader ldk-maven-jar-repository))
  (:documentation "Deprecated: use :MAVEN-DEPENDENCIES (asdf-java) + :LDK-CLASSPATH.
One Maven jar, no transitive dependencies, placed on the OpenLDK classpath at
load-op. Signals DEPRECATED-COMPONENT (a STYLE-WARNING) at load-op.
The consuming system must :defsystem-depends-on (\"java-backend-openldk\")."))

(defun warn-deprecated-maven-jar (component)
  "Signal DEPRECATED-COMPONENT for an :LDK-MAVEN-JAR COMPONENT."
  (warn 'deprecated-component
        :component component
        :replacement "(:maven-dependencies \"java\" :artifacts (\"g:a:v\")) + (:ldk-classpath \"openldk\")"))

(defmethod asdf:component-pathname ((component asdf::ldk-maven-jar))
  nil)

(defmethod asdf:input-files ((op asdf:compile-op) (component asdf::ldk-maven-jar))
  nil)

(defmethod asdf:output-files ((op asdf:compile-op) (component asdf::ldk-maven-jar))
  (values nil t))

(defmethod asdf:perform ((op asdf:compile-op) (component asdf::ldk-maven-jar))
  nil)

(defmethod asdf:perform ((op asdf:load-op) (component asdf::ldk-maven-jar))
  (warn-deprecated-maven-jar component)
  (apply #'add-maven-jar
         (ldk-maven-jar-coordinates component)
         (append (when (ldk-maven-jar-sha256 component)
                   (list :sha256 (ldk-maven-jar-sha256 component)))
                 (when (ldk-maven-jar-repository component)
                   (list :repository (ldk-maven-jar-repository component))))))

;;; (:ldk-classpath "openldk" [:from "java"]): at load-op, puts the jars of
;;; the system's asdf-java :MAVEN-DEPENDENCIES component on the OpenLDK
;;; classpath. It depends on that component's load-op, so no :serial needed.

(defclass ldk-classpath (asdf:component)
  ((from :initarg :from :initform nil :reader ldk-classpath-from
         :documentation "Name of the system's :MAVEN-DEPENDENCIES component. NIL: the first."))
  (:documentation "Puts a :MAVEN-DEPENDENCIES set on the OpenLDK classpath at load-op.
The consuming system must :defsystem-depends-on (\"java-backend-openldk\")."))

;;; ASDF resolves (:ldk-classpath ...) through ASDF/INTERFACE.
(setf (find-class (intern (symbol-name '#:ldk-classpath) '#:asdf/interface))
      (find-class 'ldk-classpath))

(defun %maven-components (component)
  (cond ((typep component 'asdf-java:maven-dependencies) (list component))
        ((typep component 'asdf:parent-component)
         (loop for child in (asdf:component-children component)
               append (%maven-components child)))))

(defun ldk-classpath-source (component)
  "The :MAVEN-DEPENDENCIES component whose set COMPONENT adds."
  (let* ((from (ldk-classpath-from component))
         (all (%maven-components (asdf:component-system component)))
         (found (if from
                    (find from all :key #'asdf:component-name :test #'string=)
                    (first all))))
    (or found
        (error 'java-library-error
               :message (format nil "System ~A has no :maven-dependencies component~@[ named ~A~] for :ldk-classpath ~A"
                                (asdf:component-name (asdf:component-system component))
                                from (asdf:component-name component))))))

(defmethod asdf:component-depends-on ((op asdf:load-op) (component ldk-classpath))
  (cons (list 'asdf:load-op (ldk-classpath-source component))
        (call-next-method)))

(defmethod asdf:component-pathname ((component ldk-classpath))
  nil)

(defmethod asdf:input-files ((op asdf:compile-op) (component ldk-classpath))
  nil)

(defmethod asdf:output-files ((op asdf:compile-op) (component ldk-classpath))
  (values nil t))

(defmethod asdf:perform ((op asdf:compile-op) (component ldk-classpath))
  nil)

(defmethod asdf:perform ((op asdf:load-op) (component ldk-classpath))
  (let ((source (ldk-classpath-source component)))
    (add-system-classpath (asdf:component-system component)
                          (asdf:component-name source))))
