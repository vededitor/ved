# JavaScript debugger adapter translation

The JavaScript debugger preserves all twelve production functions from the pinned source, including exact schema data, configuration normalization, package-manager promotion, environment precedence, one-time update checks, DWARF package installation policy and child-session labels. `JsDebugAdapter` owns an atomic one-time flag; `arc.Arc[Delegate]` shares host services, and calls borrow that owner. Inputs and returned JSON/binaries own their buffers.

`Delegate` supplies typed callbacks for missing sibling services: GitHub release retrieval, debugger-directory enumeration, Node runtime and npm operations, TCP allocation, archive download, and logging. Default service callbacks return explicit unavailable-service errors. The download callback is specifically the source's GzipTar operation. Async I/O scheduling belongs to these callbacks and their executor integration; the local orchestration executes them in the source order. No network or process execution is invented by a stub.

The source's `ShellKind::Posix.split` boundary is represented by a local nonexecuting POSIX quote/escape splitter. JSON values are retained as encoded owned values, so arbitrary nested unknown configuration fields and nonstring fields survive normalization. The schema literal is generated directly from the Rust `json!` data, without field substitutions.
