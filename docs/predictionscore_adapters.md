# Prediction scoring adapters

Source: `crates/edit_prediction_metrics/src/prediction_score.rs`, pinned at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 519.

All 20 production functions and every score/input/error declaration are translated. There are no production comments in the source. The implementation retains expected-patch preparation, candidate ordering, cursor metrics, complete-document and excerpt scoring, invalid-patch fallback, multi-document patch matching, path matching, hunk coordinate adjustment, result metadata and default values.

## Executable sibling integrations

- `unifieddiff`: applying patches and locating hunk offsets.
- `patchmetrics`: delta-chrF, exact-line metrics, braces, editable-region checks, whitespace checks, token counts and the existing tokenizer.
- `predictionjumps`: the metrics-specific patch parser, context coverage and patch-location metrics. Its parser is intentionally used instead of `reorderpatch.parse_unified_diff`, which represents a different sibling's patch grammar.
- `keptrate`: retained/deleted/discarded character metrics. Its tokenizer is wired to the executable `patchmetrics.tokenize` implementation by default.
- `editreversal`: history-based reversal scoring, using its existing `Event` and `Engine` contracts. The caller supplies that engine's third-party diff/histogram hooks when nonempty matching history requires them. No reversal result is fabricated when those hooks are absent; the existing explicit missing-hook failure remains visible.

`Services` allows a caller to configure those existing engines without replacing this module's local algorithms. No sibling module was changed.

## Fidelity details

Candidate selection retains Rust's lexicographic ordering by full-precision delta-chrF score, exact-line F1, then jump-line F1. Equal candidates choose the last entry. The comparator implements `f64::total_cmp`, including signed zero and NaN ordering. Context coverage is selected independently by line F1 and then file F1.

An invalid actual patch falls back to the original excerpt only in the source's excerpt branch. Empty/unresolvable context yields zero content metrics unless both patches are blank. Context documents are combined in sorted document-index order, and matching examines one path-prefix component only. Hunk start adjustment preserves the inclusive range-end check and rejects values outside the source's `u32` row conversion. Braces use saturating subtraction.

All `PredictionScore` fields and optionality remain explicit. Count values use V `int`, matching the capacity of V strings/arrays and the existing metrics APIs; cursor offsets/distances use `u64`, preserving unsigned distance without overflow. General serde serialization is a host boundary and must apply the source's optional-field omission/default rules.

## Ownership and validation

`PredictionScoringInput['a]` and `PredictionReversalContext['a]` borrow source strings, expected patches, excerpts and Arc-owned events using current apostrophe lifetimes. Prepared patches own their strings. The score remains an explicit owner (`Owned, IClone`) even though its current fields are value metrics. Results move to callers; strings stored in document maps own their storage.

Behavior tests exercise candidate ties, zero-score kept metrics, absent/empty actual patches, preparation errors and cursor offsets, context routing and fallbacks, hunk integer limits, borrowed path tails, unsigned cursor distances, float ordering and empty-history reversal. Ownership fixtures pair a rejected moved prepared patch and a rejected reference escaping its local Arc owner with a positive live-borrow/clone control. Current V does not reject the indirect borrowed path-tail escape, so that unsupported diagnostic is not claimed as validation evidence; the path API still declares its source lifetime explicitly.
