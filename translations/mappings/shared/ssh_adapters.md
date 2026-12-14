# SSH transport translation

`remotessh` translates rank **89**, `crates/remote/src/transport/ssh.rs`, from
Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. Production lines
**1–2,332** contain **75 function bodies, 108 comments, 115 macro sites,
17 closures, two derives and three separate async blocks**. The trailing
inline test module at lines 2,333–3,400 is excluded from the translation.
The source and this port are **GPL-3.0-or-later**.

The port implements the host/option/parser decisions, argument construction,
POSIX and Windows environment probes, ControlMaster reuse, authentication
race, process ownership, server installation/download/upload/extraction,
proxy startup and RPC task lifetime. It preserves the source comments in an
exact indexed ledger and adapts them beside their V implementations. The
source inventory, translation map and comment-preservation records identify
every production source entry and the V functions that implement it.

## Files

| File | Responsibility |
| --- | --- |
| `types.v` | Owned records, lifetime-bearing hostname views, typed native contracts, reference-counted host context and native resource owners |
| `options.v` | Host conversions, SFTP quoting, port-forward parsing, SSH option parsing, identity and destination formatting |
| `commands.v` | Shell command construction, working-directory handling, stdio encoding boundary, port forwarding and SCP/SFTP templates |
| `environment.v` | Exact probe scripts, NUL-field parsing, POSIX retry and Windows fallback decisions, command/stdin error precedence |
| `process.v` | Master-process startup, exclusive stdout readers, biased authentication race, ControlMaster discovery, kill/accessors |
| `connection.v` | Constructor sequencing, resource adoption, environment discovery and proxy task startup |
| `install.v` | Version checks, development builds, direct/local download choice, curl/wget fallback, upload and extraction |
| `derives.v` | Default and semantic equality, plus typed Serde/Formatter/Hasher runtime contracts |
| `placeholders.v` | Explicit unlinked sibling/native operations; no live command or network operation runs here |

## Ownership and API adaptation

Build with the **unmodified V `-ownership` compiler**. Rust borrowed strings,
slices, maps and shared receivers become V `&` loans. Destructive process
readers use `mut MasterProcess`; the `ssh_options` result borrows the same
caller-backed mutable `CommandTemplate`. Consuming constructors, options,
command requests, stdio commands, RPC channels and task inputs take values.
`IClone` makes independent copies of data records. Scalars and enums remain
copyable.

`SshConnectionHost.to_cow()` returns a direct named-lifetime reference,
`&'a SshConnectionHost`. Hostnames borrow their stored spelling and case.
Rust stores an IP address numerically and formats its owned Cow text at this
call; the V host already owns canonical IP text, so this representation
defers the independent string allocation until `into_owned()`. That method
clones the viewed text. `source_was_borrowed()` reports the original Rust
variant, preserving hostname-versus-IP metadata. The external IP parser must
follow Rust `IpAddr` parsing and canonical formatting.

The pinned compiler rejects a local view escaping, but does not prevent
moving its owner when a borrowed reference is hidden inside a returned
owning aggregate. The direct reference representation enforces both checks:
the live-view move fixture and local-view escape fixture must fail at their
intended operations. No unsafe alias cast is used. The loan retains its
lexical scope, so a caller should end the view's scope before moving its host.

`Host` uses `sync.arc.Arc`; cloning it retains the same native/delegate context.
`Resource`, `MasterProcess`, `RpcChannels` and `ProxyTask` are explicitly owned,
with guarded `Drop` methods. Processes, temp directories, askpass sessions,
password proxies, mutex slots and RPC tasks release exactly once. The native
mutex slot models `Mutex<Option<MasterProcess>>`: taking the child removes it
atomically, and a reused external ControlMaster has no owned child to kill.
The independent `sync.arc.Atomic[bool]` killed flag is set even for a reused
session. V's atomic ordering is at least as strong as the source's
release/acquire operations.

`SshSocket` and `SshRemoteConnection` use inferred aggregate destruction, so
owning strings, arrays, maps and optional proxy owners are also released.
The socket precedes the master slot, and the temp directory is last, retaining
all paths while child/proxy cleanup runs. `HostCore` owns its interface in a
one-element array and explicitly frees that array after `release_context`;
this runs the dynamic implementation's destructor and frees the boxed value.
Calling `.free()` directly on a struct/interface is not a substitute for that
cleanup in the pinned compiler.

