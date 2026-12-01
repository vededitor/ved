# Open-listener translation and native contracts

Rank 94 is `crates/zed/src/zed/open_listener.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The complete Rust file has 3,319 lines;
production lines 1–1,163 contain 25 function bodies, 43 comments, 36 macro sites,
52 closures, three derive sites, and two separate async blocks. The inline Rust
test module is excluded. All production comments are retained verbatim in
`openlistener/source_comments.v`; implementation files also keep the relevant
format, path, wait, and window-selection rationale beside the translated logic.
The source and crate license identities are recorded in `open_listener_upstream.json`.

## Executable source-local behavior

`parse.v` implements ordered URL dispatch; last-kind-wins behavior; WSL user
validation; file decoding; prompt, settings, schema, extension, skill, Git clone
and commit request construction; and single-connection SSH checks. The SSH URL
fallback preserves SCP `:~/` and `:/` normalization, IPv6 authority handling,
last-`@` user splitting, and decode-then-encode user/password normalization.
Rust URL/host parsing, RemoteSettings, skill decoding, native path conversion,
ExternalSourcePrompt validation and Zed-link parsing are genuine dependency
boundaries. They have explicit typed callbacks, rather than permissive
approximations. The imported skill prefix was checked against the pinned
`crates/agent_skills/agent_skills.rs`: it is exactly `zed://skill`.

Form parsing executes locally and preserves first matching query parameter,
empty-first-value rejection, `+` handling, one decoding pass, invalid percent
escapes, and replacement of malformed UTF-8. File and SSH percent decoding is
strict about UTF-8, matching `urlencoding::decode`. Kind diagnostics preserve the
source's `CliConnection(..)` hiding and skill content-length-only output.
V record diagnostics use V's field/collection notation for derived Debug values.

`cli.v` handles one initial request, URL dispatch/exit codes, default-behavior
resolution, activation, workspace opening, the exceptional SetOpenBehavior case,
and debug inspection without activation. `workspaces.v` implements all source
branches for interactive first-use behavior, application versus CLI default
settings, reuse/add matching, onboarding, restoration, remote launch, CLI cwd
inclusion, item errors, directory/window waits, and disconnect pings. The
currently unreachable Remote grouping arm remains executable as
`open_remote_group`.

`paths.v` preserves sequential path derivation, original-existing-file precedence,
Windows colon handling, best-effort canonicalization, multi-diff aggregation,
two-future canonicalization starts before joins, old/new error ordering,
saturating one-based navigation coordinates, optional update failures, source
zip-length error context and successful-item-only navigation.

## Ownership and scheduling

The module requires actual `v -ownership`. Requests, strings, vectors, maps and
tagged payloads are owned. Read helpers use borrowed parameters; mutating helpers
use `mut`; only independently retained values are cloned. `OpenRequest` and
`CliConnection` are deliberately not cloneable because a CLI receiver is unique.
`Host.dispatch_open` consumes both the parsed request and a cloned AppState/native
service owner, allowing the external Zed dispatcher to retain a unique receiver
without violating a borrowed callback's lifetime.

`Native` uses a real `sync.arc.Arc[NativeCore]`; `WeakNative` uses the same
allocation's actual weak reference. Clones preserve identity. The final release
callback runs once, before native parent service owners are released. Returned
handles acquire their Host service parent in the existing control block, so
their weak identities do not change. Parent references must be acyclic. Native
window handles represent Zed's weak `WindowHandle` capability, not a strong
entity owner; they must not prevent native window closure. `workspace_weak`
returns the workspace's existing entity control block, whose short strong clone
is dropped before a diff loop retains only its weak reference.

The listener is an unbounded owned message queue with Arc-backed storage,
counted sender clones, a unique Drop receiver and a bounded wake channel. Queue
operations use shared locks; messages are moved into and out of queue storage.
The array-backed queue currently has linear removal cost in the queued length.
Receiver destruction closes and drains the queue, and last-sender destruction
wakes a waiting receiver. Receiving requires an exclusive `mut Receiver` borrow,
matching Rust StreamExt::next's mutable receiver; immutable aliases cannot consume
messages concurrently. Datagram and IPC forwarding workers move owned Host,
socket/receiver and sender captures into V threads. The IPC handshake creates
both native channels before handing their opposite endpoints to the CLI.

