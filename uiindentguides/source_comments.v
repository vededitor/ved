// SPDX-License-Identifier: GPL-3.0-or-later
module uiindentguides

// Exact comment inventory from the pinned Rust production source.
/// Represents the colors used for different states of indent guides.
/// The color of the indent guide when it's neither active nor hovered.
/// The color of the indent guide when it's hovered.
/// The color of the indent guide when it's active.
/// Returns the indent guide colors that should be used for panels.
/// Horizontal offset that lines an indent guide up with the icon column of a
/// standard [`ListItem`](crate::ListItem)-based row.
/// Sets a horizontal offset applied to every guide, used to line the guides
/// up with the icon column of the list's rows. Ignored when a custom render
/// function is set via [`Self::with_render_fn`], which is responsible for its
/// own positioning.
/// Sets the callback that will be called when the user clicks on an indent guide.
/// Sets the function that computes indents for uniform list decoration.
/// Sets a custom callback that will be called when the indent guides need to be rendered.
/// Parameters for rendering indent guides.
/// The calculated layouts for the indent guides to be rendered.
/// The size of each indentation level in pixels.
/// The height of each item in pixels.
/// Represents a rendered indent guide with its visual properties and interaction areas.
/// The bounds of the rendered indent guide in pixels.
/// The layout information for the indent guide.
/// Indicates whether the indent guide is currently active.
/// Can be used to customize the hitbox of the indent guide,
/// if this is set to `None`, the bounds of the indent guide will be used.
/// Represents the layout information for an indent guide.
/// The starting position of the indent guide, where x is the indentation level
/// and y is the starting row.
/// The length of the indent guide in rows.
/// Indicates whether the indent guide continues beyond the visible bounds.
/// Implements the necessary functionality for rendering indent guides inside a uniform list.
// Check if we have entries after the visible range,
// if so extend the visible range so we can fetch a trailing indent,
// which is needed to compute indent guides correctly.
/// Implements the necessary functionality for rendering indent guides inside a sticky items.
// If the hovered hitbox has changed, we need to re-paint the indent guides.
