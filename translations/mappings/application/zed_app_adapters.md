# Zed application native adapter contract

## Scope and source

`zedapp` translates the production portion of `crates/zed/src/zed.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`: 58 function bodies, one external `puts` declaration, and
the action declarations. All source-local production control flow is implemented in V, including
callbacks and asynchronous continuations. Implementations belonging to GPUI, filesystem services,
language registries, panels, and other modules remain explicit native integration placeholders. The
module does not itself provide a working desktop renderer or those services.

See [zed_app_translation_map.json](zed_app_translation_map.json) for the complete mapping,
[zed_app_source_inventory.json](zed_app_source_inventory.json) for source coverage, and
[zed_app_comment_preservation.json](zed_app_comment_preservation.json) for preserved comments.
Inline Rust tests are excluded.

## Requests, effects, and typed results

[host.v](../zedapp/host.v) defines the integration boundary. `HostRequest` owns its strings, bytes,
argument arrays, identity arrays, and data/flag maps. `operation` selects the external operation;
named identity fields identify its subjects, and additional inputs belong to the operation's
specific contract.

`cx.request(request)` assigns a request ID, appends to `host.requests`, and marks the request
pending. It does not manufacture a result. The adapter must call `cx.host.complete(id, value)!` or
`cx.host.fail(id, message)!` after the real operation completes. Unknown IDs and duplicate
completions are rejected.

`cx.emit(effect)` appends a command to `host.effects` for source operations that do not expose an
awaited result. Queuing an effect is not proof that the native side has executed it. The embedding
must execute supported effects and report unsupported operations as integration errors; it must not
silently claim success.

The consuming continuation is authoritative for each result and optional field:

| Value | Contract and examples |
| --- | --- |
| `HostUnit` | Successful void completion, including theme registry loading and timers. |
| `HostBool` | Boolean outcome, including `workspace.prepare_windows_to_quit`. |
| `HostId` | Native identity such as a loaded panel, created buffer, or prompt handle. |
| `HostText`, `HostOptionalText` | Text or optional text, including paths and keymap migration output. |
| `HostBytes` | Actual file bytes for `fs.load_bytes`; no implicit text conversion. |
| `HostStrings`, `HostIds` | Owned ordered lists used by the requesting operation. |
| `HostMetadata` | Optional `FileMetadata`; absence differs from an adapter failure. |
| `HostEditor` | Editor and buffer snapshots returned by `workspace.open_path`. |
| `HostRecord` | Operation-specific maps/lists; for example, quit prompt answers use `ints['answer']`. |
| `HostOpenPathResult` | Optional path-picker selection and its new-window preference. |
| `HostKeyBindings`, `HostKeymapResult` | Parsed bindings or the complete success/partial/JSON-error outcome. |
| `HostWindowOptions` | Completed window options returned by the V task API. |

Continuations check the expected variant; there is no universal coercion. Use failure for a failed
request rather than an empty success value. Where Rust tolerates an error, V retains that fallback,
including optional language lookup and the local-file metadata probe.

## Ordering and the event loop

Every request and effect receives an increasing `operation_order` from one
`Host.operation_sequence`. Requests and effects live in separate arrays, so a native consumer must
merge newly observed entries by this field and process each once. Launching a request may start
asynchronous work; it must not block the dispatch of later independent requests. Preserve ordering
of synchronous effects, including retain-before-request and attach-before-focus sequences.

Each native reply receives `completion_order` when `complete` or `fail` is called. This records
actual completion order, independently of submission order. Theme loading uses it to preserve the
source ordering of successful reloads. `TaskResult.completion_order` uses a separate counter for V
task completions; do not compare it directly with the native reply counter.

An embedding follows this cycle:

1. Install or refresh the native snapshots and configuration needed by a callback.
2. Invoke the appropriate V entry point, action dispatcher, or observer callback.
3. Consume new requests and effects in `operation_order`, starting real operations.
4. Deliver native replies and call `pump(mut cx)`; repeat when more work becomes ready.

`pump` advances workspace, action, settings, file, and detached-task continuations until none makes
progress. It does not sleep, poll the operating system, or complete outstanding native work. A task
remains pending while a required reply is absent. `task_result(task)` returns `none` until the task
has settled. `detach_task` logs eventual errors; `ignore_task` preserves an ignored result.
`forget_task` removes an already-completed task when the embedding no longer needs it.

`take_reply` consumes a reply and its pending record; `peek_reply` returns a copy. Cancellation
emits `request.cancel`; the adapter must stop or discard late results.

## Callback dispatch and snapshots

Registration effects describe native subscriptions; they are not executable closures. Route their
events back to the named functions. Global actions use `dispatch_global_action`; workspace actions
use `dispatch_workspace_action`, including its fallback to `dispatch_workspace_initializer_action`.
About-window bindings use `dispatch_about_action`; settings notifications use
`activate_settings_notification`. Preserve action payloads such as an absent versus explicit
`create_new_window` preference.

Entity events enter through `on_workspace_created`, `on_multi_workspace_created`,
`on_workspace_event`, `on_multi_workspace_event`, and window lifecycle callbacks. Update settings
before `on_app_settings_changed`; route watcher and keyboard events to settings/keymap callbacks,
retaining V filtering, liveness checks, and follow-up work.

[types.v](../zedapp/types.v) owns snapshots for app states, windows, workspaces, panes, projects,
worktrees, buffers, and editors. Supply real native identities and keep relationships and `alive`
flags synchronized before delivering events. Some operations return snapshots directly; others
require the adapter to register the newly created entity before returning its ID. Reserve native IDs
consistently with `cx.alloc_id()` so they cannot collide with locally allocated identities. Request
IDs belong to the separate `Host` request namespace.

