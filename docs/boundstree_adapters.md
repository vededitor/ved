# Bounds tree translation

Source: `crates/gpui/src/bounds_tree.rs`, rank 331, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

All 15 production functions and 75 production comment tokens are represented.
Three V test groups cover ordering, clear/reuse, borrowed child slices, a 1,400-item
linear-oracle comparison with child invariants, negative sizes, NaNs, infinities,
and f32 far-corner rounding. Generic code is exercised for int, f32 and f64.

## Ownership and integration boundaries

`BoundsTree[U] implements Owned` and owns its node and traversal arrays. Methods
mutably borrow the tree; geometry helpers borrow numeric value types. The fixed
child array exposes a lifetime-bound borrowed prefix with apostrophe lifetime syntax.

The original transient `NonNull<Node<U>>` search stack is represented by node
indices. Nodes remain unchanged during search, preserving the same validity and
ordering invariant without storing raw pointers. The R-tree insertion, branching
factor 12, maximum-child-at-end invariant, global-max fast path and pruning logic
are preserved.

`Bounds[U]` is a value adapter for GPUI geometry. `PrimitiveKind` carries the scene
variant ordinal; no scene-specific rendering operation is needed by this algorithm.
Numeric coordinate values retain their native arithmetic and comparison behavior;
the translation does not widen f32 values into f64 or reorder negative extents.
