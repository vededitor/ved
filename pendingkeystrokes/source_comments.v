// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comment ledger for crates/which_key/src/pending_keystrokes_indicator.rs.
module pendingkeystrokes

// Rust line 23:
/// A status bar item shown while pending input can complete a multi-stroke key binding.
// Rust line 137:
// Pausing or resuming the timeout also notifies observers, so close a hover-opened
// Rust line 138:
// popover early only when the pending keys change. A keyboard-opened popover stays open
// Rust line 139:
// while any input is pending, even if an unmatched key resolves one chord and starts
// Rust line 140:
// another.
// Rust line 242:
// Only the highest-precedence binding counts, so user overrides can disable the shortcut.
// Rust line 274:
// Inactive workspaces in the same window keep their indicators alive. Storing the
// Rust line 275:
// subscription in element state ensures only the rendered indicator intercepts input.
