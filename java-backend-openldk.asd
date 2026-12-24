(defsystem "java-backend-openldk"
  :version "0.2.0"
  :description "Load Java libraries on SBCL through OpenLDK. Classpath sets come from asdf-java (:maven-dependencies). Single-jar downloads use cl-stack-http; checksums use crypto-protocol."
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ("asdf-java"
               "cl-stack-http"
               "crypto-protocol"
               ;; OpenLDK src/jrt.lisp reads sb-posix:mmap. Windows SBCL
               ;; does not export that. The GHCR system stays the runtime
               ;; on SBCL outside Windows. SBCL itself only pushes :win32;
               ;; :windows comes from trivial-features, which a fresh image
               ;; has not loaded when this .asd is read.
               (:feature (:and :sbcl (:not (:or :windows :win32))) "openldk/interop"))
  :serial t
  :pathname "src"
  :components ((:file "package")
               (:file "conditions")
               (:file "maven")
               (:file "classpath")
               (:file "runtime" :if-feature (:and :sbcl (:not (:or :windows :win32))))
               (:file "asdf" :if-feature (:and :sbcl (:not (:or :windows :win32)))))
  :in-order-to ((test-op (test-op "java-backend-openldk/tests")))
  :properties
  ;; serapeum depends on iterate. Client 0.23 leaves a non-registry copy in
  ;; place. :with force-installs the GHCR package before the walk.
  (:cl-repo (:ci (:with ("crypto-backend-ironclad" "iterate")))))

(defsystem "java-backend-openldk/tests"
  :depends-on ("java-backend-openldk" "crypto-backend-ironclad"
               (:version "rove" "0.15.1") (:version "rove-fixtures" "0.1.2"))
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "maven-test")
               (:file "classpath-test"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "tests failed for ~A" (component-name c)))))
