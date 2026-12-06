// SPDX-License-Identifier: GPL-3.0-or-later
module cursorexcerpt

// Original production comments from the pinned Rust source.
// Rust line 7
/// Computes a cursor excerpt as the largest linewise symmetric region around

// Rust line 8
/// the cursor that fits within an 8192-token budget. Returns the point range,

// Rust line 9
/// byte offset range, and the cursor offset relative to the excerpt start.

// Rust line 41
/// Expands symmetrically from cursor, one line at a time, alternating down then up.

// Rust line 42
/// Returns (start_row, end_row, remaining_tokens).

// Rust line 88
/// Typical number of string bytes per token for the purposes of limiting model input. This is

// Rust line 89
/// intentionally low to err on the side of underestimating limits.

// Rust line 100
/// Computes the byte offset ranges of all syntax nodes containing the cursor,

// Rust line 101
/// ordered from innermost to outermost. The offsets are relative to

// Rust line 102
/// `excerpt_offset_range.start`.

// Rust line 136
/// Expands context by first trying to reach syntax boundaries,

// Rust line 137
/// then expanding line-wise only if no syntax expansion occurred.

// Rust line 148
// Phase 1: Try to expand to containing syntax boundaries, picking the largest that fits.

// Rust line 178
// Phase 2: Only expand line-wise if no syntax expansion occurred.

// Rust line 189
/// Returns an iterator of (start_row, end_row) for successively larger syntax nodes

// Rust line 190
/// containing the given row range. Smallest containing node first.

// Rust line 208
// Skip nodes that don't extend beyond our range.

// Rust line 213
// Skip if same as last returned (some nodes have same span).

// Rust line 225
/// Expands line-wise with a bias toward one direction.

// Rust line 226
/// Returns (start_row, end_row, remaining_tokens).

// Rust line 244
// Try preferred direction first.

// Rust line 293
/// Estimates token count for rows in range [start_row, end_row).
