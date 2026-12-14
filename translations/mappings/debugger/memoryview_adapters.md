# Debugger memory view (rank 396)

This port maps all 38 production functions from the pinned `memory_view.rs`, with its 14 exact source comment tokens retained. The local code implements address/range decisions, scrolling, selection/dragging, width changes, query modes, memory writes, expression/reference continuations, breakpoint continuations, menus, virtual rows, and the complete render tree.

## Ownership

Native GPUI/session/editor identities are `sync.arc.Arc[Lease]` owners with explicit release functions. Workspace, stack frame list, view callbacks and asynchronous update targets use actual Weak owners. A `ViewStateHandle` is one shared state allocation with checked exclusive guards, corresponding to `Rc<RefCell<ViewState>>`. Cloning it preserves shared state and scroll-handle identity. Guard reads have explicit V lifetimes; a mutable state projection is tied to its owning Drop guard and cannot escape it. Each translated guard call uses `defer guard.drop()` to cover the current compiler cleanup gap for pointer-returning mutable calls. Temporary row and width-picker snapshots release their cloned scroll owners explicitly; a full render/list/row/picker regression verifies all six native owners expire after the view and render plans leave scope.

The virtual-list callback retains a session owner, a cloned state snapshot, and a Weak view. Every row callback stores a Weak view and its scalar address/range. Context menus own their native menu and dismiss subscription until replaced or dismissed. Subscription/lease Drop is idempotent, and Weak upgrades are explicitly dropped at their source scopes. Breakpoint contexts are real Arcs shared between the native information request and its V continuation.

## Native boundaries and asynchronous order

`Runtime` is a typed adapter for imported GPUI, editor, debugger session, native parsing, themes, frame selection, and notifications. Its methods are required contracts, rather than silent production no-ops. The host supplies actual `parse_int::parse` behavior through `parse_address`, native memory cells/capabilities and task results. `unicode_is_alphabetic` supplies the Rust Unicode Alphabetic property: V’s category-Letter helper excludes some alphabetic combining marks and letter numbers, so substituting it would change the source’s type filter. The V continuation still performs the whitespace/alphabetic/asterisk predicate and all branching locally. It renders the typed UI tree, including fonts/colors, width-menu selection, tracking handles, borders/padding, selection backgrounds, tooltip anchors, deferred-menu priority, both scrollbars and all event registrations.

`MemoryOperation` owns the imported native task. `poll` registers a wake when pending and produces an owning continuation when ready. The host drives these detached operations independently of view lifetime, resolves the Weak target, and calls the continuation's `apply` against that same view. A missing view discards the update; a missing session discards a data-breakpoint update. The V continuation performs source-local type filtering, selection construction and the subsequent address jump. Data-breakpoint creation retains the source's range byte count (`end - start`) and leaves optional access/condition/hit-condition fields unset.

The status-toast adapter receives the exact message, error icon and two-second dismiss action. The view's focus-out callback resets writing mode and notifies. Context-menu dismissal restores view focus only when the menu contains focus, then drops its menu/subscription and notifies.

## Preserved edge cases

Page up/down wrap as unsigned 64-bit arithmetic, while automatic one-row scrolling saturates. Width conversion follows the source's power-of-two shifts and keeps the address approximately stable. Jumps align the base to a 4096-byte page and center the selected row. Reverse drags use inclusive normalized ranges.

Writing interprets input containing any non-ASCII hexadecimal character as UTF-8 text, then writes its bytes. Pure hexadecimal input must have even length, matching Rust `hex::decode` (the V helper also accepts some odd inputs, so the port explicitly rejects them). Failed hex decoding still exits writing mode. Pointer jumps decode up to eight readable bytes as little-endian and preserve the source's padded 16-digit query text.

The context-menu size check intentionally uses `end - start > 8`; the later pointer jump independently rejects a collected buffer longer than eight bytes, as in Rust. Unreadable-memory evaluation remains lazy and happens at most once when menu capabilities require it. Non-ASCII-graphic and unknown bytes display a middle dot in the ASCII column; unknown hex bytes display `??`.

Fourteen focused behavior groups cover all these branches, actual Weak expiry, shared breakpoint context identity, native menu/subscription release counts and pending-operation cleanup. The two ownership rejection fixtures cover a consumed view and a mutable state reference escaping its guard; the positive fixture imports public types and exercises shared/Weak native handles.
