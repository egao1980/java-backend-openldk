(in-package #:java-backend-openldk)

;;; Which jars of an asdf-java classpath set still need to go on the
;;; OpenLDK classpath. Pure: no runtime, no JVM.

(defvar *classpath-jars* '()
  "Keys (JAR-KEY) of the jars ADD-JAR put on the OpenLDK classpath in this image.")

(defun jar-key (jar)
  "Namestring that identifies JAR: its truename when the file exists."
  (let ((file (probe-file jar)))
    (namestring (or file (pathname jar)))))

(defun jars-to-add (jars &optional (added *classpath-jars*))
  "JARS, in order, without duplicates and without those whose JAR-KEY is in ADDED."
  (let ((seen (copy-list added))
        (out '()))
    (dolist (jar jars (nreverse out))
      (let ((key (jar-key jar)))
        (unless (member key seen :test #'string=)
          (push key seen)
          (push jar out))))))

(defun system-jars-to-add (system &optional name (added *classpath-jars*))
  "Jars of SYSTEM's :MAVEN-DEPENDENCIES set (component NAME, default the first)
that ADD-SYSTEM-CLASSPATH would add. The set must be resolved."
  (jars-to-add (asdf-java:system-classpath system name) added))
