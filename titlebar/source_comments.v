// SPDX-License-Identifier: GPL-3.0-or-later
module titlebar

// Original comments retained verbatim with pinned Rust source locations.
// Rust line 73
/// A debug action to simulate an update being available to test the update banner UI.
// Rust line 81
/// Switches to the classic, editor-focused panel layout.
// Rust line 83
/// Switches to the agentic panel layout.
// Rust line 196
/// Hides or shows the panel layout actions in the command palette based on
// Rust line 197
/// whether AI is currently disabled.
// Rust line 339
// Hide the project/branch items to make room when the
// Rust line 340
// menu bar is expanded -- except in accessible mode,
// Rust line 341
// where the menu bar is always expanded but those
// Rust line 342
// controls must still remain reachable.
// Rust line 573
/// Returns the worktree to display in the title bar.
// Rust line 574
/// - Prefer the worktree owning the project's active repository
// Rust line 575
/// - Fall back to the first visible worktree
// Rust line 757
// Make up for Tahoe's traffic light buttons having less spacing around them
// Rust line 1021
// When opened from the title bar, focus is on the trigger
// Rust line 1022
// button (not a dock), so `focused_dock` is `None`. That's
// Rust line 1023
// fine — there's no prior dock focus to restore.
