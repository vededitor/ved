# SSH kernel boundaries

The rank 846 port implements all ten production functions and preserves all five
comments from [the pinned SSH kernel backend](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/repl/src/kernels/ssh_kernel.rs).
The V module owns request construction, startup sequencing, connection-document
rewriting, tunnel polling, socket retries, state access, and shutdown behavior.
Typed host operations connect those algorithms to the missing application and
native services.

## Host contracts

| Boundary | Responsibility |
| --- | --- |
| Project and RPC | Resolve the regular client, optional remote client, remote protocol client, and optional project ID; start and await `SpawnKernel` and `KillKernel` requests. Each pending request returns an owned native lease. |
| SSH command and process | Build the remote client's forwarding command; apply its complete program, argument list, and environment; spawn the child; return owned process and optional stdout/stderr handles. `kill_tunnel` performs explicit process termination. |
| Loopback networking | Bind an ephemeral `127.0.0.1` listener, report its port, and return a separately owned probe connection when a shell-port connection succeeds. The port releases each listener immediately after reading its address. |
| Executor and timers | Retain a scheduled `KernelTask` or `ShutdownTask`, execute its consuming `wait`, and implement the requested millisecond delays on the application executor. Scheduler-token release cancels pending work. |
| Detached readers | Retain and schedule both `StreamTask` values independently. `read_line` distinguishes a line, EOF, and a read error. The port logs stderr at warning level and stdout at debug level, stopping on EOF or error. |
| Files and Jupyter | Join the native temporary directory, write the pretty connection JSON, decode the full Jupyter connection schema, generate a UUID v4 session ID, derive its peer identity, create the four socket roles, and start the sibling kernel-message tasks. |

Native leases carry a resource identifier and a required release callback. The
adapter must give that identifier a stable meaning until its lease is released,
and report native failures through the operation's result. Release follows the
native resource's close/drop semantics. Remote kernel termination is the
separate `KillKernel` RPC exposed by `force_shutdown`.

## Launch, tunnel, and error order

1. `new_kernel` captures the specification, original working directory, project,
   session, clients, and project ID in an owned pending task. Executing it sends
   `SpawnKernel` through the remote protocol client when one exists, otherwise
   through the regular client. An absent project ID uses the source's remote
   server project ID, zero. Empty argv produces an empty command and argument list.
2. Parse the returned connection JSON before acquiring any local listener.
   Allocate and release five ephemeral listeners, then extract shell, IOPub,
   stdin, control, and heartbeat remote ports in that order. Missing or invalid
   port fields fail here. The missing-remote-client error occurs after these
   steps, preserving the source's ordering.
3. Build five loopback forwards, spawn the tunnel, and detach stderr and stdout
   readers. Command construction failures propagate directly; process-spawn
   errors receive the `failed to spawn ssh tunnel` context.
4. Probe the local shell port up to 100 times. Failed attempts log every tenth
   iteration, beginning with attempt one, and wait 100 milliseconds except after
   the final failure. A successful connection is released and followed by a
   2,000-millisecond settling delay. Exhaustion returns the source's tunnel error.
5. Clone the connection document, replace its five ports and IP, write
   `zed_ssh_kernel_<kernel_id>.json` under the native temporary directory, decode
   the Jupyter connection schema, and create a new session ID.
6. Create IOPub with an initial attempt and five retries separated by 200, 400,
   800, 1,600, and 3,200 milliseconds. Exhaustion includes the source's ipykernel
   installation hint. Derive the peer identity, then create shell, control, and
   stdin sockets in order. Shell receives a cloned identity; stdin consumes the
   original. Each of these three creation errors receives its source-specific
   context. Transfer all four socket owners and a session owner into
   `start_kernel_tasks`, then return an idle kernel.

`force_shutdown` returns a pending task that owns the cloned kernel identifier,
project ID, and RPC client. It sends and awaits `KillKernel` when executed.
`kill` invokes the tunnel process operation and logs an error if it fails.

## Paths and JSON numbers

The kernel retains the original native working-directory bytes. Only the spawn
RPC payload passes through `utilpaths.lossy`, matching the source's
`PathBuf::to_string_lossy()` conversion. Invalid UTF-8 and a truncated multibyte
sequence therefore produce replacement characters in the request without
changing the stored path or its borrowed accessor.

The pinned dependency is serde_json 1.0.154 without `arbitrary_precision`.
The connection decoder checks every numeric token for finite f64 range before
accepting the document, including tokens in nested unknown fields. Thus
`1e400` and `-1e400` fail before listener allocation. Exact unsigned integer
tokens, including `18446744073709551615`, remain intact. Finite values outside
u64, negative values, and decimal/exponent forms remain valid JSON but cannot
provide a port. Port extraction accepts only an unsigned integer token within
u64 and then applies the source's truncating u16 cast. These rules follow
[the pinned decoder](https://github.com/serde-rs/json/blob/v1.0.154/src/de.rs)
and [its `Number::as_u64` implementation](https://github.com/serde-rs/json/blob/v1.0.154/src/number.rs).
Pretty output retains original numeric token spelling and uses V's JSON
formatting; the contract concerns numeric range and port eligibility rather
than byte-for-byte serde serialization. Unknown fields remain in the rewritten
document.

## Ownership and cleanup

`KernelTask`, `ShutdownTask`, `TunnelProcess`, and detached stream tasks are
consuming owners. Shared project, session, client, and sender handles use
`sync.arc`. Pending tasks retain strong handles across their waits; dropping a
task before execution releases its captures and cancellation token. Production
captures use strong ownership. Weak handles in the behavior tests observe that
the final strong-owner release makes an upgrade fail; they do not keep a native
resource alive or stand in for an owner across an await.

Explicit owning slots retain the process and each acquired socket through every
fallible startup step. Error exits release remaining owners, and successful
handoff removes them from those slots. Request and listener leases also have
explicit cleanup. The completed kernel retains the process and project; sender
accessors return independent shared owners. A detached reader owns its pipe
until completion or cancellation. A pending shutdown task can outlive the
kernel because it retains its own client and identifier.

Directory and execution-state accessors use named borrowed lifetimes. The
optional kernel-info accessor returns an owned immutable snapshot to avoid an
unchecked optional-reference escape in the current compiler. State and reply
setters consume replacements. Ownership of the temporary connection-file path
has the source's path-value behavior; it does not delete the file on drop.

## Integration limits and checks

The host must supply the real GPUI executor, RPC transport, SSH process handling,
native paths and files, socket operations, and Jupyter/ZeroMQ libraries. The
pending-task API exposes consuming execution and cancellation ownership; it
does not itself install an application event loop. Execution-state variants and
kernel-info replies retain complete opaque protocol payloads because this
backend only stores and retrieves them. Schema interpretation and live message
transport belong to the sibling adapters.

The eleven behavior groups use a deterministic host to check routing, retry
limits, failure ordering, invalid-path conversion, numeric overflow, exact
port extraction, detached logging, native release counts, shared sender
lifetimes, pending cancellation, and shutdown after kernel destruction. Normal
and sanitizer builds run these cases; separate imported fixtures provide
positive and negative ownership controls. Live
SSH servers, operating-system process behavior, and ZeroMQ sessions require
integration coverage when those host adapters are connected.
