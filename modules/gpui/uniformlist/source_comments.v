// SPDX-License-Identifier: Apache-2.0
module uniformlist

// Exact production comments retained with their pinned Rust source locations.

// Rust source line 1.
//! A scrollable list of elements with uniform height, optimized for large lists.

// Rust source line 2.
//! Rather than use the full taffy layout system, uniform_list simply measures

// Rust source line 3.
//! the first element and then lays out all remaining elements in a line based on that

// Rust source line 4.
//! measurement. This is much faster than the full layout system, but only works for

// Rust source line 5.
//! elements with uniform height.

// Rust source line 18.
/// uniform_list provides lazy rendering for a set of items that are of uniform height.

// Rust source line 19.
/// When rendered into a container with overflow-y: hidden and a fixed (or max) height,

// Rust source line 20.
/// uniform_list will only render the visible subset of items.

// Rust source line 57.
/// A list element for efficiently laying out and displaying a list of uniform-height elements.

// Rust source line 71.
/// Frame state used by the [UniformList].

// Rust source line 77.
/// A handle for controlling the scroll position of a uniform list.

// Rust source line 78.
/// This should be stored in your view and passed to the uniform_list on each frame.

// Rust source line 82.
/// Where to place the element scrolled to.

// Rust source line 85.
/// Place the element at the top of the list's viewport.

// Rust source line 87.
/// Attempt to place the element in the middle of the list's viewport.

// Rust source line 88.
/// May not be possible if there's not enough list items above the item scrolled to:

// Rust source line 89.
/// in this case, the element will be placed at the closest possible position.

// Rust source line 91.
/// Attempt to place the element at the bottom of the list's viewport.

// Rust source line 92.
/// May not be possible if there's not enough list items above the item scrolled to:

// Rust source line 93.
/// in this case, the element will be placed at the closest possible position.

// Rust source line 95.
/// If the element is not visible attempt to place it at:

// Rust source line 96.
/// - The top of the list's viewport if the target element is above currently visible elements.

// Rust source line 97.
/// - The bottom of the list's viewport if the target element is above currently visible elements.

// Rust source line 104.
/// The item index to scroll to

// Rust source line 106.
/// The scroll strategy to use

// Rust source line 108.
/// The offset in number of items

// Rust source line 118.
/// Size of the item, captured during last layout.

// Rust source line 120.
/// Whether the list was vertically flipped during last layout.

// Rust source line 125.
/// The size of the item and its contents.

// Rust source line 127.
/// The size of the item.

// Rust source line 129.
/// The size of the item's contents, which may be larger than the item itself,

// Rust source line 130.
/// if the item was bounded by a parent element.

// Rust source line 135.
/// Create a new scroll handle to bind to a uniform list.

// Rust source line 145.
/// Scroll the list so that the given item index is visible.

// Rust source line 146.
///

// Rust source line 147.
/// This uses non-strict scrolling: if the item is already fully visible, no scrolling occurs.

// Rust source line 148.
/// If the item is out of view, it scrolls the minimum amount to bring it into view according

// Rust source line 149.
/// to the strategy.

// Rust source line 159.
/// Scroll the list so that the given item index is at scroll strategy position.

// Rust source line 160.
///

// Rust source line 161.
/// This uses strict scrolling: the item will always be scrolled to match the strategy position,

// Rust source line 162.
/// even if it's already visible. Use this when you need precise positioning.

// Rust source line 172.
/// Scroll the list to the given item index with an offset in number of items.

// Rust source line 173.
///

// Rust source line 174.
/// This uses non-strict scrolling: if the item is already visible within the offset region,

// Rust source line 175.
/// no scrolling occurs.

// Rust source line 176.
///

// Rust source line 177.
/// The offset parameter shrinks the effective viewport by the specified number of items

// Rust source line 178.
/// from the corresponding edge, then applies the scroll strategy within that reduced viewport:

// Rust source line 179.
/// - `ScrollStrategy::Top`: Shrinks from top, positions item at the new top

// Rust source line 180.
/// - `ScrollStrategy::Center`: Shrinks from top, centers item in the reduced viewport

// Rust source line 181.
/// - `ScrollStrategy::Bottom`: Shrinks from bottom, positions item at the new bottom

// Rust source line 191.
/// Scroll the list so that the given item index is at the exact scroll strategy position with an offset.

// Rust source line 192.
///

// Rust source line 193.
/// This uses strict scrolling: the item will always be scrolled to match the strategy position,

// Rust source line 194.
/// even if it's already visible.

// Rust source line 195.
///

// Rust source line 196.
/// The offset parameter shrinks the effective viewport by the specified number of items

// Rust source line 197.
/// from the corresponding edge, then applies the scroll strategy within that reduced viewport:

// Rust source line 198.
/// - `ScrollStrategy::Top`: Shrinks from top, positions item at the new top

// Rust source line 199.
/// - `ScrollStrategy::Center`: Shrinks from top, centers item in the reduced viewport

// Rust source line 200.
/// - `ScrollStrategy::Bottom`: Shrinks from bottom, positions item at the new bottom

// Rust source line 215.
/// Check if the list is flipped vertically.

// Rust source line 220.
/// Get the index of the topmost visible child.

// Rust source line 230.
/// Checks if the list can be scrolled vertically.

// Rust source line 239.
/// Whether the list is scrolled to the end, or `None` if the list is

// Rust source line 240.
/// not scrollable.

// Rust source line 251.
/// Scroll to the bottom of the list.

// Rust source line 433.
// is the selected item above/below currently visible items

// Rust source line 467.
// Nearest, but the item is visible -> no scroll is required

// Rust source line 574.
/// A decoration for a [`UniformList`]. This can be used for various things,

// Rust source line 575.
/// such as rendering indent guides, or other visual effects.

// Rust source line 577.
/// Compute the decoration element, given the visible range of list items,

// Rust source line 578.
/// the bounds of the list, and the height of each item.

// Rust source line 617.
/// Selects a specific list item for measurement.

// Rust source line 623.
/// Sets the sizing behavior, similar to the `List` element.

// Rust source line 629.
/// Sets the horizontal sizing behavior, controlling the way list items laid out horizontally.

// Rust source line 630.
/// With [`ListHorizontalSizingBehavior::Unconstrained`] behavior, every item and the list itself will

// Rust source line 631.
/// have the size of the widest item and lay out pushing the `end_slot` to the right end.

// Rust source line 648.
/// Adds a decoration element to the list.

// Rust source line 678.
/// Track and render scroll state of this list with reference to the given scroll handle.

// Rust source line 685.
/// Sets whether the list is flipped vertically, such that item 0 appears at the bottom.

// Rust source line 698.
// Handle case where list is initially flipped.
