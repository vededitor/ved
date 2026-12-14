# Multi-workspace translation and native adapters

This GPL-3.0-or-later port translates rank **121**, `crates/workspace/src/multi_workspace.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The map covers all **124 production functions**, including both sidebar traits, their defaults and Entity forwarding methods, the production suffix after test helpers, and the render implementation. `source_comments.v` retains all **155 production comments**. Named continuation and listener methods implement the source's asynchronous and deferred closures.

## Implemented local behavior

`State` preserves held workspaces, pinned flags, activation timestamps, ordered project groups, sidebar/popup state, previous focus, subscriptions, and pending persistence tasks. Display selection follows Rust's `max_by_key`, including the last row winning a timestamp tie. Activation publishes the shared active ID before refreshing platform chrome. AI enablement, active retention, window collapse, member detachment, group restoration/collision/moves/replacement, and saved sidebar retention remain local V policy.

Removal asks every requested workspace for consent before changing any row or project group. Its edit phase uses the display after prompting, preserves the original group and neighboring-group captures, chooses the same-group/nearest-group/empty replacement in source order, restores a prompt-switched display when appropriate, and reopens local roots for the keep-project and adjacent-group cases. The same-group branch intentionally does not add the disconnected filter used by `live_member_for_group`.

Local creation searches only this window, requires exact root-path equality, and repeats that search after filesystem checks. Fallback requires nonempty paths and every metadata result to be `Ok(None)`; an actual filesystem error does not count as missing. Remote creation captures/invokes the supplied connector, handles cancellation, joins path-resolution tasks, applies the source's weaker remote fallback, checks the original window type, and opens/adds the workspace. Project opening implements enabled and disabled branches, empty-workspace consent, reuse, per-item error display, and their different treatment of `OpenMode`.

Sidebar focus, opening/closing telemetry, notifications, cycling, side selection, width changes, double-click reset and serialization are local. `RenderView` retains all branch decisions, key context, native workspace actions, IDs, dimensions, rounded corners, left/right placement, modal/overlay/popup ordering, deferred priorities, propagation and registered actions. `NewThread` is declared without a listener here, as in the source. GPUI layout, font shaping and painting remain external.

## Ownership and asynchronous execution

`MultiWorkspace` owns a real `sync.arc.Arc[Session]`; weak callbacks/continuations use real `arc.Weak` owners. Deferred sidebar synchronization holds a strong session and workspace, matching `cx.defer`. `Native` is a real reference-counted owner; an actual native resource requires an actual release callback. `resource['a]()` returns a reference tied to its owner. Sidebar handles, views, requests, replies and tasks retain their captures and clone when an additional owner is needed.

The shared active workspace ID and state use Arc payloads with concrete native read/write mutex owners. References never escape a lock. APIs return owning snapshots where Rust returns a borrowed aggregate or iterator. `group_state_by_key_mut` uses a bounded mutation callback. `database_id` returns `!DatabaseIdResult` with an optional `value`, because current V does not support the nested result/option form directly.

`Task.poll()` advances an owning continuation through the source await boundaries. `Backend.start` consumes a task; the scheduler callback borrows it only during that call and must retain its own clone before returning a native cancellation handle. The executor drives that retained continuation once. Dropping the last handle cancels work; `detach` transfers it to executor ownership. `is_ready` reports readiness without polling. Task cloning supports transfer/owned continuation construction; it is not an instruction to execute the same future twice.

`Binding.dispatch` and `Deferred.run` are the local callback bodies. The native UI event loop serializes them with other mutations and does not reenter a mutation synchronously from a scheduling callback. Subscription adapters retain weak callback captures. `Binding.object` identifies the emitter during registration and must not become an unintended strong emitter retention. Subscription lifetime follows the subscription/observed entity. `Session.drop()` detaches outstanding serialization and removal writes before releasing their handles, translating the source's release callback.

Concrete destructors release actual fields. Arrays drop their entries before releasing buffers. Named request/reply owners and lexical cleanup guards prevent omitted releases around borrowed projections in current V. Tests count native creation/release as well as checking sanitizers with garbage collection disabled. The event-emission boundary consumes its owning argument arrays; a named owning batch also protects the temporary exclusion list during replacement selection, so borrowed anonymous arrays cannot retain workspace references.

## Explicit external boundaries

Every required external callback returns an `adapter unavailable` error by default. Optional `SidebarCallbacks` defaults are the source's actual defaults: active thread-list view, no retained old group, no serialized state, and empty optional action/restore hooks. Missing required width/side/focus/notification APIs still fail explicitly.

| Boundary | Required native adapter behavior |
| --- | --- |
| Settings and snapshots | Read actual global settings and Workspace/Project state. The owning snapshot includes project/group/root paths/remote options/git paths/app state/database ID/connection and visibility state/key context/modal layer/chrome visibility. |
| Native paths | The `path_list` callback returns exact `SanitizedPath` and `PathList::new` output: sorted paths, retained duplicates and original-order permutation. `Path.identity` is a lossless native `PathBuf` equality key; `display` is `to_string_lossy`, used only for remote resolution. The port does not guess normalization/order from UTF-8 or host-OS rules. `RemoteOptions.identity` must encode complete native equality, not a server label or hash. |
| Parent, focus and chrome | `set_multi_workspace` retains the weak session and shared active-ID cell. Focus/sidebar focus/title/edited state/window type/liveness/removal call actual APIs. A closed window is the explicit false liveness result. |
| Workspace/project creation | Create real local/remote projects and workspaces; invoke connector/init captures once; preserve existing `Workspace::new_local` and remote-open integration with the requesting window. For `new_local_workspace`, `objects[0]` is app state and a following owner is optional init; `flag` indicates the requesting multi-workspace window. |
| Filesystem and remote resolution | `metadata` distinguishes absent/present/error. Existing `Project::resolve_abs_path` swallows transport errors into `None`; its adapter must report those as ready with `present=false`. Failed adapter invocation remains an error. This deliberately differs from local metadata fallback. |
| Close/open lifecycle | Start the real window/workspace preparation futures. `open_paths` uses `OpenVisible::All` (`flag=true`) with remaining source defaults. Successful/absent items are omitted from `PollReply.errors`; each item error is returned for local `show_error`. |
| Persistence | Flush workspace/window serialization, clear a detached workspace's session binding and scheduled serialization tasks, start `set_session_binding(id,None,None)` without deleting its saved row, and write the captured complete state to the native global key-value store. The background database-clear task logs its own database errors, as in the source. |
| Sidebar/settings/telemetry | Forward actual sidebar operations. A side change inserts default agent settings before setting `Some(position)`. Use typed event/action/side/count values for native telemetry, notifications and event emission. |
| Other workspace APIs | Panel/modal/item lookup, focus/add panel, modal builder, dock toggle and item enumeration preserve native type keys and owning arguments. Modal builders and init/connect callbacks are real owning FnOnce captures. |
| Rendering/input | Native workspace action root, UI font, theme color, drag entity and propagation connect local descriptors/listeners to GPUI. The overlay has priority 2 and pending chord popup priority 3. The renderer retains descriptor owners while elements/listeners remain live. |

`Reply.native` owns synchronous results; `PollReply.native` owns asynchronous results. Read APIs and callbacks borrow their arguments. Adapters clone any owner/string that survives callback return. Without installed native implementations, affected public operations return explicit errors.

## Validation

The shared driver builds every declaration with the current unmodified managed V compiler and `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`. It runs 15 focused behavior groups with ASan/UBSan, exact-line move and lifetime-escape negatives, and a native sanitizer-positive ownership control. The source audit verifies the exact Git blob, all production functions and all comments. The final compiler revision, byte fingerprint and gate outcomes are recorded in the batch report after formatting.

Final validation used unmodified **V 0.5.2** revision
`e35f54e0b45fc5cfdd5300b29e91a4e329649269`. All **15 native behavior groups**,
**two exact-line ownership rejection fixtures** and **one native positive
ownership control** pass. Behavior groups and the positive control use ASan and
UBSan; exact native creation/release counts pass and the final behavior runtime
log is empty. Independent source reviews covered finding/opening/rendering,
group collisions, activation and consent-before-removal decisions.
