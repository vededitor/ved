// SPDX-License-Identifier: GPL-3.0-or-later
module fuzzymatcher

// Rust source line 12
// TODO:

// Rust source line 13
// Use `Path` instead of `&str` for paths.

// Rust source line 54
/// Filter and score fuzzy match candidates. Results are returned unsorted, in the same order as

// Rust source line 55
/// the input candidates.

// Rust source line 266
// Apply a severe penalty if the case doesn't match.

// Rust source line 267
// This will make the exact matches have higher score than the case-insensitive and the

// Rust source line 268
// path insensitive matches.

// Rust source line 275
// Scale the score based on how deep within the path we found the match.

// Rust source line 283
// Scores only decrease. If we can't pass the previous best, bail

// Rust source line 285
// Ensure that score is non-zero so we use it in the memo table.

// Rust source line 306
// Optimization: can't score better than 1.
