# SSH kernel backend

Port of `crates/repl/src/kernels/ssh_kernel.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` (selection rank 846). The module
contains the startup sequence, connection-document transformation, tunnel and
IOPub retry policies, stream logging, state accessors, and shutdown sequence.
`source_comments.v` preserves every production comment with its Rust line, and
`docs/replsshkernel_translation.json` maps every Rust function to its V body.

## Ownership

`new_kernel` consumes the specification, working directory, project handle, and
session handle into a pending `KernelTask`. The task retains the client and
optional remote client. Calling `wait` consumes the task and executes its body;
dropping it before execution releases those captures and its scheduler token.
The host's blocking/await adapters must keep the supplied request and its owner
alive for the duration of the call. `NativeLease` releases a native resource
exactly once through its callback; `sync.arc` preserves the source's shared
entity/client/sender ownership. Detached `StreamTask` values own their extracted
pipe handles until EOF, read error, or cancellation.

The returned kernel owns the tunnel, shared request and stdin senders, project,
and connection-file path. Path ownership does not delete the file, matching the
source's `PathBuf` field. Directory bytes are retained unchanged in the kernel;
the spawn RPC uses the shared `utilpaths.lossy` conversion required by Rust's
`PathBuf::to_string_lossy`. Sender accessors clone their shared handles. Directory
and execution-state accessors use named borrowed lifetimes; the optional kernel
reply accessor returns an independent immutable snapshot because the current V
compiler does not enforce every optional-reference escape reliably. Setters
move their replacement values. A pending shutdown task retains its RPC client
and cloned kernel identifier after the kernel is destroyed.

## Missing sibling and native adapters

The host generic is an explicit boundary for GPUI tasks, project/client lookup,
RPC transport, process and network I/O, timers, UUID generation, Jupyter schema
decoding, ZeroMQ socket creation, and the sibling `start_kernel_tasks` function.
It supplies these operations:

| Area | Required operations |
| --- | --- |
| Project and tasks | `project_client`, `project_remote_client`, `project_remote_id`, `new_kernel_task`, `new_shutdown_task`, `remote_proto_client` |
| RPC | `start_spawn_kernel`, `await_spawn_kernel`, `start_kill_kernel`, `await_kill_kernel` |
| Tunnel | `bind_loopback_ephemeral`, `listener_port`, `build_forward_ports_command`, `spawn_tunnel`, `connect_loopback`, `kill_tunnel` |
| Detached pipe readers | `spawn_log_task`, `read_line` |
| Environment | `delay_milliseconds`, `temp_dir_join`, `write_connection_file`, `new_session_id` |
| Jupyter | `parse_jupyter_connection_info`, `create_iopub`, `peer_identity_for_session`, `create_shell`, `create_control`, `create_stdin`, `start_kernel_tasks` |
| Logs | `info`, `warn`, `debug`, `log_error` |

The production port decides command routing, forwarding addresses and ports,
request contents, retry counts/delays, order of socket construction, identity
cloning, and error context. The adapter performs the native operation and
returns its result. `new_session_id` must return a new UUID v4 string.
`spawn_tunnel` applies the command's full argument and environment collections
and returns owned optional stdout/stderr handles. `spawn_log_task` must schedule
and retain the supplied task independently. Scheduler tokens cancel pending
work on release. An application executor can transfer a task to its executor
and invoke its consuming `wait` method there.

Execution-state variants and kernel-info replies use complete opaque protocol
payloads because this backend only stores and retrieves them. Connection JSON
uses a recursive value model that preserves unknown fields and raw numeric
tokens, including unsigned 64-bit values. Port extraction follows
`serde_json::Value::as_u64()` and the source's truncating `as u16` cast.
Every numeric token is checked for finite f64 range before the document is
accepted. A nonfinite overflow in an unknown field therefore fails before
allocating any local port, while finite numbers outside u64 remain valid JSON
and remain ineligible as ports.

## Validation

The behavior suite checks pending-task cancellation, startup routing and field
preservation, listener/process/socket cleanup on every failing setup stage,
the 100-attempt tunnel policy, six total IOPub attempts with exponential delay,
detached logging, sender lifetime, mutable state, and shutdown after kernel
destruction. Imported positive and negative ownership fixtures exercise the
public pending-task constructor and verify rejection of a moved specification.
All compilation uses the current unmodified compiler with `-ownership` and
`-no-skip-unused`; the batch gate also runs AddressSanitizer and
UndefinedBehaviorSanitizer.
