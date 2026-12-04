// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comment ledger for pinned crates/vim/src/normal/repeat.rs.
module vimrepeat

// Rust source line 17
/// Repeats the last change.
// Rust source line 19
/// Ends the repeat recording.
// Rust source line 21
/// Toggles macro recording.
// Rust source line 23
/// Replays the last recorded macro.
// Rust source line 29
// skip so that we don't leave the character palette open
// Rust source line 145
// The `globals.dot_replaying = false` is a fail-safe to ensure that
// Rust source line 146
// this value is always reset, in the case that the focus is moved
// Rust source line 147
// away from the editor, effectively preventing the `EndRepeat`
// Rust source line 148
// action from being handled.
// Rust source line 292
// Dot repeat always uses the recorded register, ignoring any "X
// Rust source line 293
// override, as the register is an inherent part of the recorded action.
// Rust source line 294
// For numbered registers, Neovim increments on each dot repeat so after
// Rust source line 295
// using `"1p`, using `.` will equate to `"2p", the next `.` to `"3p`,
// Rust source line 296
// etc..
// Rust source line 368
// insert internally uses repeat to handle counts
// Rust source line 369
// vim doesn't treat 3a1 as though you literally repeated a1
// Rust source line 370
// 3 times, instead it inserts the content thrice at the insert position.
// Rust source line 383
// if we came from insert mode we're just doing repetitions 2 onwards.
