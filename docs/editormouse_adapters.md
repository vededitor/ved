# Editor mouse event translation

Source: `crates/editor/src/element/mouse.rs`, rank 278, pinned revision
`1ee5d079e0c70319134f3579db345be210b808bb`. All 14 production functions and
25 source comments are mapped; source-local event and callback bodies execute
in the V module.

## Imported boundaries

`PositionGeometry` supplies the imported immutable editor/display snapshot:
point and anchor conversion, inlay lookup, worktree-file checks, clipping and
remote-selection lookup. `EditorServices` supplies imported editor actions,
selection hit testing against the current live snapshot, modifier conventions,
clipboard, text-edit/inlay commands, native task scheduling and menu creation.
Its `execute` method applies the typed `Action` synchronously to the editor.
The test adapter records actions solely to assert decisions and call order;
the production path does not substitute an event log for the editor methods.
The host refreshes imported `Editor` read-state/settings before event dispatch.

`Window` contains the current native hitbox hover/scroll eligibility and text
metrics. The host maps `Context` propagation, refresh and notification flags
back to GPUI's current dispatch. Source-native IDs for hitboxes/anchors are
copyable value identities. Native editors and menus retain actual owning
resources behind `Arc`, not string or numeric stand-ins for their lifetimes.

The native Window consumes the `MouseListeners` bundle, registering its
`mouse_down`, `mouse_up_capture`, `mouse_up_bubble`, `click_bubble`, `pressure`
and `mouse_move` methods at the source's event types/phases. Mouse-up capture
runs even when bubbling is stopped. The two mouse-up bubble callbacks remain
separate so the dispatcher preserves propagation semantics. `ScrollListener`
captures original snapshot scroll coordinates and coalesces deltas exactly as
the GPUI adapter, retaining the original event delta for zoom.

## Ownership and timers

Listener bundles own `Arc` clones of editor identity, position map and line
numbers. Stateful callbacks are explicit owning structs. `EditorResource`,
`MenuResource` and `ElementResource` implementations own real native objects and
can implement `Drop` for native destruction. The live event state is mutated
through exclusive V borrows.

`EditorServices.schedule` consumes a `TimerContinuation` with a real weak editor
owner and a deadline. It returns a `TaskHandle` whose `Drop` calls the native
cancellation resource. Replacing/clearing indicator or cursor tasks therefore
cancels them immediately. On a wake, the native scheduler consumes the
continuation through `run`, which upgrades the weak owner, verifies editor
allocation identity and performs the source update. Canceled tasks must not be
dispatched by the native scheduler. The source delays are 200 ms for gutter
indicators and the imported editor constant of 2,000 ms for hovered cursors.

The context-menu slot stores zero or one owner and exposes an explicit
`as_ref['a]() ?&'a MouseContextMenu` borrow. This preserves Rust's `Option::as_ref`
semantics: repeated visibility/layout checks retain the editor's menu owner,
and only prepaint clones the menu's `Arc`. Placement is a borrowed helper, also
avoiding a current V cleanup-generation problem for an owning option binding
after an earlier option propagation. Tests check native reference counts on
both invisible and rendered menus.

The translation preserves hunk-control priority, AI/feature gating, keyboard
blame grace, untitled-file gating, context-menu visibility, modified inlay/link
clicks, multibuffer excerpt navigation, columnar/extended selection, drag delays,
cut/copy modifiers, primary-selection paste, pressure transitions, nonlinear
autoscroll, scale/axis-sensitive scrolling, zoom and remote cursor task expiry.
Native UI registration/rendering and live buffer edits require the typed
adapters; focused tests supply deterministic versions of those dependencies.
