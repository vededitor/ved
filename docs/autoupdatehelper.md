# Windows auto-update helper

Translated rank 716, `crates/auto_update_helper/src/updater.rs`, pinned to
`1ee5d079e0c70319134f3579db345be210b808bb`.

The port implements all five job constructors, both forward and reverse operations,
the exact 22 production jobs, Restart Manager sequencing with unconditional session
cleanup, retry classification and 50 ms backoff, the original truncated-seconds
timeout, rollback order and failure reporting, progress notification propagation,
and launch argument preservation. The two Rust `p` helpers share one V path adapter;
the `cfg(test)` job fixture is replaced by the injectable `perform_jobs` test seam.

`Job` owns its closure environment as a tagged value. Its constructors take owned
strings, materializing Rust's static path captures without retaining a stack borrow.
`apply` and `rollback` borrow the job and application path. `LaunchCommand` owns
independent program/argument storage, while the caller's argument array stays borrowed.
`defer` translates the Restart Manager scope guard and executes on success and errors.

`UpdateHost` is the typed boundary for filesystem, clock, and native window/process
services. `SystemHost` implements filesystem and time operations. Windows Restart
Manager calls, the sibling `windows_impl.WM_JOB_UPDATED` notification, and detached
process spawning are explicit placeholders, so the standalone port compiles on the
build host; native integration still requires an implementation of those methods.
No native Windows operation was claimed as exercised on Linux.

Behavior tests cover complete job count/order, success, reverse rollback, retry
timeout, immediate progress-notification failure, conditional moves, UTF-16 surrogate
encoding, and Restart Manager resource cleanup. Ownership fixtures include valid
borrowed command construction and rejected reuse of moved jobs and commands.
