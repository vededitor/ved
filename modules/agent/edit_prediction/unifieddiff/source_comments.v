// SPDX-License-Identifier: GPL-3.0-or-later
module unifieddiff

// Indexed source comments; V implementations use borrowing lifetimes and owned edit payloads.

// udiff.rs:56
// /// Strip unnecessary git metadata lines from a diff, keeping only the lines

// udiff.rs:57
// /// needed for patch application: path headers (--- and +++), hunk headers (@@),

// udiff.rs:58
// /// and content lines (+, -, space).

// udiff.rs:65
// // Keep path headers, hunk headers, and content lines

// udiff.rs:76
// // Skip garbage lines (diff --git, index, etc.)

// udiff.rs:87
// /// Extract cursor offset from a patch and return `(clean_patch, cursor_offset)`.

// udiff.rs:125
// /// Find all byte offsets where `hunk.context` occurs as a substring of `text`.

// udiff.rs:126
// ///

// udiff.rs:127
// /// If no exact matches are found and the context ends with `'\n'` but `text`

// udiff.rs:128
// /// does not, retries without the trailing newline, accepting only a match at

// udiff.rs:129
// /// the very end of `text`. When this fallback fires, the hunk's context is

// udiff.rs:130
// /// trimmed and its edit ranges are clamped so that downstream code doesn't

// udiff.rs:131
// /// index past the end of the matched region. This handles diffs that are

// udiff.rs:132
// /// missing a `\ No newline at end of file` marker: the parser always appends

// udiff.rs:133
// /// `'\n'` via `writeln!`, so the context can have a trailing newline that

// udiff.rs:134
// /// doesn't exist in the source text.

// udiff.rs:163
// // The replacement text was also written with a

// udiff.rs:164
// // trailing '\n' that corresponds to the phantom

// udiff.rs:165
// // newline we just removed from the context.

// udiff.rs:174
// // Restore if fallback didn't help either.

// udiff.rs:185
// /// Given multiple candidate offsets where context matches, use line numbers to disambiguate.

// udiff.rs:186
// /// Returns the offset that matches the expected line, or None if no match or no line number available.

// udiff.rs:212
// // The builder appends its own line terminators, so tokenize without them.

// udiff.rs:380
// /// Applies a diff to a string and returns the result along with the offset where

// udiff.rs:381
// /// the first hunk's context matched in the original text. This offset can be used

// udiff.rs:382
// /// to adjust cursor positions that are relative to the hunk's content.

// udiff.rs:622
// // Remove trailing newline from the last addition

// udiff.rs:628
// // Remove trailing newline from context (which includes the deletion)

// udiff.rs:635
// // Remove trailing newline from context
