module gpuianchored

/// The state that the anchored element element uses to track its children.
/// An anchored element that can be used to display UI that
/// will avoid overflowing the window bounds.
/// anchored gives you an element that will avoid overflowing the window bounds.
/// Its children should have no margin to avoid measurement issues.
/// Sets which corner of the anchored element should be anchored to the current position.
/// Sets the position in window coordinates
/// (otherwise the location the anchored element is rendered is used)
/// Places the element next to `target`, with the element's [`Anchored::anchor`] corner
/// on `corner` of `target`. For example, a submenu puts its top-left corner on its row's
/// top-right corner. Use this instead of [`Anchored::position`].
///
/// If the element doesn't fit in the window, it moves to the other side of `target`, as
/// long as that side fits better. A submenu moves from the right of its row to the left,
/// and a dropdown moves from below its button to above. The offset flips with it.
/// [`AnchoredFitMode::SwitchAnchor`] has no effect here.
/// Offset the final position by this amount.
/// Useful when you want to anchor to an element but offset from it, such as in PopoverMenu.
/// Sets the position mode for this anchored element. Local will have this
/// interpret its [`Anchored::position`] or [`Anchored::attach`] target as
/// relative to the parent element. While Window will have it interpret the
/// position as relative to the window.
/// Snap to window edge instead of switching anchor corner when an overflow would occur.
/// Snap to window edge and leave some margins.
// Compare against the window edges, not the snap margin, so an element that
// already fits doesn't move. The client inset doesn't count as room either,
// since on Linux it's the window's transparent shadow.
// Snap the horizontal edges of the anchored element to the horizontal edges of the window if
// its horizontal bounds overflow, aligning to the left if it is wider than the limits.
// Snap the vertical edges of the anchored element to the vertical edges of the window if
// its vertical bounds overflow, aligning to the top if it is taller than the limits.
/// Which side of a box `anchor` is on along `axis`. `Less` is left or top, `Equal` is the
/// center, and `Greater` is right or bottom.
/// Which algorithm to use when fitting the anchored element to be inside the window.
/// Snap the anchored element to the window edge.
/// Snap to window edge and leave some margins.
/// Switch which corner anchor this anchored element is attached to.
/// Which algorithm to use when positioning the anchored element.
/// Position the anchored element relative to the window.
/// Position the anchored element relative to its parent.
