// SPDX-License-Identifier: GPL-3.0-or-later
module workspacedock

// Complete production comment ledger from dock.rs at the pinned Rust revision.

// Rust source line 39
/// The `Focusable::focus_handle` root identifies the panel's subtree for containment checks

// Rust source line 40
/// and must be tracked by the panel's root element. This method returns the handle that should

// Rust source line 41
/// receive focus when the panel is activated, such as a filter, commit, or message editor; it

// Rust source line 42
/// must be a focus-tree descendant of the root or containment checks such as Zen-mode auto-close

// Rust source line 43
/// and toggle-focus will misbehave.

// Rust source line 95
/// Returns metadata describing how to hide this panel's button from the

// Rust source line 96
/// status bar by writing to user settings. Implementors should return

// Rust source line 97
/// `None` if the panel button cannot be hidden through settings.

// Rust source line 127
/// See `Panel::activation_focus_handle`.

// Rust source line 273
/// A container with a fixed [`DockPosition`] adjacent to a certain widown edge.

// Rust source line 274
/// Can contain multiple panels and show/hide itself with all contents.

// Rust source line 673
// Panel was already moved from this dock

// Rust source line 976
/// Panel buttons focus this before dispatching their action. A zoomed panel isn't rendered

// Rust source line 977
/// inside its dock, so the dock's own handle would be outside the frame and the action dropped.

// Rust source line 1110
/// Resizes the active panel and, when this dock is included in

// Rust source line 1111
/// `resize_all_panels_in_dock`, all panels using the same sizing mode.

// Rust source line 1126
/// Resets the active panel and, when this dock is included in

// Rust source line 1127
/// `resize_all_panels_in_dock`, all panels using the same sizing mode.

// Rust source line 1336
// Width and height are always set on the workspace wrapper in

// Rust source line 1337
// render_dock, so fill whatever space the wrapper provides.

// Rust source line 1526
// Include active state in element ID to invalidate the cached

// Rust source line 1527
// tooltip when panel state changes (e.g., via keyboard shortcut)

// Rust source line 1586
// Nothing to do, panel buttons don't depend on the active center item

// Rust source line 1590
// Panel buttons are hidden on a per-panel basis through each panel

// Rust source line 1591
// button's own context menu.
