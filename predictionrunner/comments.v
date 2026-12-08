module predictionrunner

// Original production comments from crates/edit_prediction_cli/src/predict.rs.
// If user specified a non-default Zeta2 version, configure raw endpoint.
// ZED_ZETA_MODEL env var is optional.
// Request stashed for batched processing
// A teacher response can parse as text yet describe an invalid edit
// (e.g. an edit span crossing non-contiguous snippets, or a truncated
// span). Record the rejection on the prediction instead of propagating
// it: the raw output is preserved for `parse-output`/inspection, and a
// single bad example no longer aborts an entire (already paid for) batch.
// Request stashed for batched processing
// See `predict_anthropic`: an unparseable/invalid teacher edit is
// recorded as a per-prediction error rather than aborting the batch.
