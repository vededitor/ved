// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelixpaste

// Rust line 11
/// Pastes text from the specified register at the cursor position.

// Rust line 60
// TODO: vim paste calls take_forced_motion here, but I don't know what that does

// Rust line 61
// (none of the other helix_ methods call it)

// Rust line 83
// The clipboard can have multiple selections, and there can

// Rust line 84
// be multiple selections. Helix zips them together, so the first

// Rust line 85
// clipboard entry gets pasted at the first selection, the second

// Rust line 86
// entry gets pasted at the second selection, and so on. If there

// Rust line 87
// are more clipboard selections than selections, the extra ones

// Rust line 88
// don't get pasted anywhere. If there are more selections than

// Rust line 89
// clipboard selections, the last clipboard selection gets

// Rust line 90
// pasted at all remaining selections.

// Rust line 99
// Helix doesn't care about the head/tail of the selection.

// Rust line 100
// Pasting before means pasting before the whole selection.

// Rust line 117
// In Helix, a single-point cursor is "on top" of a

// Rust line 118
// character, and pasting after means after that character.

// Rust line 119
// At line end this means the next line. But on an empty

// Rust line 120
// line there is no character, so paste at the cursor.
