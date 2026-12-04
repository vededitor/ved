// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comment ledger for the pinned source; adapted comments also accompany the algorithms.
module keystrokeinput

// Rust source line 13
/// Starts recording keystrokes

// Rust source line 15
/// Stops recording keystrokes

// Rust source line 17
/// Clears the recorded keystrokes

// Rust source line 52
/// The sequence of close keystrokes being typed

// Rust source line 56
/// In order to support inputting keystrokes that end with a prefix of the

// Rust source line 57
/// close keybind keystrokes, we clear the close keystroke capture info

// Rust source line 58
/// on a timeout after a close keystroke is pressed

// Rust source line 59
///

// Rust source line 60
/// e.g. if close binding is `esc esc esc` and user wants to search for

// Rust source line 61
/// `ctrl-g esc`, after entering the `ctrl-g esc`, hitting `esc` twice would

// Rust source line 62
/// stop recording because of the sequence of three escapes making it

// Rust source line 63
/// impossible to search for anything ending in `esc`

// Rust source line 182
/// Interrupt the capture of close keystrokes, but do not clear the close keystrokes

// Rust source line 183
/// from the input

// Rust source line 330
// The reason we use the real modifiers from the window instead of the keystroke's modifiers

// Rust source line 331
// is that for keystrokes like `ctrl-$` the modifiers reported by keystroke is `ctrl` which

// Rust source line 332
// is wrong, it should be `ctrl-shift`. The window's modifiers are always correct.

// Rust source line 440
// in tests, we just need a simple bool that is toggled on start and stop recording

// Rust source line 444
// however, in the real world, checking if the inner focus handle is focused

// Rust source line 445
// is a much more reliable check, as the intercept keystroke handlers are installed

// Rust source line 446
// on focus of the inner focus handle, thereby ensuring our recording state does

// Rust source line 447
// not get de-synced

