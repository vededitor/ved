// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production comment ledger for the pinned Rust source.
module editpredictiontypes

/// Represents a predicted cursor position after an edit is applied.
///
/// Since the cursor may be positioned inside newly inserted text that doesn't
/// exist in the original buffer, we store an anchor (which points to a position
/// in the original buffer, typically the start of an edit) plus an offset into
/// the inserted text.
/// An anchor in the original buffer. If the cursor is inside an edit,
/// this points to the start of that edit's range.
/// Offset from the anchor into the new text. If the cursor is inside
/// inserted text, this is the offset within that insertion. If the cursor
/// is outside any edit, this is 0.
/// Creates a predicted cursor position at an exact anchor location (offset = 0).
/// The display mode used when showing an edit prediction to the user.
/// Used for metrics tracking.
// TODO: Find a better home for `Direction`.
//
// This should live in an ancestor crate of `editor` and `edit_prediction`,
// but at time of writing there isn't an obvious spot.
/// Edits within the buffer that requested the prediction
/// Jump to a different file from the one that requested the prediction
/// The provider doesn't support data collection.
/// Data collection is enabled.
/// Data collection is disabled or unanswered.
/// Returns edits updated based on user edits since the old snapshot. None is returned if any user
/// edit is not a prefix of a predicted insertion.
