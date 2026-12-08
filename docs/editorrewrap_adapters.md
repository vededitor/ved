# Editor rewrap adapters

Source: `crates/editor/src/rewrap.rs`, pinned at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 434.

All ten production functions and all production comments are represented. The editor method remains a complete local algorithm: cursor selection expansion, scope/comment classification, regex-prefix handling, paragraph and indentation partitioning, overlap filtering, language policy, prefix stripping, block-delimiter reconstruction, wrap-width selection, diff policy, anchor generation and one final edit transaction. Only the buffer/language/regex/diff/framework calls that originate in other modules are host operations.

`Host` must bind all queries to the immutable snapshot returned by `snapshot_text`. It supplies selection snapshots, language settings/scope, indentation, regex matching, `text_diff_with_options`, anchors and the final edit transaction. The source's error-and-skip path for inconsistent line prefixes is retained; it calls `log_error` and continues with other ranges. A native host must use its exact text-diff algorithm, not a full-replacement approximation. The behavioral fixture uses a full replacement only as an observable test backend.

## Unicode and wrapping

The pinned Cargo.lock identifies `unicode-segmentation` **1.13.3** and `unicode-script` **0.5.8**, both using Unicode **17.0.0**. Grapheme boundaries use the existing translated `textrope.grapheme_boundaries` implementation. `script_tables.v` includes exactly the 33 Han, Tangut and Yi script ranges extracted from unicode-script 0.5.8; the accompanying MIT license is retained. This includes Unicode 17 additions and excludes holes, Hiragana, Katakana and Hangul as the Rust predicate does.

The tokenizer explicitly implements `Owned`, preserving Rust's move-only iterator despite containing only borrowed/scalar fields. It owns its cursor state and borrows the original UTF-8 text through an apostrophe lifetime. Returned token spans borrow that same text. Nonbreaking U+00A0/U+2007/U+202F stay within words. An ideograph absorbs one immediately following punctuation grapheme from the exact source list. Combining marks, emoji ZWJ sequences and regional-indicator pairs remain extended graphemes.

The tokenizer step and editor rewrap method delegate to ordinary functions so their temporary boundary arrays, snapshots and edit collections receive automatic scope cleanup. The pinned compiler otherwise looks up receiver-method cleanup using a different module qualification from its checker. Snapshot helpers similarly keep temporary owned text within ordinary-function scopes. Public APIs, named lifetimes and source algorithms remain unchanged, with no manual destruction or compiler patches.

The pinned Rust loop retains the first `split_word_bound_indices` item at offset zero and never advances it while accumulating a run. The translation preserves the resulting behavior, including Latin punctuation remaining attached to words. It does not replace that behavior with a different word tokenizer.

Prefix width counts Unicode scalar values with tabs expanded at the current column. Body width counts graphemes, exactly as the source does. Whitespace collapsing preserves the first whitespace grapheme; explicit preservation retains newlines and inline runs. Long words remain indivisible.

The sibling `util::RangeExt` implementation was checked at the pinned revision: previous inclusive ranges overlap a new `start..end` query iff `previous.start < end && start <= previous.end`. This includes the original single-row edge behavior. The regex `find_map` also stops at the first regex with any match, even when that match starts after byte zero.

Behavior tests cover those Unicode and width rules, paragraph expansion, language gates, comment/indent boundaries, block delimiters, regex match order, prefix failures, edit anchors and diff configuration. Ownership fixtures cover consumed wrap input, reuse of a moved tokenizer and a reference escaping its local Arc-owned edit, with live borrowed iterator and shared edit positive controls.

The cleanup distinction can be inspected in the pinned V [checker qualification](https://github.com/vlang/v/blob/2ca397c45647f94f834dc5397c6f2c1c253552e0/vlib/v/types/checker.v#L7233) and [C backend qualification](https://github.com/vlang/v/blob/2ca397c45647f94f834dc5397c6f2c1c253552e0/vlib/v/gen/c/fn.v#L2683).
