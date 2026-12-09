# Linux sandbox helper (rank 880)

All eleven source functions and their production comments are translated.
`helper.v` retains namespace setup, ID mapping, loopback initialization, private
and read-only mount ordering, subreaper setup, SIGTERM behavior, command waiting,
descendant cleanup, capability removal, and descriptor attachment ordering.

`NativeHost` supplies explicit typed placeholders for the source's external
`sys`, `protocol`, `net`, `process`, seccomp, libc and process/thread APIs. The
port never silently pretends to isolate a process. A native attachment must
implement every host method and `exit` must terminate the helper. The included
fake host performs no OS isolation, process execution, mounts or signals; it
checks the complete source orchestration in deterministic behavior tests.

`spawn` must synchronously perform the fork/exec handshake and run
`ChildSetup.pre_exec` only inside the single-threaded forked child. As in Rust's
pre-exec closure, the hook owns filter/raw-DNS data and captures raw attach
numbers; their parent `OwnedFd` owners remain live through the native call.
`BorrowedFd` is the typed representation of Rust's child-side unsafe
`borrow_raw`, and the attachment must not retain it past the call. The child
sets its death signal, clears all capability sets, installs seccomp and sends
the listener plus DNS descriptors immediately, before another open can block on
the supervisor. The source's current-directory/environment preparation remains
part of `CommandSpec`, with the environment cleared before the supplied map.

`OwnedFd implements Owned, Drop` closes exactly once. Explicit idempotent
cleanup covers every error path and DNS ownership transfer. The socket factory
consumes the attach owner; its new thread inherits blocked SIGTERM, while the
main thread unblocks SIGTERM even if creation fails. The atomic termination flag
is an explicitly shared owner retained by native signal registration, replacing
the Rust process-global static without borrowing a stack value.

Tests cover the successful end-to-end operation order and descriptor release,
EINTR/unrelated-child waiting, SIGTERM exit status, setup/factory errors,
capability bounding-error tolerance, and mandatory ambient/capset behavior.
Ownership fixtures verify borrowing and reject a reused consumed descriptor.
This validates the helper logic and its native contracts; actual kernel
namespace/seccomp enforcement requires a real NativeHost attachment.
