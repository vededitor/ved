# Editor scrolling (rank 410)

The translation covers all 63 production functions and all 35 production
comment tokens in `crates/editor/src/scroll.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Preserved behavior

Scroll anchors retain fractional offsets, minimum-anchor behavior, buffer row
resolution and vertical clamping. Shared split-view anchors retain the originating
display-map identity and resolve against the companion snapshot. Native anchor
conversion maps the companion display row into the local buffer with column zero.
Horizontal bounds stay in each manager; clamping one side does not alter the
shared anchor. Cloning state copies only the native anchor and ongoing-scroll
state, and unsharing creates an independent owner.

Scroll position updates preserve the three beyond-last-line modes, visible-height
limits, vertical margin, clipped top anchor and nonnegative horizontal position.
Forbidding vertical scrolling preserves the existing anchor and vertical offset.
Both horizontal bounds and pending autoscroll requests clear before the unchanged
anchor check. Changes emit the original local/autoscroll flags, reveal scrollbars,
schedule persistence, then notify. Persistence stores the incoming anchor's
original offsets, even when the displayed anchor was adjusted for a vertical
scroll restriction.

The manager owns its pending 10 ms save and 1,000 ms scrollbar-hide work. Replacing
a deadline cancels the old work; obsolete executor wakeups do not execute it.
`run_due_tasks` performs the original deferred bodies and records/logs database
errors. Dropping the manager cancels pending work because no callback retains it.
Thumb and minimap changes notify only when their state changes.

Editor methods retain mode-specific beyond-last-line settings, initial layout
updates, hover hiding, edit-prediction preview invalidation, remote-anchor
validation and database restoration. Screen scrolling preserves single-line
propagation, rename cancellation, bounded preferred-line wrapping and the first
rightward gutter adjustment. Cursor-margin scrolling clamps selection heads,
collapses moved selections while retaining goals, and disables scrolling/navigation
history effects. Newest-selection visibility uses row ordering and proportional
font measurements, with column-count fallback when font metrics are unavailable.
Float-to-integer conversion saturates as Rust casts do; floating-point min/max
retain Rust's handling of a single NaN.

## Ownership and integration boundaries

`SharedAnchorEntity` wraps `sync.arc.Arc`; its cell is synchronized with a mutex.
Cloning shares the allocation and replacing a manager's entity consumes the new
owner. Read/write methods copy the scalar anchor while holding the mutex; no cell
reference escapes. The sole custom destructor owns only the raw cell and mutex
allocations. Arc fields use normal derived cleanup, avoiding a custom destructor
that could omit owned descendants. `WeakAnchorEntity` exposes weak ownership
without extending the anchor's lifetime.

Snapshots own their row/anchor tables. Read-only algorithms borrow snapshots,
contexts and managers; `set_scroll_position_taking_display_map` consumes an owned
snapshot. `active_scrollbar_state` returns an optional `Copy` projection of its
two enum fields. This retains the field observations available through the Rust
reference and makes the projection stable across later V manager changes. A raw
optional returned reference was accepted alongside manager mutation by the
current checker, so the port avoids exporting that alias. The snapshot projection
is checked by both the behavior suite and the imported positive control. Direct
manager borrows still retain their checked immutable/mutable exclusion, and the
snapshot resolver uses named lifetimes for its borrowed owned storage.

The external display-map and multibuffer operations are typed callback adapters.
Default table implementations support identity and folded-row snapshots, stable
anchor lookup, clipping and monospace positions; a live editor can supply CRDT
and layout callbacks. Selection adapter heads are already resolved display points,
and the external snapshot provider refreshes the owned snapshot before UI work.

`EditorServices` contains GPUI notifications/events, timer wakeups, hover/rename
operations, selection effects, font metrics, touch-scroll filtering and editor
DB calls. The timer host invokes `run_due_tasks` at the requested deadline. A live
host must register wakeups using a weak editor handle; this port never captures a
manager reference in a delayed callback. Missing DB operations return named errors;
optional UI sinks default to no output. Scroll amount and ongoing-scroll adapters
are injectable for the sibling input modules. All source-local decisions and
state changes are implemented here.

## Validation

Fourteen behavior groups cover anchors and companion conversion, independent
horizontal clamping, shared-owner counts and Weak expiry, every overscroll mode,
fractional offsets, vertical restrictions, unchanged-state behavior, save/hide
debouncing, thumb transitions, layout and hover updates, screen scrolling,
selection margins, proportional-font visibility, DB restoration, remote validation
and clone-state scope. Imported controls retain a live shared owner and stable
thumb snapshot, reject reuse of a consumed entity, and reject direct mutable access
while an immutable manager borrow remains live. Batch receipts record actual
production builds, normal runs and sanitizer results.
