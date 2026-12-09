// SPDX-License-Identifier: GPL-3.0-or-later
module predictionexample

/// The full content of the file where an edit is being predicted, and the

/// actual cursor offset.

/// The input and expected output from the edit prediction model.

/// The actual predictions from the model.

/// The scores, for how well the actual predictions match the expected

/// predictions.

/// QA evaluation results for each prediction (indexed parallel to `predictions`).

/// The Zed version used to generate this example.

/// The application state used to process this example.

// For DPO

/// Construct an `ActualCursor` from a cursor offset within the new editable region.

///

/// - `path`: file path the cursor is in

/// - `editable_region_cursor_offset`: byte offset of the cursor within the new editable region text

/// - `new_editable_region`: the full new editable region text (after marker removal)

/// - `content`: the full file content (before the edit)

/// - `editable_region_byte_offset`: byte offset where the editable region starts in `content`

/// - `editable_region_start_line`: 0-based line number where the editable region starts in `content`

// Defensive: a malformed/edge-case cursor offset must never panic and

// abort an (expensive) batch run. Clamp into range and snap down to a

// char boundary before slicing.

// git@github.com:owner/repo.git

// http://github.com/owner/repo.git
