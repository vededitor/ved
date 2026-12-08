# Prediction scoring CLI (rank 415)

This translation covers all 13 production functions and 10 production comment
tokens in `crates/edit_prediction_cli/src/score.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Behavior and ownership

`run_scoring` preserves the missing-prediction/provider condition, prediction
execution, score progress, prompt validation, teacher editable-region cleanup,
expected-patch preparation and context-dependent fallback. It moves an explicit
clone of the example, options and service table into a V background worker,
then waits for its result before replacing the example's scores. The worker
retains cursor information, edit history and log probabilities. Prediction
parsing failure remains an absent actual patch. The additional `score_snapshot`
entry point exposes the owned worker boundary.

Context filtering clones only retained excerpts and omits empty files. Context
construction retains the cursor excerpt's saturating row range and removes the
project path component from retrieved excerpts. The coverage-only path selects
by total floating-point order of line F1 followed by file F1, including signed
zeros and NaNs, and retains the later value on a complete tie.

Report output preserves optional QA/cursor/wrong-region columns, the 20-row
limit, verbose reporting, skipped-row count, averages, pooled metric counts,
optional precision/recall/F1 lines, coverage-only output and patch-only token
percentiles. Token totals are paired before sorting. Retrieved-context byte
counts enter the summary once per example, not once per prediction. The
existing `predictionmetrics` module supplies summary aggregation and JSON field
omission rules. JSON output is pretty-printed and preserves file creation/write
error context. Pure text renderers make the printed reports inspectable.

Owned input strings, arrays and options have explicit clone points; report and
filter operations borrow their inputs. UTF-8 truncation retains the source's
byte-limit and valid-boundary requirements.

## External integration boundaries

The external example/prompt/spec/provider structures have typed local adapters
containing every field used by this source. `ScoringServices` declares the
sibling prediction runner, teacher-region extractor, expected-patch preparer,
prediction parser, scoring engine, context coverage engine and retrieved-context
budget policy. These are injectable callbacks. An uninstalled computational
adapter returns a named error or panics at its required call boundary; the
optional progress sink defaults to no output. No source-local computation is a
placeholder. A live application can connect the existing sibling modules and
its GPUI progress sink without changing the translated decisions.

## Checks

Ten behavior groups exercise both upstream tests and added worker/ownership
boundaries: filtered and limited byte accounting, paired token totals,
percentile rounding, context path/row handling, teacher markers, missing
prediction behavior, actual cursor and probability forwarding, expected-patch
fallback and errors, coverage ordering, report limits/columns, coverage output
and JSON creation. Imported ownership controls verify borrowed input reuse and
reject reuse of a consumed example. The batch receipt records the actual
unmodified compiler, shared-library build and sanitizer results.
