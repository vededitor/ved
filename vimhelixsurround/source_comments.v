// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelixsurround

// Rust line 30
/// The delimiter ranges of the pair surrounding the cursor: a literal search

// Rust line 31
/// for an explicit pair character, or the tree-sitter based closest pair for

// Rust line 32
/// 'm', matching `mim`/`mam`.

// Rust line 66
/// Anchor a pre-edit selection so it survives the surround edits with its

// Rust line 67
/// direction intact, the way Helix maps selections through a transaction.

// Rust line 85
/// One end of a selection that `ms` surrounds, resolved after the edit.

// Rust line 87
/// Anchors around the pre-edit offset: everything inserted there ends up

// Rust line 88
/// between them.

// Rust line 91
/// The length of the text requested at this offset that belongs before

// Rust line 92
/// the edge.

// Rust line 108
// The multi buffer does not always grow by the requested amount: the

// Rust line 109
// editor can be read-only, or an excerpt can end at the insertion

// Rust line 110
// point. Only move over text that was actually inserted.

// Rust line 136
// The sort is stable, so insertions at the same offset keep the

// Rust line 137
// order they were pushed in.

// Rust line 156
/// ms - Add surrounding characters around selection.

// Rust line 166
// The length of the text requested so far at each insertion

// Rust line 167
// point. Keyed by the position in the source buffer: offsets on

// Rust line 168
// both sides of an excerpt boundary can map to the same source

// Rust line 169
// position, and the multi buffer coalesces their insertions.

// Rust line 177
// Like Helix, the new selection covers the surrounded text

// Rust line 178
// including the added delimiters, so that surrounds compose and

// Rust line 179
// `i`/`a` land outside the pair. When two selections touch, the

// Rust line 180
// closing delimiter of the first and the opening delimiter of the

// Rust line 181
// second are inserted at the same offset, so no anchor can end up

// Rust line 182
// between them. Instead, each edge records how much of the text

// Rust line 183
// requested at its offset was pushed before it.

// Rust line 210
/// mr - Replace innermost surrounding pair containing the cursor.

// Rust line 241
/// md - Delete innermost surrounding pair containing the cursor.