Populate platform/environment values, release metadata, paths, bundled assets, display/GPU
information, settings, and registry snapshots from the embedding. `cx.asset` fails when absent; DTO
defaults do not discover or verify native services.

## Ownership and entity lifetime

Build this module with V `-ownership`; task creation enforces that mode. Owned snapshots and
explicit clones replace Rust values retained by `Arc`, `Entity`, or closures. Pending records retain
IDs and owned inputs rather than references into mutable context maps. IDs alone do not retain
native objects. In particular, a `WindowHandle` ID is nonretaining; the native window may close.

[files.v](../zedapp/files.v) emits `entity.retain` for the project and worktree captured by
`open_local_file`. Independent `project_captured` and `worktree_captured` flags record those leases.
`file_capture_project` retains idempotently: bundled-file opening captures the project before buffer
creation, and settings-file opening captures it before path conversion. Releases occur on success
and failure in [files_runtime.v](../zedapp/files_runtime.v). The settings worktree requested with
`retain_until_release` survives the final open await; its `worktree.release_lease` effect precedes
release of the captured project.

Input-latency reporting retains its project before `input_latency.snapshot_report`; accessibility
dumping retains it before `languages.language_for_name`. Log opening captures its project after the
parallel file/language join and successful weak workspace lookup, immediately before
`project.create_buffer`. These captures release on every terminal success/error, after editor
attachment effects when successful.

For `project.open_server_settings`, return a `HostRecord` with `data['path']` set to the relative
project path and `ids` equal to `[worktree_id, buffer_id]`. After upgrading the weak
workspace, V retains the returned buffer before `workspace.open_path` and releases it when that
action terminates. A worktree ID alone is an incomplete response.

Native service futures must retain their own filesystem, registry, and `AppState` arguments across
external operations. Native editor/widget constructors must acquire their project/buffer ownership
before the translated capture-release effects run.

Weak checks occur at the phase where Rust updates a weak entity or a window. Do not add a blanket
cancellation rule merely because a workspace or window closes: retained project/worktree work can
continue until a later UI update needs that weak target. Conversely, a retained project does not
keep its window alive. The observer, panel, and file continuations preserve this distinction. Loaded
panels that cannot be attached, or lose an AI-panel race, emit a release.

## External filesystem, native, and UI work

Filesystem adapters perform metadata lookup, byte/text loading, watcher startup, and entry creation.
V determines the ordering and source-local decisions: metadata precedes creation, existing excluded
files retain their contents, only empty singleton editors receive initial content, and worktree
examples are inserted only when neither accepted task name occurs in the editor text. Editor-open
replies must describe the item actually opened; V does not reopen it.

Native adapters also provide language lookup, workspace/window creation, SSH opening, timers, URL
handling, clipboard access, CLI installation, telemetry, theme registries, keymap parsing, and
settings services. Prompts return actual user choices. Watcher errors and GPU warnings preserve
their source messages and the selected troubleshooting/quit branches.

`UiNode`, notification data, and `ui.create_widget` effects are declarative UI placeholders with
stable identities and constructor inputs. The adapter creates the native controls and connects their
handlers. Toolbar/status order, focus, menus, and About-window rendering decisions remain in V. The
feature-gated debug crash action uses an explicit `native.puts_invalid_pointer` adapter; the
translation does not introduce an unsafe V pointer cast.

## Completion barriers, quit, and keymap precedence

Panel initialization launches six independent panel loads and agent setup. Successful panels attach
as they become ready; one failure does not cancel siblings. Dock restoration waits for all six and
the agent task to settle. AI setup rechecks settings and existing panels after loading.
Source-workspace initialization and shared-action registration occur only after the required agent
setup completes. Settings observers retain their original window identity.

`build_window_options` returns a task because native icon decoding may be pending. Await its
`HostWindowOptions` before creating the window; the Linux/FreeBSD icon result, including a failed
decode, is cached. Likewise, callers **must await** `eager_load_active_theme_and_icon_theme` before
publishing startup's selected themes. This task preserves Rust's foreground `block_on` barrier:
required theme and icon loads run concurrently, all settle before reload effects are emitted, and
successful reloads follow native completion order. Apply those effects before continuing dependent
startup work. The barrier does not fabricate missing themes.

Quit confirmation uses a process-wide atomic flag, not a workspace flag. Sequentially consistent V
atomics preserve the Rust Acquire/Release ordering. Active and unknown-activity windows precede
explicitly inactive windows, retaining their relative order. The flag is set after prompt creation
and cleared when its answer settles; only an accepted answer proceeds to window preparation. This
action emits `app.quit` only when preparation allows it; prompt-creation failure follows the source
fallback to preparation. This global requires `-enable-globals`.

The keymap worker retains its watcher and processes one iteration at a time: base/settings changes
take priority over layout changes, which precede file input. Migration, parsing, and reload finish
before the next iteration. Binding layers are platform defaults, optional base map, Vim/Helix
bindings, specific overrides, then user bindings; a None base skips built-in layers. AI filtering
preserves the specific-overrides exception. JSON failures preserve existing bindings; partial
successes reload only when bindings exist. Menu/dock updates and change notification follow reload.

## Validation boundary

Ownership/compiler checks and source/comment mapping establish buildability and review coverage, not
native integration or behavioral equivalence. No behavioral tests were added or run, following the
user's instruction to skip tests. An unconnected adapter remains pending or reports failure without
fabricated success.
