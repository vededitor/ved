// SPDX-License-Identifier: GPL-3.0-or-later
module whichkey

// Complete production-source comment ledger; inline test comments are excluded.

// Rust source line 1
//! Which-key support for Zed.

// Rust source line 23
/// Shows the bindings that can complete the pending key sequence. Must be bound to a

// Rust source line 24
/// single keystroke.

// Rust source line 73
// Which-key uses GPUI's candidate list as is, on purpose, instead of repeating dispatch rules.

// Rust source line 74
// The list can include a longer chord that can't be typed because a shorter binding for its

// Rust source line 75
// prefix comes later in the keymap. GPUI's shortcut display shows those chords too.

// Rust source line 150
// Hard-coded list of keystrokes to filter out from which-key display

// Rust source line 153
// Modifiers on normal vim commands

// Rust source line 156
// Duplicate keys with "ctrl" held, e.g. "ctrl-w ctrl-a" is duplicate of "ctrl-w a"
