# Selection collections: ownership and dependency boundaries

This translates rank 171, `crates/editor/src/selections_collection.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`. All 78 production functions and all
51 production comment lines are mapped in `selectionscollection_translation.json`.
The two explicitly guarded test-support accessors and trailing Rust tests are
outside the production translation scope.

## Implemented logic

The V implementation includes pending/disjoint selection ordering and merging,
the distinct treatment of touching nonempty ranges and boundary cursors,
oppositely directed overlap coalescing, anchor bias selection, collapsed-content
round trips, line-mode expansion, selection age and ID allocation, cancellation,
buffer removal with excerpt fallback, range replacement, cursor/head callbacks,
and both display-row and batched buffer-row columnar searches. Hidden tab rows
are skipped in the same direction and batches are visited in sorted row order.
The `Word` and `Line` selection modes preserve their original anchor ranges.

`select` becomes `select_selections` because `select` is a V keyword. Generic
buffer dimensions are instantiated for `u64` offsets and `Point`; display
coordinates use `DisplayPoint`. Iterator pipelines materialize independent
arrays, while preserving traversal order, ID allocation, merging and biases.
V's nested generic optional inference required the private pending merge helper
to use a zero-or-one array; the public pending state remains optional.

## Ownership

The immutable disjoint slice is owned by `sync.arc.Arc[SelectionSlice]`. Cloning
the collection or returning a shared snapshot explicitly clones that Arc;
mutations replace the owner, leaving earlier snapshots unchanged. The borrowed
slice accessor has a named lifetime. Native display snapshots similarly use a
real Arc whose payload implements `Drop`, releasing its native handle after
the final owner.

`MutableSelectionsCollection['a]` borrows the collection mutably and the display
snapshot immutably for the transaction. `change_with` runs the callback and
checks the nonempty invariant plus debug ordering/resolution invariants. The
lower-level `edit` entry point allows equivalent scoped edits and exposes
`validate` for callers that require those checks. The shortest common lifetime
bounds both borrows. Scalar anchor selections are copied when returning a
pending/newest/oldest selection. Mutation of an optional pending slot uses a
synchronous callback and writes the result back before returning, because V
does not allow taking the address of an optional slot.

## Missing sibling modules

`SnapshotApi` is the typed boundary for MultiBuffer/DisplayMap anchor and
coordinate conversion, anchor comparison, excerpt lookup, block/fold queries,
line expansion, row text layout and tab mapping. `ColumnarRows` supplies the
other file's mutable row-query cache. Defaults fail explicitly when invoked;
they do not synthesize successful native results. `SnapshotHandle.release`
belongs to the supplied snapshot owner. The behavior harness supplies a small
deterministic snapshot implementation to exercise the translated decisions.

## Validation

Validated with unmodified V 0.5.2 at
`ec332e490be962418b1a9fabb43b1f763f8171a1`, using `-ownership -nocache -gc none`.
The full production module builds with `-no-skip-unused -shared`. Ten behavior
groups pass, including generic offset/point resolution, pending and opposite
direction merges, persistent Arc snapshots, collapsed-content expansion,
buffer-removal fallback, callback edits, line mode, columnar hidden-row batches
and final native-handle destruction. The same groups pass AddressSanitizer
with leak detection disabled; this checks invalid memory access and native
resource counts without claiming that every V standard-library allocation is
reclaimed in `-gc none` mode.
