// SPDX-License-Identifier: GPL-3.0-or-later
module vimnormal

// Indexed production-comment ledger from the pinned Rust source.

// source-comment:39
/// Inserts text after the cursor.

// source-comment:41
/// Inserts text before the cursor.

// source-comment:43
/// Inserts at the first non-whitespace character.

// source-comment:45
/// Inserts at the end of the line.

// source-comment:47
/// Inserts a new line above the current line.

// source-comment:49
/// Inserts a new line below the current line.

// source-comment:51
/// Inserts an empty line above without entering insert mode.

// source-comment:53
/// Inserts an empty line below without entering insert mode.

// source-comment:55
/// Inserts at the previous insert position.

// source-comment:57
/// Joins the current line with the next line.

// source-comment:59
/// Joins lines without adding whitespace.

// source-comment:61
/// Deletes character to the left.

// source-comment:63
/// Deletes character to the right.

// source-comment:65
/// Deletes using Helix-style behavior.

// source-comment:67
/// Collapse the current selection

// source-comment:69
/// Changes from cursor to end of line.

// source-comment:71
/// Deletes from cursor to end of line.

// source-comment:73
/// Yanks (copies) the selected text.

// source-comment:75
/// Yanks the entire line.

// source-comment:77
/// Yanks from cursor to end of line.

// source-comment:79
/// Toggles the case of selected text.

// source-comment:81
/// Converts selected text to uppercase.

// source-comment:83
/// Converts selected text to lowercase.

// source-comment:85
/// Applies ROT13 cipher to selected text.

// source-comment:87
/// Applies ROT47 cipher to selected text.

// source-comment:89
/// Toggles comments for selected lines.

// source-comment:91
/// Toggles block comments for selected lines.

// source-comment:93
/// Shows the current location in the file.

// source-comment:95
/// Undoes the last change.

// source-comment:97
/// Redoes the last undone change.

// source-comment:99
/// Undoes all changes to the most recently changed line.

// source-comment:101
/// Go to tab page (with count support).

// source-comment:103
/// Go to previous tab page (with count support).

// source-comment:105
/// Goes to the previous reference to the symbol under the cursor.

// source-comment:107
/// Goes to the next reference to the symbol under the cursor.

// source-comment:492
// Can't do anything for text objects, Ignoring

// source-comment:496
// Exit temporary normal mode (if active).

// source-comment:566
// Can't do anything for namespace operators. Ignoring

// source-comment:590
// Can't do anything with change/delete/yank/surrounds and text objects. Ignoring

// source-comment:609
// If vim is in temporary mode and the motion being used is

// source-comment:610
// `EndOfLine` ($), we'll want to disable clipping at line ends so

// source-comment:611
// that the newline character can be selected so that, when moving

// source-comment:612
// back to visual mode, the cursor will be placed after the last

// source-comment:613
// character and not before it.

// source-comment:833
// If this is an insert after a selection to the end of the line, the

// source-comment:834
// cursor needs to be bumped back, because it'll be at the start of the

// source-comment:835
// *next* line.

// source-comment:940
// 2J joins two lines together (same as J or 1J)

// source-comment:1083
// We need to use `text.chars().count()` instead of `text.len()` here as

// source-comment:1084
// `len()` counts bytes, not characters.
