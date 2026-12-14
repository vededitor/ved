# Outline panel translation and adapters

`outlinepanel` translates the production prefix of Zed's
[`crates/outline_panel/src/outline_panel.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/outline_panel/src/outline_panel.rs).
The [function map](outline_panel_translation_map.json) records all 143 original
function entries and the 18-action macro. The source's trailing inline tests
are excluded according to `top 200.txt`. The 31 original production comments are
preserved exactly in `source_comments.v`; comments beside the implementation
explain V control flow, ownership and external contracts.

The source-local algorithms, action handlers and async continuations execute
in V. Functions from unported modules are represented by typed snapshots,
requests, effects and UI descriptors. An external request remains pending until
the host supplies its actual completion. Issuing or polling a request does not
stand in for native success.

## Entry points and host loop

Call `init` to register the source's action types and workspace observers. A
native workspace binding routes its three outline actions through
`dispatch_workspace_action`. `ToggleSymbols` retains the source's deferred
panel mutation. `Toggle` awaits the actual boolean from
`workspace.toggle_panel_focus` and closes the panel only when it returns false.

`OutlinePanel.new` constructs a panel from a supplied workspace and optional
saved state. It allocates stable identities for the native single-line filter
editor, its focus handle, the panel focus handle, subscriptions and the uniform
list scroll handle. These IDs describe native objects to create; they do not
claim that GPUI ran. The constructor rejects compilation without `-ownership`.

`OutlinePanel.load` returns `Pending[OutlinePanel]`. If a persistence key exists,
complete its `kvp.read` request, then call `OutlinePanel.finish_load` with the
original operation ID. Repeated successful polls return independent owned
snapshots of the completed result. A native read or deserialization failure is
logged before constructing the panel with no saved state, as in the source.
A released workspace cannot complete the load.

Use one `OutlineContext` for a panel's workspace/native snapshots and its request
and completion state. Before an event, update the snapshots that the native
event changes. Deliver replies with `OutlinePanel.complete_request`, which
records the reply and advances root operations, content generation and search
highlighting until no local progress remains. `OutlineContext.complete` plus
`OutlinePanel.advance` provides the equivalent two-step API. Icon replies are
consumed by the next render; the host should schedule that render after their
completion.

`HostRequest` and `HostEffect` retain entity IDs, window/workspace routing,
payloads and arguments. Dispatch each appended request/effect once. Their
arrays form an ordered outbox; the host can retain its own cursor and compact
processed records between calls. Never report completion for a result that the
native dependency has not supplied.

## Root request contracts

| Request | Input | Completion |
| --- | --- | --- |
| `kvp.read` | Workspace ID and the exact persistence key in `text` | JSON `KeyValueRead`, whose optional `value` is the stored JSON string |
| `kvp.write` | JSON `KeyValueWrite` with `key` and `value` | Explicit completion or `HostReply.failure` |
| `workspace.activate_item` | JSON `ActivateItemInput`, retaining item ID, focus, pane and activation flags | Explicit completion or failure |
| `workspace.toggle_panel_focus` | Workspace/window IDs and panel key | JSON `NativeBool` containing the actual returned `value` |
| `window.defer` | Window ID and captured operation state | Completion after the native deferred boundary |
| `timer` | Delay in milliseconds in `number` | Completion after the native timer fires |

Requests marked `synchronous` represent a source-synchronous native call. The
host must finish that call and return through its translated continuation before
dispatching another panel event. Activation uses this barrier so selection,
scrolling, focus and an `open_excerpts` follow-up preserve their source order.
As a defensive measure, a newer navigation or editor reset cancels an obsolete
activation request; a late reply cannot restore the old selection.

The [contents guide](outline_panel_contents_adapters.md) specifies native
outline and fuzzy-matching replies. The [models guide](outline_panel_models_adapters.md)
specifies missing search snapshot projections and highlighting. The
[UI guide](outline_panel_ui_adapters.md) specifies icon results, rendering,
list callbacks and settings mutations.

## Ownership, cancellation and native identities

Rust-owned strings, vectors, maps and captured async state are owning V fields.
Records containing those values implement `IClone`. Readonly accessors borrow
retained state and explicitly clone independent snapshots before mutation or
publication. The translated maps are not read through mutable-owner projections
when their contents must remain available to later calls.

Rust entity/weak-entity and `Arc<OnceLock<...>>` relationships use stable IDs.
The search cache has independently initialized data and highlight slots; a
known empty highlight list differs from an uninitialized slot. Cache IDs remain
available while cached rows, selected entries or pending generations retain
them. `on_entity_released` records weak item/editor release, and native snapshot
lookups also check `alive`.

`HostRequest.retained_editor_ids` identifies strong native editor captures.
Acquire those native entity references when accepting the request and retain
them until `complete_request` returns, or until the matching cancellation is
processed. Deferred buffer folding and selection-reveal timers use these leases;
the host must keep the corresponding live snapshots available. An ordinary
weak `ActiveItem` ID does not supply this ownership guarantee.

Each operation owns its captures and the ID of its current native wait. Dropping
or replacing a source task emits `task.cancel` for that wait. The host must cancel
the corresponding work; the context also rejects late replies. Replacing the
active item cancels its old editor and search subscriptions. Replacing search
state cancels its native highlight wait. `release` cancels retained work and
subscriptions and prevents the panel runtime from advancing afterward. It also
releases the current menu, filter editor, focus and scroll handles, and pending
icon lookups. Releasing a panel twice emits no duplicate native releases.

Completed root continuations are removed immediately, releasing their captures.
Completed load/generation results can be retained for repeatable polling.
After consumers release their IDs, the host can remove completed records through
the exposed owning state. This is a storage-lifetime concern; a completed record
does not issue the native operation again.

The host supplies actual buffer/multi-buffer anchors and captured snapshots.
Offsets, points, native comparison order, before/after anchors and buffer/excerpt
projections are separate fields. The V code does not infer CRDT order from an
anchor ID or substitute byte zero for a missing projection. Source operations
that require a complete native snapshot must receive one; search highlighting
has an explicit continuation for enriching an incomplete captured snapshot.

## Persistence and navigation decisions

Persistence keys prefer the workspace database ID over its session ID and retain
the Rust quoted identifier format. Saved state uses exactly `{"active":true}`
for an active panel and `{"active":null}` for an inactive panel. The explicit
encoding preserves `serde`'s `Option::None` representation; `json2` would omit
an absent optional field. A new write cancels the previous serialization task.

Editor navigation captures the selected entry, target anchor, focus and
selection flags, and multi-buffer singleton status before item activation.
After activation, it reads the current editor folding/header state to calculate
the scroll offset, matching the source's read order.
Directory navigation changes neither editor selection nor editor focus; file
navigation preserves the selection. Excerpt rows retain their source-specific
selection/focus behavior. Activation failure prevents the selection/scroll
updates. The caller's subsequent `open_excerpts` action still runs after that
failure, matching the original call sequence. Use `open_excerpts_with_action`
when the native action carries a nondefault payload; it retains that payload
across the activation wait.

Selection uses the source's equality methods and traversal direction. Repeated
directory sections remain distinguishable by their first-buffer identity.
Expanding/collapsing a selected folded-directory row uses its last directory,
while toggling the row's expansion control uses its first directory. Collapsing
all rows folds buffers represented by the source's visible file rows. Native
fold operations are deferred and retain the selection-preservation set used by
the subsequent editor event.

Menu entries retain their native action types, separators, platform-dependent
file-manager label and source gating. Root directories are not offered the
automatic directory-fold action. Dismissing an obsolete menu cannot clear its
replacement. Copy/reveal/terminal effects carry the actual resolved path; the
project's path style governs remote display separators, and file targets open
their parent directory in a terminal.

## Dependencies and validation boundary

The existing `gitstore` module supplies `GitSummary`, `FileStatus`, path styles
and repository snapshot types. The outline panel aggregates supplied native
repository statuses with the source's repository predecessor/path conversion
logic. It does not open repositories or execute Git itself.

The remaining native dependencies are GPUI entities and event dispatch, editor
and display-map snapshots, language outline providers, the fuzzy matcher, file
and theme icons, native rendering/layout helpers, settings storage, persistence,
clipboard, filesystem reveal and terminal/workspace actions. Their adapter
contracts let the complete translated module compile and let explicit fixture
results exercise its control flow. They are not a native Zed application.

See [validation](outline_panel_validation.md) for the exact source identities,
ownership compiler, build outcomes and focused regression results.
