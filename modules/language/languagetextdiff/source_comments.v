module languagetextdiff

// Original Rust production comments, with exact source-line attribution.
// Rust line 9
/// Computes a diff between two strings, returning a unified diff string.
// Rust line 14
/// Computes a diff between two strings, returning a unified diff string with
// Rust line 15
/// hunk headers adjusted to reflect the given starting line numbers (zero-indexed).
// Rust line 25
/// Computes a diff between two strings, returning a unified diff string with
// Rust line 26
/// hunk headers adjusted to reflect the given starting line numbers (zero-indexed),
// Rust line 27
/// and a configurable number of context lines around changes.
// Rust line 35
// The builder appends its own line terminators, so tokenize without them.
// Rust line 48
/// A unified diff builder that applies line number offsets to hunk headers.
// Rust line 156
/// Computes a diff between two strings, returning a vector of old and new row
// Rust line 157
/// ranges.
// Rust line 167
/// Computes a diff between two strings, returning a vector of edits.
// Rust line 168
///
// Rust line 169
/// The edits are represented as tuples of byte ranges and replacement strings.
// Rust line 170
///
// Rust line 171
/// Internally, this function first performs a line-based diff, and then performs a second
// Rust line 172
/// word-based diff within hunks that replace small numbers of lines.
// Rust line 177
/// Computes word-level diff ranges between two strings.
// Rust line 178
///
// Rust line 179
/// Returns a tuple of (old_ranges, new_ranges) where each vector contains
// Rust line 180
/// the byte ranges of changed words in the respective text.
// Rust line 218
/// Computes character-level diff between two strings.
// Rust line 219
///
// Rust line 220
/// Usually, you should use `text_diff`, which performs a word-wise diff.
// Rust line 253
/// Computes a diff between two strings, using a specific language scope's
// Rust line 254
/// word characters for word-level diffing.
