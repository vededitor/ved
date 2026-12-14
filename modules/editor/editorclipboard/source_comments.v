// SPDX-License-Identifier: GPL-3.0-or-later
module editorclipboard

// Preserved production comments from crates/editor/src/clipboard.rs.
// Rust line 6
// /// The number of bytes in this selection.
// Rust line 8
// /// Whether this was a full-line selection.
// Rust line 10
// /// The indentation of the first line when this content was originally copied.
// Rust line 126
// // If the corresponding selection was empty when this slice of the
// Rust line 127
// // clipboard text was written, then the entire line containing the
// Rust line 128
// // selection was copied. If this selection is also currently empty,
// Rust line 129
// // then paste the line before the current line of the buffer.
// Rust line 196
// // When pasting text without metadata (e.g. copied from an
// Rust line 197
// // external editor using multiple cursors) and the number of
// Rust line 198
// // lines matches the number of selections, distribute one
// Rust line 199
// // line per cursor instead of pasting the whole text at each.
// Rust line 241
// //   🤔                 |    ..     | show_in_menu |
// Rust line 242
// // | ..                  |   true        true
// Rust line 243
// // | had_edit_prediction |   false       true
// Rust line 318
// // stop clipboard handling when the snippet is inserted
// Rust line 601
// // We're on the last line without a trailing newline.
// Rust line 602
// // Copy to the end of the line and add a newline afterwards.
// Rust line 733
// /// Returns a filename of the form `image.{extension}` (or `image_{N}.{extension}`
// Rust line 734
// /// if taken) that does not collide with an existing entry in `dir_rel_path`,
// Rust line 735
// /// along with the full path of the candidate file.
// Rust line 753
// /// Whether `text` consists solely of a single URL, as opposed to merely
// Rust line 754
// /// starting with a scheme-like prefix (e.g. a commit message like
// Rust line 755
// /// `editor: Fix ...`, which `url::Url::parse` would accept).
