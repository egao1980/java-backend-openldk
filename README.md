# java-backend-openldk

SBCL loader for Java libraries on [OpenLDK](https://github.com/atgreen/openldk) 1.0.2.

OpenLDK is GPL-3.0-or-later with the Classpath exception. This system is MIT. It calls `openldk.interop` only. Jar bytes go through `cl-stack-http`. SHA-256 goes through `crypto-protocol`. Paths go through `cl-stack-pathlib`.

```lisp
(asdf:load-system "crypto-backend-ironclad")
(asdf:load-system "http-backend-async") ; or another stack-http backend
(asdf:load-system "java-backend-openldk")

(ldk-java:add-maven-jar "commons-codec:commons-codec:1.17.1"
                        :sha256 "...")
(ldk-java:jstatic "java.lang.Math" "max(II)" 3 4)
```

`JAVA_HOME` should be a JDK 25. If it is unset, OpenLDK fetches Temurin.

The runtime is SBCL outside Windows. OpenLDK `src/jrt.lisp` reads `sb-posix:mmap`, and Windows SBCL does not export it. Jar download and checksum code still loads there.

## Jars from asdf-java

A system lists its Maven artifacts with [asdf-java](https://github.com/egao1980/asdf-java)'s `:maven-dependencies` (transitive dependencies resolved by coursier or Maven) and adds an `:ldk-classpath` component. `(asdf:load-system "my-app")` resolves the jars and puts them on the OpenLDK classpath. No init code.

```lisp
(defsystem "my-app"
  :defsystem-depends-on ("java-backend-openldk") ; brings asdf-java
  :components ((:maven-dependencies "java" :artifacts ("org.apache.commons:commons-lang3:3.17.0"))
               (:ldk-classpath "openldk")
               (:file "app")))
```

- `:ldk-classpath` load-op runs after the `:maven-dependencies` load-op. No `:serial` needed.
- `:from "name"` picks a `:maven-dependencies` component. Default: the first one.
- It adds the jars of that component's set. The default set is shared by every system, so jars of other systems in the set come too.
- From code: `(ldk-java:add-system-classpath "my-app")`. It skips jars already added in this image (`*classpath-jars*`).
- `(ldk-java:system-jars-to-add "my-app")` lists what it would add, without the JVM.
- Needs `coursier`/`cs` or `mvn` on `PATH`. Settings, conflicts and restarts: see the asdf-java README.

## Deprecated: `:ldk-maven-jar`

`:ldk-maven-jar` still works in 0.2.x and goes away in the next minor release. It fetches one jar with no dependencies:

```lisp
(:ldk-maven-jar "commons-codec"
 :coordinates "commons-codec:commons-codec:1.17.1"
 :sha256 "...")
```

At load-op it signals `ldk-java:deprecated-component`, a `style-warning`. Muffle it with `muffle-warning` in a `handler-bind`. Move to `:maven-dependencies` + `:ldk-classpath`.

`add-maven-jar` (the function) stays: one jar, optional SHA-256, no resolver needed.

## Limits

- No transitive dependencies through `add-maven-jar` / `:ldk-maven-jar`. Use asdf-java for those.
- No per-jar SHA-256 pin on the asdf-java route. coursier checks the repository checksum files; Maven only warns on a mismatch by default.
- The runtime and the ASDF components need SBCL outside Windows. `system-jars-to-add` loads everywhere.

`RETRY` fetches a jar or starts the runtime again. `USE-VALUE` replaces bad Maven coordinates, or accepts a jar whose checksum does not match.