The portable component represents awaited external calls as **blocking native
completion calls**, rather than a replacement GPUI executor. Run top-level CLI
handlers on an executor worker. An integrating Host must marshal App updates
onto the GUI thread and keep that thread processing events while the worker
waits. A pending native result must never be returned as successful completion.
Parallel directory probes and diff canonicalization have explicit start/join
operations. The complete window/workspace/project visibility scan, and the
active-local-window comparison, each acquire an owned `begin_app_update` guard.
Every read in that sequence receives the same guard and must use its coherent
foreground snapshot, without interleaved state updates. Dropping the guard ends
the snapshot/transaction before filesystem futures are started. The guard is
also released on early success and errors; fixtures verify its presence at the
reads and its release before directory work. Missing Host callbacks return errors. No stub opens files, creates
windows, persists settings, sends IPC messages or claims successful completion.

Wait subscriptions and oneshot receiver owners remain alive throughout the
release-versus-timer loop. Opened item owners are consumed and dropped after
their subscriptions are installed, before waiting, so they cannot keep the
target items alive. The native join returns on all releases or any canceled
receiver; it wins over a simultaneously ready timer. A failed Ping ends the
wait and releases subscriptions. Every new timer interval is 1,000 ms.

## Host request/reply contracts

`Host.request(service_id, &HostRequest)` borrows inputs only for the call. A native
operation that stores a capture must take its own clone. Replies own all returned
records. Scalar flags are operation-specific; an ordinary successful call never
means "still pending". Unexpected missing handles are rejected.

