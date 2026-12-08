# Relative path ownership translation

Pinned source: `crates/path/src/rel_path.rs`, rank 485, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The module implements normalized cross-platform relative paths, Unix/Windows
separator handling, parent rejection, component-aware comparison, path metadata,
joins, prefix/suffix operations, extension edits, double-ended component and
ancestor iterators, serialization and shared ownership conversions.

`RelPathBuf` owns its string. `RelPath['a]` and both iterators hold a named borrow
of the original string plus byte ranges; they do not allocate independent path
buffers. `as_unix_str` and `as_std_path` return borrowed string ranges. `text`
explicitly creates an owned copy when needed. `RelPathCow['a]` distinguishes the
borrowed normalization fast path from owned normalization output and transfers
that owner in `into_owned`. The owned branch conservatively retains the input's
lifetime until conversion to an independent buffer. Arc conversions use real
`sync.arc.Arc` owners, and repeated `empty_arc` calls clone the same immutable
process-wide empty allocation.

The static empty-path helper returns an owned empty V buffer; borrowed views are
then obtained from it explicitly. Components yield borrowed `RelPath` views
instead of Rust's borrowed `str` so their origin remains visible in V's type.
`display` returns an owned string snapshot. Comparator logic uses bytewise
first-difference scanning with the same slash-first ranking as Rust; this
preserves ordering without the Rust-specific `u128` chunk optimization.

`PathStyle` and `AbsPathBuf` are typed placeholders for missing sibling path
types. Absolute-path joining preserves the supplied base and the normalized
relative path. Native filesystem calls are not performed by this source.
V's JSON and UTF-8 standard-library adapters handle string deserialization and
Unicode validity. Rust test-support-only helpers remain excluded from production
coverage, as in the repository inventory.

Behavior tests exercise normalization, rooted/escaping path rejection, borrowed
views and iterators, dotfiles, extension updates, component ordering, JSON,
Unicode and actual shared-owner identity. Imported ownership fixtures reject
reuse after move and verify borrowing plus explicit owned copies.

The current unmodified V compiler does not reject an owner move solely because
an implicit method call returned a named-lifetime `RelPath` value. The API uses
the exact lifetime form documented by V, but callers must retain the owner
through every view access. Keeping an explicit `borrowed := &owner` handle makes
the owner loan visible to this compiler; the negative `borrow_move` fixture
checks that supported form. The accepted implicit-call reproducer and compiler
revision are recorded in `docs/top800_after400_batch13_relpath_loan_limit.md`.
