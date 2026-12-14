// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

// Verbatim production comments from the pinned Rust source.

// Rust source line 50
/// Removes subsequent whitespace characters and double colons from the query, and converts

// Rust source line 51
/// underscores to spaces.

// Rust source line 52
///

// Rust source line 53
/// This improves the likelihood of a match by either humanized name or keymap-style name.

// Rust source line 54
/// Underscores are converted to spaces because `humanize_action_name` converts them to spaces

// Rust source line 55
/// when building the search candidates (e.g. `terminal_panel::Toggle` -> `terminal panel: toggle`).

// Rust source line 146
// One-shot action; there's nothing to reopen.

// Rust source line 390
/// Hit count for each command in the palette.

// Rust source line 391
/// We only account for commands triggered directly via command palette and not by e.g. keystrokes because

// Rust source line 392
/// if a user already knows a keystroke for a command, they are unlikely to use a command palette to look for it.

// Rust source line 505
// this gets called in headless tests where there are no commands loaded

// Rust source line 506
// so we need to return an Option here
