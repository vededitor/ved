# Workspace pane adapter contract

`workspacepane` translates the complete production portion of
`crates/workspace/src/pane.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`: lines 1–5112, 165 named bodies,
36 pane actions and all 148 source comments. The inline test module is excluded.
The original crate is GPL-3.0-or-later; every V file retains the attribution.

The module implements pane/item ordering, activation and alternate files,
preview/pinned tabs, navigation and tag stacks, close/save decisions and
continuations, diagnostic debounce, drag/drop branches, render trees, menus and
event callbacks in V. It reuses the existing `workspace.ProjectPath` DTO.

## Entry points and execution

`example_summary() string` uses the production navigation-history operations to
show location deduplication and action registration counts. It starts no native
operation and supplies no invented native completion. The repository's main
program can call `println(workspacepane.example_summary())`.

Create a `Context`, install project/workspace observations with
`install_project`/`install_workspace`, and construct a pane with `new_pane`.
`PaneResources` supplies real focus, toolbar, scroll and pane entity resources;
it is the typed boundary to the GPUI constructors in other modules. The native
subscription adapter wires `focus_in`, `focus_out`, `settings_changed` and
`project_events` as described by the five subscribe effects and retains the
corresponding subscription resources. Popover resources preserve their native
lazy/default initialization behavior.

Operate on an owned pane snapshot and call `install_pane` after each public
mutation. The native event loop serializes these mutations; it must not mutate
the same `Context` concurrently. `run_deferred` executes a deferred callback
turn for its supplied window, and `begin_next_frame` executes the callbacks specifically scheduled for
the next frame. `advance` polls ready save, close, drop, autosave and diagnostic
continuations for their captured window ID. Work belonging to another window stays
queued, including next-frame work; App-only history deferrals remain independent
of window lifetime. Polling without a reply leaves a job pending.

Native external operations have typed input and output records. For each
`NativeRequest`, the bridge starts the corresponding *external/sibling*
operation and calls `complete(id, NativeValue)` or `complete_error(id, message)`
when its actual future resolves. Unknown and duplicate completion IDs are
rejected. `cancel_request` creates a cancellation record; canceling a native
future must also drop its owned inputs. `task_result` returns `none` while a task
is pending, and later returns success/value or failure. A save result of `false`
means cancellation/decline; it is distinct from an operation error.

## Ordering and ownership

Use `take_operations()` as the primary bridge drain. It merges immediate
requests, effects and cancellation records by their common `operation_order`.
Consume these in order, including all focus/activation effects before showing a
prompt and all removal effects before starting the next close iteration.
Deferred/next-frame queues are separate event-loop phases. Native reply
`order` records completion order; concurrent file probes are processed in that
order and cancel their remaining futures as soon as a positive probe is seen.

`take_events()` drains an observation copy of pane events. Its event order is
the same as the corresponding `emit_event` effect. The bridge emits the effect
once; the observation queue is not a second native event source. Drain or clear
the observation copies after processing so their source-owned event arguments
are released.

`NativeLease` is implemented by a bridge object that owns an actual native
entity/focus/resource reference. Its `clone` acquires another owning reference;
its native lifetime ends when that owning bridge value is destroyed. Its
`downgrade` returns a real native weak reference, whose `upgrade` may fail.
`StrongHandle.id` alone never constitutes ownership. `new_pane` validates the
essential native resources; native adapters must validate all resource leases
before invoking native APIs.

`install_pane`, `install_project` and `install_workspace` downgrade their own
identity when retaining a canonical projection. This prevents self-reference
cycles. A pane still owns its open items, focus/scroll handles, toolbar,
subscriptions and welcome page, just as the source does. Native release
observers call `release_pane`, `release_project` or `release_workspace` to drop
the corresponding projection; `release_pane` also cancels the diagnostic task.

There is no owning weak-item registry. `ItemUpgrade` performs a real native weak
upgrade for items outside currently open panes. Without that callback, only
items already owned by an open pane can upgrade. `FocusUpgrade` similarly
upgrades saved weak focus handles; the local fallback is restricted to focus
handles owned by open panes/items. Publish updated native item observations
before resuming a continuation so dirty/conflict/capability/path reads reflect
the live native item.

Save tasks retain their project, pane and item. Close tasks retain the project
and selected item handles but hold a weak pane/workspace until the source
upgrades them. A clone-on-split continuation retains the native clone future's
item inputs and has a weak destination. Project-entry loading retains the
destination pane while loading, then upgrades the workspace after the await.
External-path jobs retain the destination, project and host filesystem; each
filesystem/WSL/open future additionally owns its actual input values. Builders
carry an explicit `captures` lease list and their typed item-construction
callback. A request must not borrow a temporary path/string or rely only on an
entity ID to keep its native input alive.

Navigation history clones share a `Context.histories` identity. Forking
allocates a new identity with copied stacks/path data, while retaining the same
timestamp-clock identity. Item history handles can outlive their pane. Call
`release_history` after the last source history owner is gone, not merely when
the pane closes. Timestamp allocation is serialized by the event-loop context.

