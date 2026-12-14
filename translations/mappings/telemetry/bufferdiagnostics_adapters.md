# Buffer diagnostics editor translation

Rank 376 is `crates/diagnostics/src/buffer_diagnostics.rs` at pinned revision
`1ee5d079e0c70319134f3579db345be210b808bb`. This file has production code through
line 1021: its two `cfg(test)` accessors do **not** start a trailing test module.
All 43 production functions and all 90 comment tokens are retained and mapped in
`bufferdiagnostics_translation.json`. Test-only inline block inspection hooks
remain documented by their source comments, while the production block path is
translated.

## Implemented logic

The port retains constructor/subscription order, current-file deployment and
existing-tab reuse, path-filtered project events, focus-sensitive update
deferral, debounce coalescing, cancelled-task generations, diagnostic caching,
resolved-range and rendered-message equality, diagnostic grouping, group-wide
severity filtering, block ordering, context/primary excerpt ordering, replacement
of old blocks, initial selection/focus, filtering of unmappable anchors and
new block insertion. Source errors propagate before the pending task is cleared,
as in the original async body. Warning toggles clear cached diagnostics and
schedule a refresh.

The complete Item, Render and DiagnosticsToolbarEditor implementations are
represented, including split cloning, conflict/deleted/dirty/capability queries,
navigation/save/reload forwarding, unreachable save-as, tab counts/tooltips,
empty-state labels and warning buttons, open-file callbacks, and weak toolbar
defaults. UI structs are render plans containing the state a native renderer
needs. The warning-empty label preserves the source condition exactly.

## Missing-service contract

`Host.execute(Command) !Reply` is a typed adapter for imported modules. The
`Operation` enum requires an explicit native implementation for each service;
there is no success-returning default implementation. Commands own any payload
that can be retained by a native executor. Native failures propagate through
fallible operations; source-infallible operations use `call` and treat missing
services as errors.

| Operation group | Native responsibility |
| --- | --- |
| `subscribe_project`, `subscribe_focus`, `subscribe_editor` | Install project, both focus, and editor callbacks. Project subscription returns an owned `Lease`; detached subscriptions belong to the native entity. |
| `focus_handle`, `create_multibuffer`, `create_editor` | Create native resources, returning `id` and `lease`; `focus_handle.identity_id` identifies the containing diagnostics view. |
| `configure_editor` | Apply the requested scroll margin, severity, disabled inline diagnostics and activation settings. |
| `schedule_update` | Wait `DIAGNOSTICS_UPDATE_DEBOUNCE`, then weakly resolve the view and call `run_update` with the supplied generation and current context-line setting. Return a cancellable task `Lease`. |
| `snapshot`, `diagnostics`, `resolve_range` | Retain a snapshot, gather the full buffer range, and resolve stable anchors against that same snapshot. |
| `message_equal` | Perform source `DiagnosticMessage.rendered_eq`, using `data` as the existing message and `path` as the replacement opaque message payload. |
| `render_group`, `context_range` | Call the imported DiagnosticRenderer and context-range helper; return blocks and snapshot-relative point ranges. |
| `remove_blocks`, `set_excerpts` | Remove prior custom blocks, then replace path-specific excerpts using the provided buffer and snapshot. |
| `anchor_in_buffer` | Perform anchor-after/before, anchor-range-inside and multibuffer mapping for a primary range. Return start in `anchor` and end in `id`; return no anchor when either endpoint cannot map. |
| `insert_blocks`, `render_block` | Insert Flex blocks (height 1, priority 1), retain their owned markdown and weak editor captures, and invoke native block rendering. |
| Remaining operations | Forward the named GPUI/project/editor action using the supplied IDs and owned data, with return fields matching the wrapper method. |

Native entity handles contain a `Lease` under a real `sync.arc.Arc`. The lease
releases the native resource when the last clone is dropped. Task and subscription
leases cancel/release on replacement or scope exit. Snapshots are real shared
owners, and block callbacks and toolbar adapters use `arc.Weak`; expired
callbacks do not revive entities. Toolbar calls check that the supplied live
editor is the same allocation. Read methods borrow values; split clones share
project/buffer handles while creating a fresh view/editor/multibuffer.

Native navigation data, save options and navigation history currently cross the
adapter as owned opaque strings; the integration bridge must encode/decode its
own native values. Project paths use strings with both slash styles handled in
tab file names. Native focus containment is fed into the explicit focus methods.
The native bridge supplies aggregate project diagnostics-running state through
`project_diagnostics_running`, queried at construction and on diagnostics
start/finish events so overlapping language servers remain visible. These contracts are compileable boundaries, not a
claim of completed live-editor integration.

## Validation

Unmodified V 0.5.2 revision `929a437f0278ec29a60348bfc04f629b09c28b30` compiles
all production declarations with `-ownership -nocache -no-skip-unused -cc gcc
-gc none -no-parallel`. Ten behavior groups exercise initialization/debounce,
group filtering and sorting, rendered-message/range equality, warning updates,
focus/project events, render/item forwarding, real weak lifetimes and split
ownership, errors, unmappable anchors, and deployment reuse. Negative controls
check diagnostic moves and escaping snapshot borrows; the positive control
checks snapshots, clones and shared borrows.
