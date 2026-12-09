(in-package #:java-backend-openldk/tests)

;;; Which jars of an asdf-java set go on the OpenLDK classpath. No JVM:
;;; a local file:// Maven repository (POMs + placeholder jars) and coursier
;;; or Maven, skipped when neither is on PATH.

(defparameter *fixture-dir*
  (asdf:system-relative-pathname "java-backend-openldk" "tests/fixture/"))

(defun fixture-system (name)
  (or (asdf:find-system name nil)
      (progn (asdf:load-asd (merge-pathnames (format nil "~A.asd" name) *fixture-dir*))
             (asdf:find-system name))))

(defun fresh-directory (tag)
  (let ((d (merge-pathnames
            (format nil "ldk-java-test-~A-~36R/" tag
                    (random (expt 36 8) (make-random-state t)))
            (uiop:ensure-directory-pathname (uiop:temporary-directory)))))
    (ensure-directories-exist d)
    d))

(defmacro with-fresh-directory ((var tag) &body body)
  `(let ((,var (fresh-directory ,tag)))
     (unwind-protect (progn ,@body)
       (uiop:delete-directory-tree ,var :validate t :if-does-not-exist :ignore))))

(defparameter *group* "org.ldkjava.test")

(defun write-artifact (repo artifact version &optional dependency)
  (let ((dir (merge-pathnames
              (make-pathname :directory (append '(:relative)
                                                (uiop:split-string *group* :separator ".")
                                                (list artifact version)))
              repo)))
    (ensure-directories-exist dir)
    (with-open-file (s (merge-pathnames (format nil "~A-~A.pom" artifact version) dir)
                       :direction :output :if-exists :supersede)
      (format s "<project><modelVersion>4.0.0</modelVersion><groupId>~A</groupId><artifactId>~A</artifactId><version>~A</version>"
              *group* artifact version)
      (when dependency
        (destructuring-bind (da dv) (uiop:split-string dependency :separator ":")
          (format s "<dependencies><dependency><groupId>~A</groupId><artifactId>~A</artifactId><version>~A</version></dependency></dependencies>"
                  *group* da dv)))
      (format s "</project>~%"))
    (with-open-file (s (merge-pathnames (format nil "~A-~A.jar" artifact version) dir)
                       :direction :output :if-exists :supersede)
      (format s "placeholder ~A ~A~%" artifact version))))

(defun file-url (dir)
  (let ((native (substitute #\/ #\\ (uiop:native-namestring dir))))
    (format nil "file://~:[~;/~]~A" (uiop:os-windows-p) native)))

(defun test-resolver ()
  (cond ((or (asdf-java:find-executable "cs") (asdf-java:find-executable "coursier")) :coursier)
        ((asdf-java:find-executable "mvn") :maven)))

(defun jar-names (jars)
  (sort (mapcar (lambda (j) (file-namestring j)) jars) #'string<))

(defmacro with-local-maven ((resolver) &body body)
  "Fresh set root and file:// repository (app:1.0 → lib:1.0), resolved with RESOLVER."
  (let ((root (gensym)) (repo (gensym)) (old (gensym)))
    `(with-fresh-directory (,root "sets")
       (with-fresh-directory (,repo "repo")
         (write-artifact ,repo "lib" "1.0")
         (write-artifact ,repo "app" "1.0" "lib:1.0")
         (let ((asdf-java:*set-root* ,root)
               (asdf-java:*set* nil)
               (asdf-java:*resolver* ,resolver)
               (asdf-java:*resolve-policy* :resolve)
               (asdf-java:*on-conflict* nil)
               (asdf-java:*repositories* (list (file-url ,repo)))
               (asdf-java:*resolve-args*
                 (when (eq ,resolver :maven)
                   (list (format nil "-Dmaven.repo.local=~A"
                                 (uiop:native-namestring
                                  (merge-pathnames "ldk-java-test-m2/"
                                                   (uiop:ensure-directory-pathname
                                                    (uiop:temporary-directory))))))))
               (asdf-java:*verbose* nil)
               (,old (uiop:getenv "ASDF_JAVA_SET")))
           (setf (uiop:getenv "ASDF_JAVA_SET") "")
           (unwind-protect (progn ,@body)
             (setf (uiop:getenv "ASDF_JAVA_SET") (or ,old ""))))))))

