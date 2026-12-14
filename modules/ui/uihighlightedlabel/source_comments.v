// SPDX-License-Identifier: GPL-3.0-or-later
// Production comments from crates/ui/src/components/label/highlighted_label.rs.
module uihighlightedlabel

// Rust line 17
/// Constructs a label with the given characters highlighted.

// Rust line 18
/// Characters are identified by UTF-8 byte position.

// Rust line 41
/// Constructs a label with the given byte ranges highlighted.

// Rust line 42
/// Assumes that the highlight ranges are valid UTF-8 byte positions.

// Rust line 76
/// Truncates the label from the start, keeping the end visible.

// Rust line 82
/// Truncates overflowing text with an ellipsis (`…`) in the middle if needed.

// Rust line 170
// The highlight indices are byte offsets into the label, and every

// Rust line 171
// stand-in is wider in bytes than the character it replaces, so they

// Rust line 172
// have to move with the text. Left alone they would index into the

// Rust line 173
// middle of a character, which panics when the highlight ranges are

// Rust line 174
// built — in release builds too.
