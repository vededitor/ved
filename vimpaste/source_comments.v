// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comment tokens from pinned paste.rs.
module vimpaste

// Source line 21
/// Pastes text from the specified register at the cursor position.

// Source line 74
// unlike zed, if you have a multi-cursor selection from vim block mode,

// Source line 75
// pasting it will paste it on subsequent lines, even if you don't yet

// Source line 76
// have a cursor there.

// Source line 153
// If vim is in VISUAL LINE mode and the column for the

// Source line 154
// selection's end point is 0, that means that the

// Source line 155
// cursor is at the newline character (\n) at the end of

// Source line 156
// the line. In this situation we'll want to move one

// Source line 157
// position to the left, ensuring we don't join the last

// Source line 158
// line of the selection with the line directly below.

// Source line 200
// Record anchors before applying edits to track pasted text start.

// Source line 201
// anchor_before(start) stays before inserted text (for `[` mark).

// Source line 233
// Set `[` and `]` marks to the pasted text range.

// Source line 255
// in line_mode vim will insert the new text on the next (or previous if before) line

// Source line 256
// and put the cursor on the first non-blank character of the first inserted line (or at the end if the first line is blank).

// Source line 257
// otherwise vim will insert the next text at (or before) the current cursor position,

// Source line 258
// the cursor will go to the last (or first, if is_multiline) inserted character.

