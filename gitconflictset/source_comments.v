// SPDX-License-Identifier: GPL-3.0-or-later
module gitconflictset

// Original production comments from the pinned Rust source. Adapted explanations
// accompany the corresponding V logic; this ledger preserves exact provenance.

// Rust source line 93
/// Anchors for one side of a conflict. A non-empty side excludes text typed at

// Rust source line 94
/// its boundaries, while an empty side must be ordered (`start <= end`) and

// Rust source line 95
/// grow around text typed into it, so its anchors use the opposite biases.

// Rust source line 205
// If we see a new conflict marker while already parsing one,

// Rust source line 206
// abandon the previous one and start a new one

// Rust source line 224
// Set ours_end if not already set (would be set if we have base markers)
