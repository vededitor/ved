// SPDX-License-Identifier: GPL-3.0-or-later
module keptrate

// Original production comment inventory; comments also accompany the ported logic.

// Rust line 22
/// Characters newly introduced by the candidate

// Rust line 24
/// Characters newly introduced by the reference

// Rust line 26
/// Characters from `base` that are deleted by the candidate.

// Rust line 28
/// Characters from `base` that are deleted by the reference.

// Rust line 30
/// Candidate new characters that are also present in the reference.

// Rust line 32
/// Base characters deleted by both the candidate and the reference.

// Rust line 34
/// Candidate new characters that are not kept in the reference.

// Rust line 36
/// Candidate characters treated as unchanged context

// Rust line 38
/// Fraction of candidate edit characters that match the reference edit.

// Rust line 39
///

// Rust line 40
/// This includes both kept newly introduced characters and correctly

// Rust line 41
/// deleted base characters.

// Rust line 43
/// Fraction of reference edit characters covered by the candidate edit.

// Rust line 44
///

// Rust line 45
/// This includes both kept newly introduced characters and correctly

// Rust line 46
/// deleted base characters.

// Rust line 48
/// Per-token classification for candidate tokens.

// Rust line 56
/// Fill masks over `a` and `b` using one-sided LCS tie-breaking for each side

// Rust line 57
/// while sharing a single DP table construction.