(deftest jars-to-add-drops-added-and-duplicates
  (with-fresh-directory (dir "jars")
    (let ((a (merge-pathnames "a.jar" dir))
          (b (merge-pathnames "b.jar" dir)))
      (dolist (f (list a b))
        (with-open-file (s f :direction :output :if-exists :supersede)
          (write-line "x" s)))
      (ok (equal (jars-to-add (list a b a) '()) (list a b)) "duplicates dropped, order kept")
      (ok (equal (jars-to-add (list a b) (list (jar-key b))) (list a)) "added jars skipped")
      (ok (null (jars-to-add (list a b) (list (jar-key a) (jar-key b)))))
      (ok (string= (jar-key a) (namestring (truename a))) "key is the truename"))))

(deftest system-jars-from-asdf-java
  (let ((resolver (test-resolver)))
    (if (null resolver)
        (skip "neither coursier nor mvn on PATH")
        (with-local-maven (resolver)
          (let ((c (asdf:find-component (fixture-system "ldk-java-fixture") "java")))
            (asdf-java:ensure-maven-dependencies c)
            (let ((set (asdf-java:system-classpath "ldk-java-fixture"))
                  (jars (system-jars-to-add "ldk-java-fixture" nil '())))
              (ok (equal (jar-names jars) '("app-1.0.jar" "lib-1.0.jar"))
                  "transitive jars from the set")
              (ok (equal jars (jars-to-add set '())) "the jars asdf-java resolved")
              (ok (equal (jar-names (system-jars-to-add "ldk-java-fixture" "java"
                                                        (list (jar-key (find "lib-1.0.jar" set :key #'file-namestring :test #'string=)))))
                         '("app-1.0.jar"))
                  "a jar already on the classpath is skipped")
              (let ((*classpath-jars* (mapcar #'jar-key set)))
                (ok (null (system-jars-to-add "ldk-java-fixture")) "nothing left to add"))))))))

(deftest ldk-classpath-component-wiring
  (if (null (find-class 'ldk-classpath nil))
      (skip "the ASDF components load with the OpenLDK runtime (SBCL outside Windows)")
      (let* ((sys (fixture-system "ldk-java-fixture-components"))
             (jars (asdf:find-component sys "jars"))
             (more (asdf:find-component sys "more"))
             (openldk (asdf:find-component sys "openldk")))
        (ok (typep openldk 'ldk-classpath))
        (ok (eq jars (ldk-classpath-source openldk)) "default: the first :maven-dependencies")
        (ok (eq more (ldk-classpath-source (asdf:find-component sys "openldk-more"))) ":from names one")
        (ok (signals (ldk-classpath-source (asdf:find-component sys "openldk-missing"))
                'java-library-error))
        (ok (find-if (lambda (dep)
                       (and (eq (first dep) 'asdf:load-op) (member jars (rest dep))))
                     (asdf:component-depends-on (asdf:make-operation 'asdf:load-op) openldk))
            "load-op runs after the :maven-dependencies load-op"))))

(deftest ldk-maven-jar-is-deprecated
  (if (null (find-class 'asdf::ldk-maven-jar nil))
      (skip "the ASDF components load with the OpenLDK runtime (SBCL outside Windows)")
      (let ((legacy (asdf:find-component (fixture-system "ldk-java-fixture-components") "legacy")))
        (ok (signals (java-backend-openldk::warn-deprecated-maven-jar legacy) 'deprecated-component))
        (ok (typep (make-condition 'deprecated-component :component legacy :replacement "x")
                   'style-warning))
        (ok (search "deprecated"
                    (princ-to-string (make-condition 'deprecated-component
                                                     :component legacy :replacement "x")))))))