## Native operations and immediate callbacks

| Operation | Required actual completion |
| --- | --- |
| Timer | `NativeUnit` after the requested delay |
| Prompt | `NativeChoice` with the selected index, or actual prompt failure |
| Item save/reload/save-as | `NativeUnit` on successful external item operation |
| New-path prompt | `NativePaths` containing its optional selected paths |
| Worktree lookup/creation | `NativeWorktree`, including its owning worktree handle and relative path |
| Clone on split | `NativeItem`, including the optional cloned item and its owning handles |
| Workspace load path | `NativeBuilder`, retaining the real item builder and captured resources |
| Filesystem is-file | `NativeBool` from the host filesystem, before WSL translation |
| Windows-to-WSL path conversion | `NativePath`, or the real conversion error |
| Workspace open paths | `NativeOpened` with per-path errors, after publishing the actual resulting pane/item observations |

`WorkspaceSplit`, `WorkspaceMove` and `WorkspaceNavigation` are typed synchronous
boundaries to already separate workspace functions. They must publish their
resulting pane state before returning. Missing callbacks report that the
adapter is required rather than pretending that a split/move/navigation
succeeded. `ItemDropHook` is the item module's `handle_drop`; its boolean is used
before any pane fallback. `WelcomeFactory` constructs the sibling welcome page
using the weak workspace, source flag, actual window and mutable context.

`ItemDeactivatedCallback` is the synchronous sibling hook for
`ItemHandle::deactivated`. A native item can call `on_deactivated_navigation`
with its navigation data while this hook runs. Install this hook when native
items push history during deactivation: it preserves synchronous reentrancy
before subsequent pane mutations. The hook receives its `operation_order`;
drain any preceding queued native operations before executing it. The emitted operation fallback is useful for
items without such reentrancy. The deactivation record captures both history
mode and preview status before either can change. No item navigation callback
needs to reproduce pane/history logic in native code.

Other `EffectKind` values are immediate external primitives: focus, toolbar or
status-bar updates, item removal/read-only toggles, action dispatch, clipboard,
permalinks, project-panel events, file-manager reveal, telemetry and logging.
The bridge executes each primitive; pane-side branching is already complete.

## UI materialization

`render`, `render_tab_bar` and `render_tab` return owned `Element` trees.
`start_children`, ordinary `children` and `end_children` preserve native slot
order. Style/attribute values identify the same theme colors, dynamic spacing,
tab dimensions and native UI primitives as the source. Native item content,
item views, custom tooltip functions and toolbar/welcome views are typed leaf
boundaries; adapters materialize those leaves using their retained handles and
`ContentParams`.

Render the descriptors with the native UI primitives, route registered actions
to `dispatch_action`, and route `UiBinding` events to `dispatch_ui`.
`build_tab_menu` evaluates the current item-specific actions when the menu opens
while retaining the render-time conditions captured by the source closure.
`apply_drag_style` implements drag-over styles; `can_accept_drop` invokes the
captured mutable drop predicate. `resolve_tooltip` implements current-focus
versus captured-focus selection at tooltip display time. Native disabled/menu
and event propagation semantics remain the native UI primitive's responsibility.

`Item.tab_texts` is the native `tab_content_text(detail)` observation sequence,
including every change until the description reaches a fixed point. The V
`tab_details` implementation performs the source disambiguation algorithm.
Native item properties such as project items, saveability, capabilities,
diagnostics and tooltip content must be current at the same event/render
boundary where the source reads them.

## Source-preserved behavior to retain in adapters

- Batch close puts the active item last, then orders by optional project path.
  Bulk Cancel terminates the batch. Declining one item's save skips closing
  that item and continues with the remaining items.
- Skip and Don't Save reload failures are logged. Conflict Discard Edits reload
  failures propagate. Save-as returns before `UserSavedItem`; deleted-file
  conflict choices also have their own early returns.
- A pending prompt/native future is never interpreted as success. Modal
  deduplication, per-phase weak upgrades and post-await window checks remain in V.
- Pin changes use the source deferred move. Clone pin accounting occurs before
  the clone future resolves. Pinned-row post-drop pinning is a separate deferred
  callback in source order.
- File probes run concurrently on the original host paths. WSL conversions are
  sequential and may drop individual failed paths. A project split happens only
  after a positive host file probe and before open-paths, as in the source.
- Navigation disabled-mode notifications, preview close suppression, row-based
  deduplication, the 1024-entry cap and tag-cursor adjustment are implemented in V.

## Validation and provenance

`scripts/record_workspace_pane_translation.py` verifies the complete pinned
source SHA-256 before writing inventory, function/macro map, comment ledger and
upstream provenance. It reads no test body into any V deliverable. The common
translation checker can verify all 165 mapped declarations and every comment
marker. Validation uses the configured V compiler with `-ownership`; no test
has been created, ported or run.

The module requires the native/sibling adapters described above to operate an
actual Zed window. The local production algorithms and example are usable
without supplying invented native state or successful native completions.
