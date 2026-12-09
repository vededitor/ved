# Web example build task (rank 916)

The port preserves discovery ordering, Cargo arguments and environment, partial
build handling, wasm-bindgen processing, both complete HTML templates, error
contexts, optional HTTP serving, and both cross-origin isolation headers.

`Host` is the explicit boundary for the missing `std::env`, filesystem and child
process integration. It receives complete command arguments as owned records;
it must not reinterpret them as a shell command. `output` returns the process
exit code and `run` waits for completion. Failures to spawn/read/write must return
errors. `DirectoryEntry.valid_unicode` represents Rust `OsStr::to_str`; entries
whose stem cannot be represented as Unicode are skipped. The caller supplies a
host; this port does not pretend that unavailable commands or native services ran.

Names and paths are borrowed during inspection. Commands, file contents and the
final `BuildReport` transfer ownership. Explicit clones retain example names
needed for subsequent processing. A consuming `into_succeeded` method exposes
the resulting owned names. Tests exercise partial success, failure propagation,
ordering, server configuration and independent HTML results through a fake host.

The module compiles independently. Actual Cargo/wasm-bindgen execution and a
live HTTP server require a host adapter and the external programs.
