// SPDX-License-Identifier: GPL-3.0-or-later
module textpatch

// Rust source line 99
// Push the old edit if its new end is before the new edit's old start.

// Rust source line 120
// Push the new edit if its old end is before the old edit's new start.

// Rust source line 141
// If we still have edits by this point then they must intersect, so we compose them.

// Rust source line 236
/// Returns the edit that touches the given old position.

// Rust source line 237
///

// Rust source line 238
/// An edit is considered to touch the given old position if edit.old.start <= old <= edit.old.end (note, inclusive on the right).

// Rust source line 239
///

// Rust source line 240
/// If there are no edits touching the given old position, an empty edit with appropriate (empty) old and new ranges is returned.
