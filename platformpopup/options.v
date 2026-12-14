// Zed crates/gpui/src/platform/popup.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module platformpopup

// Options for a parent-anchored popup window such as a menu, dropdown, context menu or tooltip.
//
// A popup is placed relative to an anchor rectangle on its parent window rather than at an
// absolute screen position. The platform resolves the final position, so this works both on
// systems where the compositor owns window placement (Wayland) and on platforms with absolute
// coordinates.
//
// The popup's size comes from WindowOptions.window_bounds, whose
// origin is ignored. All coordinates are in logical pixels.
pub struct Rect {
pub:
	x f64
	y f64
	width f64
	height f64
}
pub struct Point {
pub:
	x f64
	y f64
}
pub struct PopupOptions {
pub:
	// The window the popup is anchored to.
	parent u64
	// The rectangle the popup is positioned relative to, in the parent window's coordinate
	// space (the same space element bounds are in). For example, a dropdown menu uses the
	// bounds of the button that opened it.
	anchor_rect Rect
	// Which point of anchor_rect the popup is anchored to.
	anchor PopupAnchor
	// The direction in which the popup extends away from the anchor point. A dropdown that
	// drops below its button anchors to PopupAnchor.bottom_left with a gravity of
	// PopupGravity.bottom_right so it grows down and to the right.
	gravity PopupGravity
	// How the platform may adjust the popup if the requested placement would put it off-screen.
	constraint_adjustment u32
	// An additional offset applied to the popup after anchoring.
	offset Point
	// Whether the popup should take an explicit input grab.
	//
	// Grabbing popups behave like menus: they take keyboard focus and are dismissed when the
	// user clicks outside of them or presses a dismissing key. Use it for menus and comboboxes,
	// not for tooltips or other passive popups.
	//
	// A grab must be requested while the triggering input is still active, in practice the
	// press of the mouse button that opens the popup. Open grabbing popups from a mouse-down
	// handler rather than a click handler, otherwise the grab is refused.
	//
	// Automatic dismissal only covers input aimed at other applications. A click elsewhere in
	// your own application still reaches it as usual, so closing the popup in that case is up
	// to you. Nested grabbing popups must be closed in the reverse order they were opened.
	grab bool
}
// The point of the anchor rectangle that a popup is anchored to.
pub enum PopupAnchor {
	// Anchor to the center of the anchor rectangle.
	center
	// Anchor to the center of the top edge.
	top
	// Anchor to the center of the bottom edge.
	bottom
	// Anchor to the center of the left edge.
	left
	// Anchor to the center of the right edge.
	right
	// Anchor to the top-left corner.
	top_left
	// Anchor to the bottom-left corner.
	bottom_left
	// Anchor to the top-right corner.
	top_right
	// Anchor to the bottom-right corner.
	bottom_right
}
// The direction in which a popup extends away from its anchor point.
// For instance, a gravity of PopupGravity.bottom_right places the popup below and to the
// right of the anchor point.
pub enum PopupGravity {
	// The popup is centered over the anchor point.
	center
	// The popup extends upwards from the anchor point.
	top
	// The popup extends downwards from the anchor point.
	bottom
	// The popup extends to the left of the anchor point.
	left
	// The popup extends to the right of the anchor point.
	right
	// The popup extends up and to the left.
	top_left
	// The popup extends down and to the left.
	bottom_left
	// The popup extends up and to the right.
	top_right
	// The popup extends down and to the right.
	bottom_right
}
// How a popup may be adjusted by the platform if the requested placement would put it
// off-screen. If no flags are set, the popup is placed exactly as requested and may be
// clipped.
// The popup may be slid horizontally to stay on-screen.
pub const slide_x = u32(1)
// The popup may be slid vertically to stay on-screen.
pub const slide_y = u32(2)
// The popup's anchor and gravity may be flipped horizontally to stay on-screen.
pub const flip_x = u32(4)
// The popup's anchor and gravity may be flipped vertically to stay on-screen.
pub const flip_y = u32(8)
// The popup may be shrunk horizontally to stay on-screen.
pub const resize_x = u32(16)
// The popup may be shrunk vertically to stay on-screen.
pub const resize_y = u32(32)

// Returned when the current platform has no native popup implementation yet.
//
// Native popups are separate from GPUI's in-window popovers, which are drawn as elements inside
// an existing window. A caller that wants a popup on every platform should treat this error as
// a cue to fall back to that in-window rendering (V UI).
pub struct PopupNotSupportedError {
	Error
}
pub fn (e PopupNotSupportedError) msg() string { return 'popups are not supported on this platform' }
pub fn (e PopupNotSupportedError) code() int { return 0 }
