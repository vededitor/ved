# Patch metrics (top400 rank 323)

The source is `crates/edit_prediction_metrics/src/patch_metrics.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

All 24 production functions are translated: classification counts, precision/recall/F1, optimized delta-chrF, whitespace collapse, changed-region extraction, n-grams and signed deletion tokens, delimiter imbalance, exact changed-line bags, isolated whitespace detection, cursor exemption, editable-region proxy, token-change counts and text reconstruction. The test-only reference implementation and inline test modules are excluded from production.

Count maps use explicit `Counts implements Owned` and `CountsDelta implements Owned` wrappers, with independent `IClone` support. Their arguments and string/array arguments are borrowed. This enforces Rust HashMap moves even where standalone map-return inference does not classify a map as owning. Returned maps, rune arrays, strings and token arrays are independent owners. Aggregate source data uses the owning `reorderpatch` payloads; source comments have an indexed preservation ledger.

`adapters.v` supplies the unavailable sibling `patch` parser and `tokenize` implementation. The parser retains the metrics sibling's distinct header detection/discard behavior. Tokenization handles identifier case boundaries, underscore runs, newline and whitespace runs, and ordered multi-character punctuation. Unicode classes use V's UTF-8 tables. Tokens own explicit copies because their joined input buffers are temporary; this replaces Rust's scoped borrowed token slices without extending a reference beyond its owner.

The `similar::TextDiff` dependency is represented by a local exact LCS edit script in `diff_tokens`. It preserves inserted/deleted token counts and coalesces adjacent changes into replacement operations. Ties between equally long common subsequences can choose different matching positions than the external library; only token counts are consumed by this source. Time and auxiliary memory are O(old_tokens × new_tokens), unlike the external implementation's optimized algorithm. All logic in `patch_metrics.rs` retains its order and formulas.

Validation: `TMPDIR="$PWD/build/tmp" build/toolchain/v/v -ownership -no-skip-unused -cc gcc -gc none patchmetrics/metrics_test.v` passed all nine behavioral groups with unmodified V 0.5.2 revision `10f53cd38904cc5eb2ff11ca76832c90cccb1443`.

Whitespace-only changes use Unicode White_Space, including NBSP and EM SPACE, and the cursor-row exemption applies to those lines. The updated owning-count negative fixture rejects reuse after transfer.
