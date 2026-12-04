// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production-comment ledger from pinned crates/editor/src/display_map/fold_map.rs.
module foldmap

// Rust fold_map.rs:27
// /// Creates an element to represent this fold's placeholder.

// Rust fold_map.rs:29
// /// If true, the element is constrained to the shaped width of an ellipsis.

// Rust fold_map.rs:31
// /// If true, merges the fold with an adjacent one.

// Rust fold_map.rs:33
// /// Category of the fold. Useful for carefully removing from overlapping folds.

// Rust fold_map.rs:35
// /// Text provided by the language server to display in place of the folded range.

// Rust fold_map.rs:36
// /// When set, this is used instead of the default "⋯" ellipsis.

// Rust fold_map.rs:53
// /// Returns a styled `Div` container with the standard fold‐placeholder

// Rust fold_map.rs:54
// /// look (background, hover, active, rounded corners, full size).

// Rust fold_map.rs:55
// /// Callers add children and event handlers on top.

// Rust fold_map.rs:182
// // Ignore any empty ranges.

// Rust fold_map.rs:188
// // For now, ignore any ranges that span an excerpt boundary.

// Rust fold_map.rs:236
// /// Removes any folds with the given ranges.

// Rust fold_map.rs:250
// /// Removes any folds whose ranges intersect the given ranges.

// Rust fold_map.rs:260
// /// Removes any folds that intersect the given ranges and for which the given predicate

// Rust fold_map.rs:261
// /// returns true.

// Rust fold_map.rs:356
// /// Decides where the fold indicators should be; also tracks parts of a source file that are currently folded.

// Rust fold_map.rs:357
// ///

// Rust fold_map.rs:358
// /// See the [`display_map` module documentation](crate::display_map) for more information.

// Rust fold_map.rs:1107
// /// Resets the cursor to the start so it can seek backward again.

// Rust fold_map.rs:1194
// // This code relies on reusing allocations from the Vec<_> - at the time of writing .flatten() prevents them.

// Rust fold_map.rs:1202
// // Skip this edit, it's merged

// Rust fold_map.rs:1205
// // Yield the previous edit

// Rust fold_map.rs:1229
// // This code relies on reusing allocations from the Vec<_> - at the time of writing .flatten() prevents them.

// Rust fold_map.rs:1237
// // Skip this edit, it's merged

// Rust fold_map.rs:1240
// // Yield the previous edit

// Rust fold_map.rs:1485
// /// A chunk of a buffer's text, along with its syntax highlight and

// Rust fold_map.rs:1486
// /// diagnostic status.

// Rust fold_map.rs:1489
// /// The text of the chunk.

// Rust fold_map.rs:1491
// /// The syntax highlighting style of the chunk.

// Rust fold_map.rs:1493
// /// The highlight style that has been applied to this chunk in

// Rust fold_map.rs:1494
// /// the editor.

// Rust fold_map.rs:1496
// /// The severity of diagnostic associated with this chunk, if any.

// Rust fold_map.rs:1498
// /// Whether this chunk of text is marked as unnecessary.

// Rust fold_map.rs:1500
// /// Whether this chunk of text should be underlined.

// Rust fold_map.rs:1502
// /// Whether this chunk of text was originally a tab character.

// Rust fold_map.rs:1504
// /// Whether this chunk of text was originally a tab character.

// Rust fold_map.rs:1506
// /// An optional recipe for how the chunk should be presented.

// Rust fold_map.rs:1508
// /// Bitmap of tab character locations in chunk

// Rust fold_map.rs:1510
// /// Bitmap of character locations in chunk

// Rust fold_map.rs:1512
// /// Bitmap of newline locations in chunk

// Rust fold_map.rs:1522
// /// A recipe for how the chunk should be presented.

// Rust fold_map.rs:1525
// /// The id of the renderer associated with this chunk.

// Rust fold_map.rs:1527
// /// Creates a custom element to represent this chunk.

// Rust fold_map.rs:1529
// /// If true, the element is constrained to the shaped width of the text.

// Rust fold_map.rs:1531
// /// The width of the element, as measured during the last layout pass.

// Rust fold_map.rs:1532
// ///

// Rust fold_map.rs:1533
// /// This is None if the element has not been laid out yet.

// Rust fold_map.rs:1618
// // If we're in a fold, then return the fold's display text and

// Rust fold_map.rs:1619
// // advance the transform and buffer cursors to the end of the fold.

// Rust fold_map.rs:1639
// // When we reach a non-fold region, seek the underlying text

// Rust fold_map.rs:1640
// // chunk iterator to the next unfolded range.

// Rust fold_map.rs:1656
// // Retrieve a chunk from the current location in the buffer.

// Rust fold_map.rs:1662
// // Otherwise, take a chunk from the buffer's text.
