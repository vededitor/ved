// SPDX-License-Identifier: GPL-3.0-or-later
// Verbatim production comment ledger, with original Rust source lines.
module selectionscollection

// Rust line 31
// /// The non-pending, non-overlapping selections.
// Rust line 32
// /// The [SelectionsCollection::pending] selection could possibly overlap these
// Rust line 34
// /// A pending selection, such as when the mouse is being dragged
// Rust line 76
// /// The non-pending, non-overlapping selections. There could be a pending selection that
// Rust line 77
// /// overlaps these if the mouse is being dragged, etc. This could also be empty if there is a
// Rust line 78
// /// pending selection. Returned as selections over Anchors.
// Rust line 83
// /// The non-pending, non-overlapping selections. There could be a pending selection that
// Rust line 84
// /// overlaps these if the mouse is being dragged, etc. This could also be empty if there is a
// Rust line 85
// /// pending selection. Returned as selections over Anchors.
// Rust line 91
// // Mapping the Arc slice would borrow it, whereas indexing captures it.
// Rust line 96
// /// Non-overlapping selections using anchors, including the pending selection.
// Rust line 181
// /// Returns all of the selections, adjusted to take into account the selection line_mode
// Rust line 194
// /// Returns the newest selection, adjusted to take into account the selection line_mode
// Rust line 352
// // Without a pending selection, the first disjoint selection is also the first resolved
// Rust line 353
// // selection, so avoid resolving every selection.
// Rust line 378
// /// Returns a list of (potentially backwards!) ranges representing the selections.
// Rust line 379
// /// Useful for test assertions, but prefer `.all()` instead.
// Rust line 414
// /// Attempts to build a selection in the provided `DisplayRow` within the
// Rust line 415
// /// same range as the provided range of `Pixels`.
// Rust line 416
// /// Returns `None` if the range is not empty but it starts past the line's
// Rust line 417
// /// length, meaning that the line isn't long enough to be contained within
// Rust line 418
// /// part of the provided range.
// Rust line 484
// /// Finds the next columnar selection by walking display rows one at a time
// Rust line 485
// /// so that soft-wrapped lines are considered and not skipped.
// Rust line 1223
// /// Panics if passed selections are not in order
// Rust line 1224
// /// Resolves the anchors to display positions
// Rust line 1256
// /// Resolves the passed in anchors to [`MultiBufferDimension`]s `D`
// Rust line 1257
// /// wrapping around blocks inbetween.
// Rust line 1258
// ///
// Rust line 1259
// /// # Panics
// Rust line 1260
// ///
// Rust line 1261
// /// Panics if passed selections are not in order
// Rust line 1282
// // Without collapsed content, coalescing in buffer point space is equivalent to coalescing in
// Rust line 1283
// // display point space, so skip the per-selection display-coordinate round trip.
// Rust line 1327
// // Transforms `Anchor -> DisplayPoint -> Point -> DisplayPoint -> D`
// Rust line 1328
// // todo(lw): We should be able to short circuit the `Anchor -> DisplayPoint -> Point` to `Anchor -> Point`
// Rust line 1388
// /// Determines whether two selections should be merged into one.
// Rust line 1389
// ///
// Rust line 1390
// /// Two selections should be merged when:
// Rust line 1391
// /// 1. They overlap: the selections share at least one position
// Rust line 1392
// /// 2. They have the same start position: one contains or equals the other
// Rust line 1393
// /// 3. A cursor touches a selection boundary: a zero-width selection (cursor) at the
// Rust line 1394
// ///    start or end of another selection should be absorbed into it
// Rust line 1395
// ///
// Rust line 1396
// /// Note: two selections that merely touch (one ends exactly where the other begins)
// Rust line 1397
// /// but don't share any positions remain separate, see: https://github.com/zed-industries/zed/issues/24748
// Rust line 1400
// // When sorted, `a` starts before or at `b`, so overlap means `b` starts before `a` ends
// Rust line 1406
// // Selections starting at the same position should always merge (one contains the other)
// Rust line 1409
// // A cursor (zero-width selection) touching another selection's boundary should merge.
// Rust line 1410
// // This handles cases like a cursor at position X merging with a selection that
// Rust line 1411
// // starts or ends at X.