| Operations | Contract |
| --- | --- |
| `parse_url`, `valid_url_host` | Pinned Rust `url` crate parse/Host validation. URL reply preserves host kind's display (IPv6 without brackets for connection options), serialized URL, encoded username/password, optional port and encoded path. An error from initial URL parsing selects the local SCP fallback. |
| `connection_options`, `fill_remote_options` | Native RemoteSettings construction/fill. `RemoteConnection.settings` is a canonical ordered encoding of every additional field relevant to Rust equality; no option may be omitted. Local code overlays the decoded URL password and compares the entire connection. |
| `parse_zed_link` | `tag`: 0 absent, 1 channel, 2 channel notes; `channel_id` and optional `heading`. |
| `external_prompt`, `decode_skill`, `url_path_to_path` | Pinned sibling functions. Prompt uses `available` plus owned text; skill/path use owned text. Prompt validation can return absent for empty/invalid input. |
| `parse_path_position`, `path_file_name` | Pinned PathWithPosition parser and platform `Path::file_name().and_then(to_str)`. The latter uses `available` and `text`; local code computes missing-or-contains-colon. |
| `is_file`, `is_directory`, `canonicalize` | Native Fs predicates or canonicalization. Predicate replies use `boolean`; canonicalization owns `text` and may fail. |
| `begin_canonicalize`, `finish_canonicalize` | Begin returns one owned future; finish actually awaits it and returns owned text/error. Both diff futures start before either finish. |
| `workspace_open_paths` | Pinned `workspace::open_paths`. Receives path strings and full options; returns one window handle and ordered optional item results. |
| `workspace_weak` | Resolve the window's active workspace and return a clone of its existing native entity owner. Local V code immediately downgrades it and drops that clone. |
| `open_multi_diff`, `open_file_diff` | Native view constructors. `available=false` represents the outer GPUI update failure; otherwise `code!=0` and `text` represents awaited view failure. Success returns one owned item. File diff receives a weak workspace and optional saturated target position. |
| `navigate_positions` | Native recent-project navigation, with the complete optional successful-item sequence and original positions. |
| `begin_app_update`, `all_windows`, `window_workspaces`, `project_visibility` | Begin returns one owned snapshot/transaction guard. The initial single-call all-windows existence snapshot needs no guard; the multi-call visibility scan passes its guard in `all_windows.handles[0]` and `window_workspaces/project_visibility.handles[1]`, with target owner in `[0]`. All reads must observe that same coherent foreground state. V filters MultiWorkspace windows, iterates their workspaces and tests `visibility.available` locally, preserving first success and unreadable-window skipping. Visibility uses the source's `false` flag. |
| `begin_is_directory`, `any_directory` | One owned future per path; the unordered wait returns `boolean` at first true or after all false, canceling remaining probes on early completion. |
| `load_settings`, `save_cli_behavior` | Actual settings-file load or registration of the original settings update. Load failure acts as empty text. V checks the exact configuration substring and persists only a recognized response. |
| `default_open_behavior`, `cli_default_open_behavior` | Application and CLI settings separately. `code=0` means ExistingWindow, `code=1` means NewWindow. |
| `windows_for_location`, `active_window` | Source sibling window iterator in its original order; optional active window. For the `--add` cwd decision, both calls receive the same `begin_app_update` guard in `handles[0]`, and V compares IDs before releasing it. A standalone Reuse iterator call needs no multi-call guard. |
| `restore_workspace`, `first_open_missing`, `onboarding`, `open_new` | Native workspace restoration; first-open KVP predicate (`boolean`, false/error selects normal window); detached onboarding launch; detached empty-window launch with `Editor::new_file`. Options preserve the optional environment. |
| `path_list`, `open_remote` | Native PathList normalization/order and remote-project open. Local code constructs one Local group for this pinned source; the Remote helper fills SSH settings before spawning a worker. |
| `subscribe_window_release`, `subscribe_item_release` | Return `[oneshot_receiver, subscription]`. Failed window update returns its canceled receiver alone. Native callback sends once on target release. These capabilities must not strongly retain the target entity. |
| `wait_release_or_tick` | Biased `try_join_all` versus timer primitive. `boolean=true` on completion/cancellation; false on timer. An empty receiver vector completes immediately. Subscriptions remain retained by V. |
| `send_response`, `activate`, `debug_state_json`, `log_error` | Response sink (including send errors), `activate(true)`, pretty JSON debug snapshot without activation, and logging. |
| `ipc_connect`, `ipc_channel`, `ipc_handshake`, `ipc_receive` | Native IPC primitives. Connect returns handshake sender; channel returns `[sender, receiver]`; handshake receives those endpoints in source order; receive returns `available=false` for disconnect. The owned message is forwarded through the local unbounded queue. |
| `datagram_connect`, `remove_file`, `datagram_bind`, `datagram_receive` | Unix socket primitives, used on Linux/FreeBSD. Probe `code=1` specifically means ConnectionRefused; other connect outcomes do not remove the socket. Unbound creation and bind/removal failures return errors. Receive uses a 1,024-byte buffer and returns UTF-8-lossy text; unavailable/error ends the worker. |

The `Global for OpenListener` marker is represented by the host's registration of
its owning listener. It has no executable Rust body to translate. Native platform
installation must call Unix socket listening only on Linux or FreeBSD.

## Reproduction and limits

```sh
python3 scripts/record_open_listener_translation.py ../upstream/open_listener.rs
V_COMPILER=/path/to/v bash scripts/test_open_listener.sh
V_COMPILER=/path/to/v bash scripts/check_open_listener_ownership.sh
```

The focused new V fixtures exercise pure URL rules, malformed decoding, native
branch ordering, both settings defaults, path suffix precedence, debug no-activate
behavior, interactive prompting, parallel diff starts and ordered failures,
wait pings, shared queue identity and actual ownership rejection/weak expiry.
They are not a live GUI/IPC integration test or a translation of Zed's excluded
inline test module. Compilation results must be taken from the actual validation
record/CI run; the source inventory alone establishes coverage, not equivalence.

The recorded local validation on unchanged V commit
`79cad14ce7e4a03655a83452f41f3b1eb48254f6` passes the module ownership type check,
all ten new V behavior regressions, the standalone example, five intended
move/borrow rejection fixtures, and the positive queue/Arc/Weak ownership control.
See `open_listener_validation.json` and `open_listener_ownership_validation.json`
for exact flags, compiler/binary/source hashes and scope. The tests use `-gc none`
and reject duplicate-free runtime diagnostics. Two ownership-compatible source
rewrites avoid compiler name-collision and conditional-cleanup code-generation
issues; their details are included in the validation record. The compiler was
not changed and ownership checking was not disabled.
