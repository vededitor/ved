# Excerpt ranges translation

Pinned source: `crates/zeta_prompt/src/excerpt_ranges.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (rank 781).

The production port keeps all three editable expansion phases, every legacy
budget combination, binary-search row lookup, saturating subtraction, minimum
one-token line cost, adjacent syntax-boundary deduplication and the rule that
successful syntax context expansion suppresses subsequent linewise expansion.
Inputs use immutable V references, matching Rust `&str` and `&[Range<usize>]`;
returned ranges and `ExcerptRanges` implement `Owned, IClone`, retaining Rust's move-only default and explicit clone operations despite their scalar offsets.
Internal row pairs remain copyable, matching Rust `(u32, u32)` tuples. No source text is retained or
cloned. Offsets count UTF-8 bytes and use V's nonnegative native string-index
representation (`int`). Public signed budget and cursor inputs reject negative
values, which cannot be represented by the original Rust `usize` API.

`adapters.v` provides the sibling `estimate_tokens` boundary with exactly the
existing `zetaprompt/formats.v` rule, `bytes / 3`, plus scalar Rust-style
saturating/minimum/maximum helpers. No native service is required. This avoids
pulling unrelated prompt-generation modules into the independent production
build. Original production comments appear at the corresponding V logic.

Focused behavior tests cover Unicode byte offsets, zero and empty budgets,
symmetric ordering, unaffordable lines, syntax deduplication, context phase
selection, and all legacy optional ranges. Imported ownership fixtures verify
that moved source strings and arrays cannot be borrowed again, while repeated
calls can safely borrow retained inputs.