### Pinned compiler method-cleanup limitation

Validation uses V commit `58cece9a8099580f3df35101b5d5208a4a884497`.
A native regression found that this compiler omits automatic parameter/local
cleanup in a method defined in an imported module. The equivalent free
function emits the expected cleanup. In the original port shape,
`start_proxy` returning before RPC startup failed to close its consumed
channels; the added native release-counter check caught that failure.

The source-only adaptation is a thin public method that immediately forwards
receiver loans and owned arguments to a private free function. All local
logic, early errors and resource scopes live in that free function. The
40 affected method implementations are recorded in
`ssh_method_cleanup_adaptations.json`; source maps include both the public
entrypoint and the actual implementation. No ownership checks are disabled,
no compiler code is changed, and the native cleanup regression remains in the
behavior suite. Native adapter implementations supplied by other V modules
must likewise keep owning control flow in free functions until the compiler
limitation is fixed. See also `ranks_89_97_ownership_cleanup.md`.

The same compiler also destroys an owning local used as the terminal value
of an `if` expression after copying that local into the expression result.
The Windows constructor regression reproduced the resulting socket/proxy
use-after-free under AddressSanitizer. `move_socket(next_socket)` makes that
boundary an explicit by-value transfer; the helper immediately returns its
owner. Both the complete Windows-construction teardown and authentication
failure paths are exercised with native resource counters. There are no
manual lifetime extensions or suppressed ownership diagnostics.

## Native and sibling integration contracts

`NativeApi` is the boundary for services absent from this translated file.
`UnlinkedApi` compiles and explicitly errors or panics when such a service is
requested. It does not return success for a missing filesystem, process,
password or transport operation. The test fixture supplies deterministic
responses and performs no actual SSH, SCP, SFTP or network work.

| Boundary | Required behavior |
| --- | --- |
| `parse_ip`, shell/path helpers, platform/version/home parsers, remote-command encoding | Implement the corresponding pinned sibling APIs. Shell quoting is shell-specific, and `quote_program` must preserve command prefixes. Remote paths must preserve the source path-style rules. Command encoding must retain the upstream remote protocol. |
| `execute` | Own the spawned child for the operation; concurrently drain stdout/stderr while writing and flushing optional stdin; always close stdin, including on write errors. Return the process output plus a separate write error, preserving the caller's output/status-before-write-error ordering. With `optional_stdin`, SFTP skips the write if stdin is absent. Propagate spawn/read/output failures as `!` errors. Honor `kill_on_drop` and cancellation. |
| `spawn_process` / process operations | Return one unique child token. `release_process` releases it, killing it when the command requested kill-on-drop. `take_stdout` transfers the captured reader to the read operation exactly once; `poll_stdout` reports pending/bytes/EOF and `wait_readiness` suspends the native worker/executor. |
| `create_askpass`, `poll_askpass` | Retain the delegate and forward password prompts with cancellation. Enforce the 17-second timeout only while no prompt has opened, matching `AskPassSession::run`. The translated race checks askpass before stdout readiness, preserving `select_biased` priority. |
| `create_password_proxy` | Consume the encrypted-password value, retain it in the password callback, and clone it for each request. Return one owned proxy token plus script/socket paths. No decrypted password is stored in V command options or process arguments. |
| Master slot | `create_master_slot` adopts the unique child token. `take_master` is an atomic take under the native mutex. Releasing a nonempty slot releases its child; releasing an empty slot does not affect an external ControlMaster. |
| Delegate/release services | Supply status/logging, app release names and paths, optional development builds, URLs, local downloads, metadata and monotonic time. `Release` supplies the immutable app channel/version/build-mode/PID snapshot. |
| RPC | `start_rpc` consumes the full `MasterProcess` owner and `RpcChannels` on **both success and error**. The process keeps its own Host/backend/context; it never borrows the channels' backend to release its native handle. On success the returned task owns process and queues; on error each owner releases through its own Host. An adapter may call the public `MasterProcess.take_native()` or `RpcChannels.take_ids()` only when its task actually adopts the corresponding native ownership, including the correct provider/context. Retaining the complete V owners is also supported. Dropping the task cancels/kills the child and releases queues; `wait_rpc` returns its exit code. |

