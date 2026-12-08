// SPDX-License-Identifier: GPL-3.0-or-later
module togglebuttongroup

// Production commentary retained from the pinned source. Rust type links refer
// to the corresponding V declarations in this module.
/// The position of a [`ToggleButton`] within a group of buttons.
/// The toggle button is one of the leftmost of the group.
/// The toggle button is one of the rightmost of the group.
/// The toggle button is one of the topmost of the group.
/// The toggle button is one of the bottommost of the group.
/// Creates an icon-only toggle, using `label` as its accessible name.
/// Makes the button group size itself to fit the content of the buttons,
/// rather than filling the full width of its parent.
///
/// Icon-only buttons use the group's button height as their width.
/// Sets the tab index for the toggle button group.
/// The tab index is set to the initial value provided, then the
/// value is incremented by the number of buttons in the group.
