# Default Vim digraph data

Pinned source: `crates/vim/src/digraph/default.rs`, rank 432, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The full 1,363-entry constant table is translated without sorting, deduplication,
or character normalization. Both input characters and the output Unicode code
point retain their exact numeric scalar values, including NUL, control codes,
aliases and presentation-form ligatures. The original attribution comment is
preserved. This Rust source has no functions: its translation map describes a
constant declaration and does not invent source function coverage.

Rust's immutable static borrowed slice becomes an immutable fixed V array of
copyable scalar triples. `default_at` and `lookup` return scalar copies. They
cannot mutate or free the static table. `new_table` is a small compatibility
adapter for consumers requiring an owned vector; `DigraphTable` moves under
`-ownership`, and `values['a]` returns a named borrow tied to that owner.
The vector is retained by an Arc owner so returned borrows also pass the
compiler's destructor-aware escape checks. An explicit clone makes independent
vector storage. An initial plain-array accessor exposed a compiler escape-check
gap; the final Arc-backed accessor is covered by an expected rejection.

Validation compares every translated triple against the pinned Rust source and
checks a separately calculated whole-table checksum, order, aliases, bounds and
unique input pairs. Ownership fixtures exercise a moved snapshot and an escaped
borrow, with a positive control retaining the owner. No missing external module
functions are required by the original constant table.
