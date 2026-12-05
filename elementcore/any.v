// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/gpui/src/element.rs.
module elementcore

// Preserved source documentation for the translated declarations in this file.
/// A dynamically typed element that can be used to store any element type.
/// Boxes `element` into an `AnyElement`, erasing its concrete type.
///
/// This always allocates and always adds a level of boxing, even when `element` is
/// already an [`AnyElement`], which would nest one `AnyElement` inside another. Call
/// [`Element::into_any`] instead; it skips the wrapper for `AnyElement` itself.
/// Attempt to downcast a reference to the boxed element to a specific type.
/// Request the layout ID of the element stored in this `AnyElement`.
/// Used for laying out child elements in a parent element.
/// Prepares the element to be painted by storing its bounds, giving it a chance to draw hitboxes and
/// request autoscroll before the final paint pass is confirmed.
/// Paints the element stored in this `AnyElement`.
/// Performs layout for this element within the given available space and returns its size.
/// Prepaints this element at the given absolute origin.
/// If any element in the subtree beneath this element is focused, its FocusHandle is returned.
/// Performs layout on this element in the available space, then prepaints it at the given absolute origin.
/// If any element in the subtree beneath this element is focused, its FocusHandle is returned.
/// The empty element, which renders nothing.

// A single owned, stable allocation replaces ArenaBox's frame-lifetime box.
// Element and State already erase their concrete types, so a second virtual
// ElementObject interface would add no information. Drawable owns all phases.
pub struct AnyElement implements Owned, Drop {
mut:
	objects []Drawable
}

pub fn new_please_call_into_any_to_avoid_double_box(element Element) AnyElement {
	return AnyElement{ objects: [drawable(element)] }
}

pub fn (element &'a AnyElement) downcast_mut['a](key TypeKey) ?AnyElementBorrow['a] {
	inner := &element.objects[0].elements[0]
	if key.matches_element(inner) {
		return AnyElementBorrow['a]{ owner: element, refs: [&element.objects[0].elements[0]] }
	}
	return none
}

pub fn (element &AnyElement) phase() DrawPhaseKind { return element.objects[0].phase() }

pub fn (mut element AnyElement) request_layout(mut window Window, mut app App) u64 {
	return element.objects[0].request_layout(mut window, mut app)
}

pub fn (mut element AnyElement) prepaint(mut window Window, mut app App) ?FocusHandle {
	focus_assigned := window.host.focus_id() != none
	element.objects[0].prepaint(mut window, mut app)
	if !focus_assigned {
		if focus_id := window.host.focus_id() { return app.focus_handles.for_id(focus_id) }
	}
	return none
}

pub fn (mut element AnyElement) paint(mut window Window, mut app App) {
	element.objects[0].object_paint(mut window, mut app)
}

pub fn (mut element AnyElement) layout_as_root(available AvailableSize, mut window Window, mut app App) Size {
	return element.objects[0].layout_as_root(available, mut window, mut app)
}

pub fn (mut element AnyElement) prepaint_at(origin Point, mut window Window, mut app App) ?FocusHandle {
	window.host.push_absolute_element_offset(origin)
	defer { window.host.pop_absolute_element_offset() }
	return element.prepaint(mut window, mut app)
}

pub fn (mut element AnyElement) prepaint_as_root(origin Point, available AvailableSize, mut window Window, mut app App) ?FocusHandle {
	element.layout_as_root(available, mut window, mut app)
	return element.prepaint_at(origin, mut window, mut app)
}

pub fn (_ &AnyElement) element_id() ?ElementId { return none }

pub fn (_ &AnyElement) element_source_location() ?SourceLocation { return none }

pub fn (_ &AnyElement) element_a11y_role() ?string { return default_a11y_role() }

pub fn (_ &AnyElement) element_write_a11y_info(mut node A11yNode) {
	default_write_a11y_info(mut node)
}

pub fn (mut _element AnyElement) element_a11y_synthetic_children(mut value State, mut builder A11ySubtreeBuilder) {
	default_a11y_synthetic_children(mut value, mut builder)
}

pub fn (mut element AnyElement) element_request_layout(_global_id &[]GlobalElementId, _inspector_id &[]InspectorElementId, mut window Window, mut app App) LayoutRequest {
	return LayoutRequest{ layout_id: element.request_layout(mut window, mut app), state: unit_state() }
}

pub fn (mut element AnyElement) element_prepaint(_global_id &[]GlobalElementId, _inspector_id &[]InspectorElementId, _bounds Bounds, mut _request State, mut window Window, mut app App) State {
	drop_owned(element.prepaint(mut window, mut app))
	return unit_state()
}

pub fn (mut element AnyElement) element_paint(_global_id &[]GlobalElementId, _inspector_id &[]InspectorElementId, _bounds Bounds, mut _request State, mut _prepaint State, mut window Window, mut app App) {
	element.paint(mut window, mut app)
}

pub fn (element AnyElement) into_any() AnyElement { return element }

pub fn (mut element AnyElement) drop() {
	for element.objects.len > 0 { drop_owned(element.objects.pop()) }
	unsafe { element.objects.free() }
}

pub struct AnyElementBorrow['a] implements Owned, Drop {
	owner &'a AnyElement
mut:
	refs []&'a Element
}

pub fn (view &AnyElementBorrow['a]) value['a]() &'a Element { return view.refs[0] }

pub fn (mut view AnyElementBorrow['a]) drop['a]() {
	unsafe { view.refs.free() }
}
