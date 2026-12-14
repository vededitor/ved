// SPDX-License-Identifier: GPL-3.0-or-later
module predictionworddiff

// //! Word-diff utilities for converting unified diffs to word-diff format.
// /// Convert unified diff to word-diff format.
// ///
// /// This transforms line-based diffs into word-level diffs where:
// /// - Deletions are marked with `[-...-]`
// /// - Insertions are marked with `{+...+}`
// // Strip the leading '-' or '+' from each line
// // Header lines (diff --git, index, etc.)
// /// Compute word-level diff between two text blocks.
// ///
// /// Words and whitespace are treated as separate tokens. The output uses:
// /// - `[-...-]` for deleted content
// /// - `{+...+}` for inserted content
// // Split into words while preserving whitespace
// /// Classify a character into one of three token classes:
// /// - 0: identifier (alphanumeric or `_`)
// /// - 1: whitespace
// /// - 2: punctuation (everything else, each character becomes its own token)
// /// Tokenize text into identifier words, whitespace runs, and individual punctuation characters.
// ///
// /// This splitting aligns with the syntactic atoms of source code so that the
// /// LCS-based diff can produce fine-grained, meaningful change regions.
// // Punctuation: each character is a separate token
// // Identifier or whitespace: collect contiguous run of same class
// /// Compute diff operations between two token sequences using `similar`'s Myers diff.
