// SPDX-License-Identifier: GPL-3.0-or-later
// Production comments from crates/go_to_line/src/cursor_position.rs.
module cursorposition

// Rust line 29
/// A position in the editor, where user's caret is located at.

// Rust line 30
/// Lines are never zero as there is always at least one line in the editor.

// Rust line 31
/// Characters may start with zero as the caret may be at the beginning of a line, but all editors start counting characters from 1,

// Rust line 32
/// where "1" will mean "before the first character".

// Rust line 164
// Do not write out anything if we have just one empty selection.

// Rust line 178
// Nothing to display.
