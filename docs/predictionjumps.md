# Edit prediction jump metrics

Translated from `crates/edit_prediction_metrics/src/jumps.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`, rank 598. All 22 production functions and the production comment inventory are mapped in `predictionjumps_translation.json`. Source license: GPL-3.0-or-later.

The port preserves deletion anchors, insertion neighbors, inclusive saturated relevance windows, exact-anchor recall, greedy ordered matching, set unions, and single-component path normalization. Row collections are owned V maps; explicit sorted keys reproduce BTreeSet matching order. Strings, arrays and maps move under V ownership; independent copies use IClone. The returned path tail has a named lifetime tied to its borrowed input.

`patch_adapter.v` supplies the missing sibling Patch/PatchLine parser from the same pinned source (not an additional ranked completion). It preserves the parser behavior used here, including Rust LF/CRLF handling, Unicode whitespace, abbreviated hunk ranges and file prefix rules. ClassificationMetrics is the sibling value shape. No network, editor runtime, or native service is required for these metrics.

Validation includes all 13 upstream jump cases, saturation, garbage records, change-only files, empty ranges, normalization collisions, generic set duplicates and parser boundaries. Imported ownership fixtures check retained borrowed slices and cloning, moved Excerpt rejection, and rejection of a path tail escaping its local owner. Use `V_COMPILER=.../v_ownership python3 scripts/validate_top800_after400_batch10.py ../upstream-zed --module predictionjumps --sanitizers`.
