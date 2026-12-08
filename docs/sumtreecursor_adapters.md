# Persistent tree cursor translation

This module translates the complete production `crates/sum_tree/src/cursor.rs`
inventory recorded in `sumtreecursor_translation.json`, including iterator,
filtered cursor, all three seek accumulator implementations, and `End`. Every
original production comment is preserved alongside the translated code.

Rust associated item, summary, context, and dimension types are explicit V type
parameters. Function tables supply cloning, summary addition, dimension addition,
and target comparison. They do not perform cursor traversal. The V cursor retains
the bounded ancestor stack, subtree pruning, forward/backward positions, seek
bias, peeking, slice aggregation, and distinct summary dimensions from the source.
The ordinary iterator also preserves the source's restart after an exhausted
stack and its conservative lower size hint.

The existing sibling `sumtree` module keeps its node representation private.
`Tree` is a narrow immutable node adapter using a local copy of the real
`sync.arc.Arc` owner bridge from `sumtree/ownership.v`, with attribution and unique
`CursorStrong`/`CursorArcSlot`/`CursorArcBox` names. It does not import the older
module, avoiding unrelated generic cursor-name collisions in combined builds. Builders accept leaf items and their summaries;
whole subtrees are shared while partially selected items are cloned. The join
builder groups shared parts with at most twelve children per node. It supplies
the sibling append boundary needed by slices without changing the older tree
translation. Integrating the private sibling representation can replace this
adapter while retaining the cursor algorithms.

The public `TreeCursor`, stack entries, and iterators use explicit `'a` and `'b`
lifetimes for tree and context borrows. The caller constructs a cursor with a
borrowed struct literal, then calls `initialize`:

```v
mut cursor := sumtreecursor.TreeCursor[int, int, int, int]{
    tree: &tree
    cx: &cx
    ops: operations
    dimension: dimension
}
cursor.initialize()
```

This split preserves the source constructor's initialization logic and makes
both loans visible to the current compiler. A generic factory returning the same
borrowed aggregate loses its source-loan metadata in current upstream V, allowing
moves of the referenced tree. This module therefore exposes no such factory.
`TreeIter[T,S]{tree: &tree}` and `FilteredTreeCursor` use the same direct-literal
pattern, followed by `initialize`. Cursor state cloning uses `clone_from` into a
directly borrowed destination, with the source tree, context and operation tables;
it copies the stack, dimension and traversal flags without concealing loans in a
returned aggregate.

Cursors and iterators implement real `Drop` cleanup for their owned traversal
state. The current compiler consequently requires an item borrow to remain within
the cursor's scope as well as the underlying tree's scope. This is more
conservative than Rust's tree-only item lifetime; advancing the cursor still does
not invalidate an item, and the positive fixture exercises that use. `start`
borrows the cursor's dimension. Tree clones share the same Arc allocation; none
of these cursor borrows transfers ownership or retains another Arc owner.

Nine negative fixtures reject escaping item/start/iterator/filter references,
escaping directly constructed and copied cursors, moving a borrowed tree or
context, and reuse of a moved tree. Each fixture asserts its specific ownership
diagnostic on the actual failing operation. The positive imported control keeps
an item across cursor advancement. A one-slot positions array avoids constructing
an invalid default value of an arbitrary owning dimension before initialization.

V's explicit tagged accumulator implements Rust's unit, slice, and summary
strategies; no-op hooks correspond to the source's empty implementations.
Skipping an empty slice leaf leaves the same empty sequence that sibling append
would produce. The test suite covers boundary biases and zero-width items,
cross-leaf peeking, both traversal directions, subtree sharing, filtering,
alternative dimensions, and iterator edge cases. Imported fixtures check real
shared ownership and reject moved tree use and escaping borrowed items.
