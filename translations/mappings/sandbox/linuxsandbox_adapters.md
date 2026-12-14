# Linux sandbox translation

`linuxsandbox` translates rank 201, `crates/sandbox/src/linux_bubblewrap.rs`,
from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, Git blob
`f3738e9d9a2d34c263d154b956d85ef38b890cfb`. Production lines 1–1222 contain
42 functions, including the `BridgeStream.shutdown` trait declaration, and
269 real comment tokens. The trailing inline Rust tests, lines 1223–1659,
are excluded. The translation manifest maps each production function and
retains each original comment with its source line; `source_comments.v`
contains the complete original comment text, including inline comments.

## Local behavior

Binary lookup preserves the source's first-file search through `PATH`, followed
by its currently absent bundled candidate. It rejects a root-owned setuid
candidate, preserves the distinction between missing and rejected binaries,
and runs the representative probe with null stdin/stdout and captured stderr.
Probe diagnostics use Rust-compatible lossy UTF-8 conversion and Unicode
whitespace trimming.

The V argument builder selects the root bind, creates the `/dev`, `/proc`, and
optional `/tmp` overlays, then adds writable grants at their exact captured
paths. It does not canonicalize them again, substitute an ancestor, or create
missing grants. Protected paths follow writable binds, preserving the
read-only override order. User/IPC/UTS/PID/cgroup namespaces and parent-death
behavior are selected locally. Network isolation, proxy and validation socket
binds, and working-directory arguments retain the original order.

The final invocation always re-executes the launcher, including commands with
no validation socket or bridge. The sentinel fields, bridge port, bounded
validation count, path order, separator, program and arguments are assembled
and parsed in V. Parsing preserves byte-oriented Unix arguments; UTF-8 is
required only where Rust calls `to_str()`. Numeric parsing preserves the
optional leading plus, rejects whitespace and overflow, and enforces the
200-bind limit. A missing writable grant fails before a command is constructed.

The validation sender creates its private directory atomically with mode
`0700`, binds its Unix socket and applies mode `0600`. Its local thread body
serves one accepted connection, sends descriptors only while shutdown is
false, releases the pinned descriptors and listener, then unlinks the socket.
Dropping the sender sets the shared atomic shutdown flag, wakes a blocked
accept with a connection, and removes the socket and private directory.
Failure cleanup preserves the source's ordering; a path value is not treated
as an automatically deleting temporary directory.

The receiving code specifies close-on-exec ancillary descriptors, checks
truncation and control-message errors, retains SCM_RIGHTS order, checks the
exact expected descriptor count, and compares each descriptor's `fstat`
identity with the mounted path's `lstat` identity. A count, stat or identity
failure prevents the command from running. Imported received descriptors
enter V as unique owners, so an error also releases every received descriptor.

Seccomp policy construction remains local V code: socket-family comparisons
use argument zero's low 32 bits; socket and socketpair rules retain their
different allowlists; the six unconditional syscall denials remain present.
Rules are ordered by syscall number, with default allow and matched `EPERM`.
The native adapter only builds/compiles this concrete specification and applies
the resulting BPF program. Unsupported architectures retain the source's
no-filter behavior, including the direct-exec warning.

The bridge binds loopback, starts the named listener thread, builds the filter
before spawning the child and passes an owned `PreExec` hook to that spawn.
Only the child's hook applies the filter; the bridge process retains access
to its Unix proxy socket. Exit-code and signal translation, listener errors,
per-connection threads, stream cloning, bidirectional copying, write-side
shutdown and pump-thread joining all execute locally. Thread names, the
128 KiB bridge stacks, and the 64 KiB pump buffer match the source.

## Ownership representation

| Rust ownership | V representation |
|---|---|
| `OwnedFd`, stream/listener handles and native thread/process handles | Unique `NativeResource` values with concrete, idempotent `Drop` callbacks |
| `BorrowedFd<'a>` | `BorrowedFd['a]`, borrowing a real `NativeResource` through `borrow_fd()` |
| Owned `PathBuf` / `OsString` | Owned, byte-preserving V strings |
| Borrowed paths and argument collections | `&string`, `&[]string`, and explicitly lifetime-bound `ValidationSocket['a]` fields |
| Optional owned strings and bridge payloads | Zero-or-one owning arrays, preserving absent versus present-empty values |
| `Arc<AtomicBool>` | Real `sync.arc.Arc[linuxsandbox.AtomicFlag]` behind `ShutdownFlag`; atomic loads/stores retain sequential consistency |
| Thread closure captures | Consumed `ThreadJob` values containing the exact owned handles, descriptor lists, path, and shutdown clone |
| Imported dependency context retained by threads | Real `sync.arc.Arc[linuxsandbox.NativeBackend]` through `Host` |
| Fallible owned descriptor/program collections | Concrete `FdBatch` and `ProgramBatch` result structs |

