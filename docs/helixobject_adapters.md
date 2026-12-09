# Helix text-object adapter

Rank 897 translates the complete production section of
`crates/vim/src/helix/object.rs` at the selection's pinned revision.

`VimObject.to_helix_object` preserves every supported variant and the
`ignore_punctuation` flag for words/subwords. The three dispatch methods preserve
the source's cursor calculation, current AnyPair selection exception, unsupported
object error, direction, and `around` argument. `RangeResult` is the allocation-free
representation of an optional copyable display-point range.

`BoundaryHost` is the typed attachment point for sibling display-map movement and
Helix immediate/fuzzy/nearest-pair boundary implementations. The source delegates
those algorithms to other modules; this port does the same without fabricating
their results. `DisplaySnapshot` owns its text and identifies a native complete
display snapshot. Its text accessor returns an explicitly lifetime-bound borrow.
The external adapter must preserve folds, wraps, and editor movement semantics.

Behavior tests check all thirteen mappings, unsupported variants, forward/reversed
and collapsed selections, AnyPair's selection exception, empty range results,
direction and punctuation flags, and operation order before conversion errors.
Imported controls check a live named borrow and rejection of a moved snapshot.
