// SPDX-License-Identifier: Apache-2.0
module gpuidebugoverlay

// Original production comments retained with source positions.

// Source line 1
//! A developer overlay that paints frame-time statistics directly into the

// Source line 2
//! scene, bypassing layout, text, and view invalidation entirely (to avoid

// Source line 3
//! infinitely triggering new frames).

// Source line 21
/// Returns the next mode in the Hidden → FrameTime → Detailed cycle.

// Source line 31
/// The number of most recent draw durations retained for percentile statistics.

// Source line 36
/// Glyph advance and line advance, in font cells.

// Source line 39
/// Padding between the panel edge and the text, in font cells.

// Source line 41
/// Margin between the panel and the window corner, in font cells.

// Source line 43
/// Side of one square font cell, in logical pixels.

// Source line 77
/// Clears the draw-duration samples, restarting the percentile window.

// Source line 78
/// The total frame count is left untouched.

// Source line 102
// Ensure at least one physical pixel per cell so the text stays legible

// Source line 103
// at fractional downscale factors.

// Source line 136
// Merge horizontal runs of lit cells into single quads.

// Source line 174
// Past five digits the count would break the column

// Source line 175
// alignment, so it saturates instead.

// Source line 181
// Labels are padded to a uniform width so the fixed-width

// Source line 182
// durations start in the same column on every line.

// Source line 195
/// Formats as `abc.d MS`, right-aligned in room for three integer digits and

// Source line 196
/// one decimal (padded with spaces, not zeroes), so stacked readouts align.

// Source line 231
/// Returns the 5x7 bitmap for the given character, one `u8` of column bits per

// Source line 232
/// row with the most significant of the 5 bits leftmost. Only the characters

// Source line 233
/// used by the overlay's readouts are defined.
