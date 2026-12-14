// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

// Original production comments, in source order; source locations are recorded
// in docs/panegroup_translation.json. Ownership adaptations are documented in V.

// Rust source line 26
/// One or many panes, arranged in a horizontal or vertical axis due to a split.

// Rust source line 27
/// Panes have all their tabs and capabilities preserved, and can be split again or resized.

// Rust source line 28
/// Single-pane group is a regular pane.

// Rust source line 70
// If the pane wasn't found, fall back to splitting the first pane in the tree.

// Rust source line 102
/// Moves active pane to span the entire border in the given direction,

// Rust source line 103
/// similar to Vim ctrl+w shift-[hjkl] motion.

// Rust source line 104
///

// Rust source line 105
/// Returns:

// Rust source line 106
/// - Ok(true) if it found and moved a pane

// Rust source line 107
/// - Ok(false) if it found but did not move the pane

// Rust source line 108
/// - Err(_) if it did not find the pane

// Rust source line 152
/// Returns:

// Rust source line 153
/// - Ok(true) if it found and removed a pane

// Rust source line 154
/// - Ok(false) if it found but did not remove the pane

// Rust source line 155
/// - Err(_) if it did not find the pane

// Rust source line 765
// pane found but this is not the correct axis direction

// Rust source line 774
// pane found and operations already done

// Rust source line 776
// pane found but this is not the correct axis direction

// Rust source line 778
// pane found and this is correct direction

// Rust source line 782
// no pane found

// Rust source line 813
// Don't allow resizing to less than the minimum size, if elements are already too small

// Rust source line 1119
/// Equivalent to ColumnWidths (but in terms of flexes instead of percentages)

// Rust source line 1120
/// For example, flexes "1.33, 1, 1", instead of "40%, 30%, 30%"

// Rust source line 1126
// Track which children are leaf panes (Member::Pane) vs axes (Member::Axis)

// Rust source line 1176
// Math to convert a flex value to a pixel value

// Rust source line 1181
// Don't allow resizing to less than the minimum size, if elements are already too small

// Rust source line 1186
// This is basically a "bucket" of pixel changes that need to be applied in response to this

// Rust source line 1187
// mouse event. Probably a small, fractional number like 0.5 or 1.5 pixels

// Rust source line 1191
// This takes a pixel change, and computes the flex changes that correspond to this pixel change

// Rust source line 1192
// as well as the next one, for some reason

// Rust source line 1200
// Generate the list of flex successors, from the current index.

// Rust source line 1201
// If you're dragging column 3 forward, out of 6 columns, then this code will produce [4, 5, 6]

// Rust source line 1202
// If you're dragging column 3 backward, out of 6 columns, then this code will produce [2, 1, 0]

// Rust source line 1220
// Now actually loop over these, and empty our bucket of pixel changes

// Rust source line 1421
// the overlay has to be painted in origin+1px with size width-1px

// Rust source line 1422
// in order to accommodate the divider between panels
