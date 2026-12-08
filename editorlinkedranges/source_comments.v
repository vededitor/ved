// SPDX-License-Identifier: GPL-3.0-or-later
module editorlinkedranges

// Exact production comments from crates/editor/src/linked_editing_ranges.rs.

// Rust line 13
/// Ranges are non-overlapping and sorted by .0 (thus, [x + 1].start > [x].end must hold)

// Rust line 28
// None of the linked ranges contains `anchor`.

// Rust line 46
// TODO do not refresh anything at all, if the settings/capabilities do not have it enabled.

// Rust line 93
// Find the range containing our current selection.

// Rust line 94
// We might not find one, because the selection contains both the start and end of the contained range

// Rust line 95
// (think of selecting <`html>foo`</html> - even though there's a matching closing tag, the selection goes beyond the range of the opening tag)

// Rust line 96
// or the language server may not have returned any ranges.

// Rust line 105
// Now link every range as each-others sibling.

// Rust line 165
/// Accumulates edits destined for linked editing ranges, for example, matching

// Rust line 166
/// HTML/JSX tags, across one or more buffers. Edits are stored as anchor ranges

// Rust line 167
/// so they track buffer changes and are only resolved to concrete points at

// Rust line 168
/// apply time.

// Rust line 176
/// Queries the editor's linked editing ranges for the given anchor range and, if any

// Rust line 177
/// are found, records them paired with `text` for later application.

// Rust line 195
/// Resolves all stored anchor ranges to points using the current buffer snapshot,

// Rust line 196
/// sorts them, and applies the edits.

// Rust line 201
/// Like [`apply`](Self::apply), but empty ranges (where start == end) are

// Rust line 202
/// expanded one character to the left before applying. For context, this

// Rust line 203
/// was introduced in order to be available to `backspace` so as to delete a

// Rust line 204
/// character in each linked range even when the selection was a cursor.
