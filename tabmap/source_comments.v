// SPDX-License-Identifier: GPL-3.0-or-later
module tabmap

// Production source comments. V uses two u64 halves for each u128 mask and
// compacts its mutable work array in place; retained views use owned storage.

// Source line 14.
// Handles a tab width <= 128

// Source line 18.
/// Keeps track of hard tabs in a text buffer.

// Source line 19.
///

// Source line 20.
/// See the [`display_map` module documentation](crate::display_map) for more information.

// Source line 77.
// Expand each edit to include the next tab on the same line as the edit,

// Source line 78.
// and any subsequent tabs on that line that moved across the tab expansion

// Source line 79.
// boundary.

// Source line 80.
//

// Source line 81.
// This is necessary because a tab's display width depends on its column

// Source line 82.
// position: it expands to fill up to the next tab stop. When an edit

// Source line 83.
// shifts text on a line, any tab character after the edit may now render

// Source line 84.
// at a different width even though the tab byte itself wasn't touched.

// Source line 85.
// Additionally, tabs beyond `max_expansion_column` are rendered as a

// Source line 86.
// single space instead of expanding to the next tab stop. An edit that

// Source line 87.
// shifts a tab across that boundary changes its display width, so the

// Source line 88.
// edit must cover it. We scan forward from the edit end to the end of

// Source line 89.
// the line, extending the edit to include the first subsequent tab (whose

// Source line 90.
// rendered width may have changed) and the last tab that crossed the

// Source line 91.
// expansion boundary (transitioning between expanded and non-expanded).

// Source line 166.
// Combine any edits that overlap due to the expansion.

// Source line 169.
// This code relies on reusing allocations from the Vec<_> - at the time of writing .flatten() prevents them.

// Source line 176.
// Skip this edit, it's merged

// Source line 179.
// Yield the previous edit

// Source line 213.
/// The maximum column up to which a tab can expand.

// Source line 214.
/// Any tab after this column will not expand.

// Source line 432.
/// Expands the tabs between the cursor's position and `column`. `tab_count`

// Source line 433.
/// and `expanded_tab_len` carry the tabs already passed on this row, so the

// Source line 434.
/// same cursor can be advanced to a later column of the row.

// Source line 443.
// we only ever act on a single row at a time

// Source line 444.
// so the main difference is that other layers build a transform sumtree, and can then just run through that

// Source line 445.
// we cant quite do this here, as we need to work with the previous layer chunk to understand the tabs of the corresponding row

// Source line 446.
// we can still do forward searches for this though, we search for a row, then traverse the column up to where we need to be

// Source line 488.
// Calculate how much we want to expand this tab stop (into spaces)

// Source line 491.
// Increment tab count

// Source line 493.
// The count of how many spaces we've added to this line in place of tab bytes

// Source line 496.
// The count of bytes at this point in the iteration while considering tab_count and previous expansions

// Source line 499.
// Did we expand past the search target?

// Source line 502.
// We expanded past the search target, so need to account for the offshoot

// Source line 513.
// otherwise we only want to move the cursor collapse column forward

// Source line 531.
/// Maps `FoldPoint`s to `TabPoint`s, reusing the scan over the fold chunks

// Source line 532.
/// across calls. It is most efficient when points are supplied in

// Source line 533.
/// non-decreasing order; a point before the previous one is still mapped

// Source line 534.
/// correctly, at the cost of an extra seek.

// Source line 546.
/// Resets the cursor to the start so it can seek backward again.

// Source line 561.
// Scanning over the rows in between is cheaper than seeking

// Source line 562.
// the fold chunks, as long as the target row is nearby.

// Source line 682.
// region: iteration state

// Source line 689.
// endregion: iteration state

// Source line 775.
// Fast path: no tabs in the remaining chunk, return it directly

// Source line 809.
// Split at the next tab position

// Source line 858.
/// Chunk

// Source line 859.
/// last tab position iterated through

// Source line 861.
/// Whether a seek moved past the end of the row it started on, which only

// Source line 862.
/// happens for columns beyond the end of the row.

// Source line 908.
/// Moves to the start of the row that is `row_delta` rows below the current

// Source line 909.
/// one, pulling at most `max_chunks` new chunks. Returns false if that row

// Source line 910.
/// was not reached, in which case the cursor must be repositioned with

// Source line 911.
/// `seek_to`.

// Source line 941.
// `seek_forward` relies on every remaining tab being at or after the chunk position.

// Source line 972.
/// distance: length to move forward while searching for the next tab stop
