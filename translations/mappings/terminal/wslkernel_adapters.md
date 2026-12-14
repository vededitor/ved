# WSL kernel translation adapters

The complete local production behavior of `crates/repl/src/kernels/wsl_kernel.rs`
is in `wslkernel`. All 15 functions are mapped in the translation inventory;
all original comments are preserved in `source_comments.v`.

`Host` is a required typed boundary for the missing GPUI background executor,
`util::command`, WSL executable, Jupyter ZeroMQ clients, peer identities, runtime
paths and UUID generation. It must implement real services; the module has no
success-returning production mock. `new_kernel` transfers owned inputs into a
`StartTask` corresponding to the upstream `window.spawn` future. Its `run`
method contains the complete startup body. `spawn_stream` and `spawn_status`
receive owned future bodies; a host schedules them asynchronously.
`join_discovery` must schedule all owned `DiscoveryTask`s concurrently, join
all of them, and flatten in submitted task order. Tests inject a deterministic
scheduler. The host reserves and releases an ephemeral listener for each
`reserve_ephemeral_port` call, preserving the source's acknowledged port race.
The host's `timer` represents the awaited two-second executor timer.

The already translated `nativekernel` module supplies shared filesystem,
connection-info, Jupyter message sender, socket, session and protocol types.
`Filesystem` is borrowed through an explicit `sync.arc.Arc` as Rust's `Arc<dyn
Fs>` is. Process and stream resources have unique owned interface containers
and explicit Drop. The status task holds an Arc of the process; its retained
guard cancels it when removed. The process host must honor cancellation in
`wait_status` and kill/reap on final close. Request and stdin senders are
explicitly cloned Arcs. Working-directory, state and optional-info references
have named lifetimes tied to the running kernel. Killing closes only the
request sender, matching WSL source behavior. Drop uses `FileCleanup` for the
source's native `std::fs::remove_file`, independently of the injected `Fs`.
Partially established sockets are guarded until ownership transfers to the
sibling task launcher; a scoped process owner is released on every early
startup return. The Rust custom destructor and automatic field cleanup are represented
explicitly, with an idempotent guard against a duplicate explicit Drop call.

`build_python_exec_shell_script` is a typed missing sibling-function callback.
The local decisions, argument selection, environment exports, working-directory
prefix and shell quoting that feed it are translated. The resolver is used for
all non-absolute executables, including non-Python names, as in the source.
The POSIX quoting implementation preserves shell argument semantics, including
empty strings, embedded apostrophes and NUL rejection. Command diagnostics
retain status and both output streams, with formatting adapted to the V host
record. The Debug representation exposes the process ID supplied by the
process boundary instead of Rust's external Child Debug formatter.

Discovery locally implements the permissive serde structures, optional fields,
metadata values, filtering, logging and failure isolation. JSON metadata owns
encoded JSON strings to avoid borrowing parser storage. UTF-8 and UTF-16LE
lossy decoders are local, including surrogate replacement, discarded odd
UTF-16 bytes and the source's exact `stdout[1] == 0` heuristic; BOM detection
is not silently added. Unknown JSON fields are accepted. The test suite covers
command construction, UTF handling, optional schema fields, independent
distro failures, startup, process diagnostics, state, notification,
cancellation, stream draining and resource release order.
