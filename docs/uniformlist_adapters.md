# Uniform list translation

Rank 393, `crates/gpui/src/elements/uniform_list.rs`, at source revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The 26 production functions and
trait declarations are mapped in `uniformlist_translation.json`; all 83 source
comment tokens are retained in `uniformlist/source_comments.v`. The test-only
logical-index accessor and trailing Rust tests are excluded.

The port calculates inferred layout size, measurement selection, border/padding
insets, content bounds, scroll bounds, strict and non-strict requests, all four
scroll strategies and item offsets, visible ranges, flipped ranges and element
order, per-item layout/origins, decoration geometry and paint order. The bottom
strategy deliberately preserves upstream's calculation even when an offset is
supplied. Horizontal overflow builders and scroll tracking consume their input
list, matching Rust builders.

`RenderItems`, `Decoration`, `DecorationEntity` and `Host` are the typed missing
native GPUI/taffy interfaces. They supply actual elements, native measurement,
interactivity, masking and drawing; they do not decide list scrolling or
virtualization. `Host.request_layout` receives both inferred dimensions and the
requested sizing behavior; for `auto` it must delegate ordinary native layout.
The host's interactivity calls establish native style and hitbox scopes around
the subsequent child traversal. Borders and padding arrive as pixel-resolved
`Style` values, corresponding to upstream's conversion using window rem size.

`Rc<RefCell<ScrollState>>` becomes `sync.arc.Arc` plus a scoped `shared` lock.
Clones share real allocation lifetime and position; state references do not
escape the lock. The lock covers only scalar state operations and no user
callback, so callbacks cannot re-enter while the state is locked. Element and
decoration arrays own their payloads and callbacks; each visible element moves
into its frame and drops with that frame. Native elements carry a `NativeElementLease`; its supplied release callback
runs when the owner drops. Pixel values and arithmetic use f32, matching source
Pixels. Only visible-range conversion and item-top computation use f64, exactly
where upstream calls `to_f64`. Indices are bounded by V's dynamic-array index range.

Unmodified V 0.5.2 revision `929a437f0278ec29a60348bfc04f629b09c28b30` validates
all declarations using `-ownership -nocache -no-skip-unused -cc gcc -gc none
-no-parallel`. Nine behavior groups cover layout, virtualization, scroll
strategies, offsets, flipping, horizontal overflow, decorations, empty lists,
and shared state. Ownership controls cover handle moves, escaping Arc borrows,
and valid clones and scope-bound reads.
