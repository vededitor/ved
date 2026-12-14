# Map lookup lint translation

All sixteen production functions are translated, including condition and local
matching, closure-excluding traversal, purity, immutable alias resolution,
definition-resolved conversions, Clippy delegation, collection detection and
diagnostic text. No source-local predicate is stubbed.

The missing rustc/Clippy boundary is a typed, immutable `Context` snapshot.
It owns its expression arena and resolved definition table; functions borrow the
context and carry copyable expression indices rather than raw HIR pointers.
When supplied, `children` lists all HIR traversal edges in visit order.
Otherwise the visitor follows the named operands, including call arguments,
branch bodies and match arms. Blocks still need explicit children. The visitor
skips closures and stops at the first matching insert. Supply `immutable_alias` only for
immutable local initializers, `side_effects` Clippy's side-effect classification,
and type/trait IDs the resolved rustc identities. Valid snapshots are acyclic and
indices must reference the same context. The host is responsible for supplying
these fields, translating source spans and delivering returned diagnostics.

`spanless_equal` provides structural comparison for the normalized arena, including
resolved binding, associated-function and method identities. `symbol` contains a
normalized operator/field/path component; the adapter must preserve these fields
and the ordered operand/child lists consistently within a snapshot. The
comparison checks branch conditions, initializers and ordered arms and visits
each pair of expression indices at most once. It does not substitute name matching for a
resolved trait conversion. External implementations with a richer HIR can replace
this typed equality boundary with Clippy's `SpanlessEq`.

Owned-key conversions are peeled without allocating a second AST. The mutable
`Conversion` flag carries Rust's `&mut bool` across the helper calls; it records
whether the diagnostic must explain the additional allocation on hits.
