module licensedetection

// Original Rust production comments, with exact source-line attribution.
// Rust line 20
/// Matches the most common license locations, with US and UK English spelling.
// Rust line 69
/// These are SPDX identifiers for the licenses, except for BSD, where the variants are not
// Rust line 70
/// distinguished.
// Rust line 99
// TODO: Consider using databake or similar to not parse at runtime.
// Rust line 135
/// Indicates that matching `text` is optional. Skipping `match_any_chars` is conditional on
// Rust line 136
/// matching `text`.
// Rust line 138
/// Indicates the number of characters that can be skipped before matching `text`.
// Rust line 140
/// The text to match, may be empty.
// Rust line 144
/// Lines that start with "-- " begin a `PatternPart`. `-- 1..10` specifies `match_any_chars:
// Rust line 145
/// 1..10`. `-- 1..10 optional:` additionally specifies `optional: true`. It's a parse error for a
// Rust line 146
/// line to start with `--` without matching this format.
// Rust line 147
///
// Rust line 148
/// Text that does not have `--` prefixes participate in the `text` field and are canonicalized by
// Rust line 149
/// lowercasing, replacing all runs of whitespace with a single space, and otherwise only keeping
// Rust line 150
/// ascii alphanumeric characters.
// Rust line 202
/// Checks a pattern against text by iterating over the pattern parts in reverse order, and checking
// Rust line 203
/// matches with the end of a prefix of the input. Assumes that `canonicalize_license_text` has
// Rust line 204
/// already been applied to the input.
// Rust line 258
/// Canonicalizes license text by removing all non-alphanumeric characters, lowercasing, and turning
// Rust line 259
/// runs of whitespace into a single space. Unicode alphanumeric characters are intentionally
// Rust line 260
/// preserved since these should cause license mismatch when not within a portion of the license
// Rust line 261
/// where arbitrary text is allowed.
// Rust line 355
// resolve symlinks so that the file size from metadata is correct
// Rust line 389
/// Answers false until we find out it's open source
