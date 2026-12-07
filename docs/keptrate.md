# Prediction kept-rate metrics

All source-local production functions are translated: prefix/suffix optimized
LCS construction, independent one-sided tie breaking for each mask, identifier
unit merging, deletion credit, dirty-final bailout, precision/recall and token
annotation. Counts intentionally use UTF-8 byte lengths, matching Rust's `str.len()`
despite the upstream field names ending in `chars`. The Unicode alphanumeric
table is the existing project table from Rust 1.100 / Unicode 18, including
Alphabetic combining marks, with its MIT attribution retained.

`Engine.tokenize` is the explicit placeholder for the missing sibling tokenizer.
The host must inject that function. Its default fails with a named dependency
error instead of silently changing token boundaries. It returns owned token
snapshots; no additional Rust source is counted for this adapter. Tests inject a
simple rune tokenizer to independently exercise the unit-merging and metric
logic, and exercise generic LCS directly with multiple types.

Arguments borrow strings/arrays and results own annotations. The Rust lifetime
in `analyze_masked_units` becomes an explicit `MaskedUnits['a]` view that borrows
the original comparison units, carrying owned indexes into that storage. Its
`text` access returns a tied borrow. Generic LCS arrays are materialized as owned
snapshots using explicit string clones; the view never outlives the unit owner.

Tests cover exact tie behavior on all binary sequences up to length four,
insertion/deletion/substitution accounting, atomic identifier matching, Unicode
byte counts, threshold boundaries and positive/negative ownership compilation.