Native executor scheduling remains an integration boundary. The translated
connection, upload and probe entrypoints execute the original ordered await
steps through the adapter and may run on the host's executor/worker. Pending
process reads explicitly wait for readiness; the authentication race is
implemented in V. Native methods must return cancellation errors so lexical
owners unwind. The proxy exposes an owned task that can be waited or dropped.
This module does not yet connect a live Zed GPUI executor or SSH process stack.

## Derived behavior and representation

`IClone` supplies deep data clones; `default_host` and `default_options` expose
the original default values. The concrete `equals` methods compare the active
host variant and option presence, ignoring inactive payload storage in the
explicit `Text`, `Texts`, `Port` and `Forwards` records. Call those methods for
Rust `PartialEq`/`Eq` semantics. `Some("")` differs from `None`, and `Some([])`
differs from `None`.

The missing `serde`, formatter and caller-selected hasher runtimes are typed
`DerivedApi` contracts. The host enum is externally tagged as
`{"Hostname":"value"}` or `{"IpAddr":"canonical IP"}` for a human-readable
serializer. Options preserve the nine source fields: `host`, `username`,
`port`, `password`, `args`, `port_forwards`, `connection_timeout`, `nickname`
and `upload_binary_over_ssh`. Absent options serialize as null; deserialization
must retain the original missing/duplicate-field behavior and validate the
u16 ranges. Hash adapters feed the original variant/field order and active
option payloads into the selected Rust-compatible hasher. Debug adapters
preserve Rust enum/struct formatting. V's implicit struct JSON/debug/hash
representation is not silently substituted.

## Preserved source decisions

- `-l` receives the username verbatim; `--` precedes the hostname. All identity
  arguments follow SSH options. SCP/SFTP exclude `-X`/`-Y`, pass their port
  as `-P`, and protect destinations with `--`.
- The command parser intentionally retains the pinned `-L` fallthrough: it
  parses the forward and then rejects that argument as unsupported. `-F` is
  accepted despite the contradictory source comment. Invalid/missing `-p`
  values become absent; the last `@` separates username from host.
- POSIX working directories beginning with `~/` expand only `$HOME` and quote
  the remainder. Windows commands use UTF-16LE/base64, omit environment
  assignments because of OpenSSH's 8K limit, and add outer quotes only for PTY.
- POSIX environment probing retries with the script as an argument only after
  a parse failure, not a process failure. Windows falls back to `cmd.exe`
  only when PowerShell execution fails; successful malformed output is an
  error. OS-version failures are best effort. Parser error ordering matches
  the original sequential field extraction.
- SFTP falls back to SCP only when unavailable or when a completed SFTP
  process exits nonzero. Spawn/write/output errors propagate. File-upload
  batch paths escape quotes/backslashes; the directory-upload batch retains
  the original raw quoted paths. The source's `STFP/SCP` file error spelling
  is preserved.
- Curl falls back to wget only when `which curl` fails. A present curl/wget
  that fails the transfer returns its original error. Directory-creation
  errors are ignored only on Windows. Development builds, existing-binary
  short circuits, nightly version selection and download/upload/extraction
  failure ordering remain explicit V branches.

## Validation

Run:

```sh
V_COMPILER=/path/to/v_ownership scripts/build_ranks_89_97.sh remotessh
V_COMPILER=/path/to/v_ownership scripts/test_ssh.sh
V_COMPILER=/path/to/v_ownership python3 scripts/check_ssh_ownership.py
V_COMPILER=/path/to/v_ownership scripts/sanitize_ranks_89_97.sh remotessh
python3 scripts/audit_ranks_89_97.py /path/to/pinned/zed --module remotessh
```

The shared-library build compiles and links every production declaration
using actual ownership mode and `-no-skip-unused`. Behavioral checks exercise
parser quirks, quoting, encoded commands, environment retry/error ordering,
upload/download fallback, cancellation, full reused/Windows construction,
proxy lifetime, failures with distinct process/channel contexts, shared-host
final destruction and native cleanup counters.
Negative fixtures demand the
specific move/lifetime diagnostics at the intended source line; the positive
control compiles and runs. AddressSanitizer checks invalid accesses/frees;
standard-library allocations under `-gc none` are outside its leak-check scope.
These checks do not claim a live SSH connection or a fully integrated editor.
