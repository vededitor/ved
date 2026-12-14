# Debugger hover adapters and ownership

Rank 454 translates `crates/editor/src/debugger_hover.rs` at pinned revision
`1ee5d079e0c70319134f3579db345be210b808bb`, including all 29 production functions
and both production comments.

## Tree and asynchronous operations

`HoverView` uniquely owns an arena of nodes. Child indices encode the original
owned tree; `node_mut` resolves a path to an internal index without exposing a
borrow into storage that a child completion can resize. Visible-path collection,
selection, expansion/collapse, loading/retry transitions and render traversal are
local algorithms. A node retains its cancellable `Lease`; replacing/dropping the
node or view releases that lease. Generation checks also reject stale completion
callbacks after cancellation or replacement.

`Host.schedule_load` retains a `LoadRequest` and schedules the original asynchronous
work. The worker calls `run_load`, which resolves the captured weak project and
invokes the missing project's `load_debugger_hover_children`; its result is
returned to `complete_load` on the UI context. Native cancellation must prevent
delivery after a task is canceled and mark a completing task finished before the
completion releases its handle. Weak view identity is checked again locally.
`project_unavailable_error` preserves the native weak-entity update error text.

`Host.active_debug_session` supplies the project-level paused session/frame.
The local code checks the exact session ID and either reports the original
paused-session error or schedules a detached watcher task. `complete_watch`
preserves success clearing and the `Could not add watch: ...` error. The host must
retain the moved expression and weak callback while the asynchronous task runs.
`Variable.expandable` is the result of the missing
`DebuggerHoverVariable::has_children` predicate; all source-used variable fields
are preserved.

## Rendering, events and menus

`Element` describes all layout, selectors, styles, syntax colors, highlight byte
ranges, tooltips, disclosure state, mouse handlers and scalar/tree variants.
Native GPUI rendering consumes these descriptions. Row canvas adapters call
`record_row_bounds` using their retained `Arc[BoundsStore]`. The shared map is
protected by V's shared lock, preserving the source Rc/RefCell shared lifetime;
clear-on-render and copy-valued selected-bound lookup remain local. A canvas can
safely retain the bounds cache after the hover view is released.

`Host` supplies menu entity allocation, focus queries, previous-focus restoration,
subscription and the explicit two-frame focus schedule. Local `variable_menu`
constructs each entry and owns its snapshots. A menu identity returned by
`context_menu` is an explicit Arc clone so callers can retain it safely. Deferred
menu rendering keeps priority 3 and the 8-pixel window margin. Header clicks and
right mouse handlers preserve their distinct prevent-default/stop-propagation
behavior. The native disclosure wrapper must stop its left-mousedown propagation
before dispatching the toggle click.

Text shaping and control-character replacement are external helpers; content-width
traversal and indentation arithmetic are local. `Theme.default_font_size` is the
native default label size converted to pixels, and `buffer_font` is the current
buffer font. Syntax fallback colors follow the original variable,
variable.special and type lookup order.

## Verification

Behavior tests cover child loading/failure/retry, collapsed and stale completion,
keyboard boundaries, missing/dead project access, watch session checks, clipboard
snapshots, menu focus, scalar highlights, tree measurement, bounds retention and
lease release. Imported ownership-positive and moved-view negative fixtures test
the public ownership boundary. The batch gate checks all production declarations
and runs normal plus ASAN/UBSAN behavior and fixture executables; its sanitizer
configuration uses `detect_leaks=0`, with explicit weak-expiration and strong-count
checks for these resource lifetimes.