All Arc type arguments are module-qualified. The module has no owning V
`shared` fields. The three unique-path counters use atomic `u64` increments;
the upstream atomic operation's stronger ordering does not weaken the Rust
relaxed-counter guarantee.

`NativeReply`, `ThreadJob`, and owned path-text slots have concrete idempotent
destructors. They release their actual stored fields, not copies. This makes
cleanup safe when an explicit lexical defer and an ownership epilogue both
reach a promoted owner on the recorded compiler. Arrays are drained with moves,
and reads of owner arrays use indexed borrows. `ValidationFdSender.Drop`
performs the source shutdown actions once and then releases every owned field.

The optional-string representation avoids treating an unwrapped borrowed
option field as a second string owner. Native handle views retain explicit
apostrophe lifetimes. The test suite proves that the shutdown allocation has
two strong owners while sender and thread coexist, one after the thread exits,
and no upgradeable strong owner after the sender drops.

## Imported native contracts

`NativeBackend.call` receives a borrowed request and optional borrowed native
resource and returns an owned `NativeReply`. It supplies only the operations
imported by the Rust source:

- Environment arguments, `PATH`, target architecture, process ID and temporary
  directory; file/metadata/existence queries; recursive directory removal,
  atomic nonrecursive directory creation, chmod and unlink.
- Unix/TCP bind, connect, accept, stream duplication, reads, complete writes and
  shutdown; `sendmsg`/`recvmsg` with the specified ancillary flags; `fstat` and
  non-following `lstat`.
- Synchronous probe output, native exec, child wait, thread join, and construction
  and compilation of the concrete seccomp filter specification.

Architecture replies must use the actual `TargetArch::try_from(ARCH)` result
and native `libc::SYS_*` numbers in `Syscall` order. The family constants are
Linux `AF_UNIX=1`, `AF_INET=2`, `AF_INET6=10`, `AF_NETLINK=16`; the match errno
is Linux `EPERM=1`. A compiled program's resource must retain the complete
native BPF allocation until its final owner drops.

`spawn_thread` consumes the whole `ThreadJob`. On success it retains that job
until execution or cancellation and invokes the local `run_thread_job` body.
On failure it releases the job. Dropping its returned thread-handle resource
detaches that handle; it does not cancel the captured job. Joining the pump
handle waits for its particular job. The accept adapter's `incoming_end`
represents iterator exhaustion and permits deterministic fixtures to stop.

`spawn_command` consumes `PreExec`, preserves its native program until the
forked child's pre-exec call, and invokes `PreExec.apply()` only in that child.
`apply_filter` must satisfy the original allocation-free, async-signal-safe
success-path contract and set no-new-privileges as the imported seccompiler
operation does. The bridge's parent must remain unfiltered. The spawn adapter
releases the hook on every success or failure path.

Each independently owned handle uses a nonzero ownership token even when its
native file descriptor is zero. Its `release` callback closes/releases it
exactly once. A zero token denotes an empty value. SCM_RIGHTS replies contain
new, unique close-on-exec descriptor owners; they cannot alias an existing
owner. Ordinary native reads return at most the requested buffer capacity.

`run_launcher_if_invoked` calls the injected process-exit boundary for an exit
outcome. A real exit adapter must not return, and successful native exec must
replace the process. `ProcessOutcome` exposes the same terminal decision to
in-process fixtures without terminating the test runner. The decision and
every preceding validation/bridge/filter step still execute in V.

Missing required adapters return named dependency errors or panic at an
infallible boundary. They do not fabricate a live sandbox, process, socket or
BPF program. The tests use injected native services and do not claim a live
Bubblewrap, kernel namespace, SCM_RIGHTS transport or seccomp integration test.

## Verification

The manifest records the exact unmodified upstream V revision, commands,
source audit, source hashes, full production build and 13 focused groups run
normally and under AddressSanitizer plus UndefinedBehaviorSanitizer. The groups
cover argument/protocol decisions, UTF-8 and numeric boundaries, discovery and
probe behavior, sender cancellation and setup failures, descriptor identity
and transfer failures, seccomp construction and installation, launcher exit
decisions, child-only filtering, bridge/pump failures, and native lifetimes.

Every fixture checks exactly one release for every created native token and
the backend context. Address and undefined-behavior checks are strict; process
leak scanning is disabled because V standard-library/process allocations are
outside this fixture's native ownership accounting. The final log must also
contain no `double string.free()` diagnostic.
