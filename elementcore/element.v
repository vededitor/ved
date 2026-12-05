// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/gpui/src/element.rs.
module elementcore

// Preserved source documentation for the translated declarations in this file.
//! Elements are the workhorses of GPUI. They are responsible for laying out and painting all of
//! the contents of a window. Elements form a tree and are laid out according to the web layout
//! standards as implemented by [taffy](https://github.com/DioxusLabs/taffy). Most of the time,
//! you won't need to interact with this module or these APIs directly. Elements provide their
//! own APIs and GPUI, or other element implementation, uses the APIs in this module to convert
//! that element tree into the pixels you see on the screen.
//!
//! # Element Basics
//!
//! Elements are constructed by calling [`Render::render()`] on the root view of the window,
//! which recursively constructs the element tree from the current state of the application,.
//! These elements are then laid out by Taffy, and painted to the screen according to their own
//! implementation of [`Element::paint()`]. Before the start of the next frame, the entire element
//! tree and any callbacks they have registered with GPUI are dropped and the process repeats.
//!
//! But some state is too simple and voluminous to store in every view that needs it, e.g.
//! whether a hover has been started or not. For this, GPUI provides the [`Element::PrepaintState`], associated type.
//!
//! # Implementing your own elements
//!
//! Elements are intended to be the low level, imperative API to GPUI. They are responsible for upholding,
//! or breaking, GPUI's features as they deem necessary. As an example, most GPUI elements are expected
//! to stay in the bounds that their parent element gives them. But with [`Window::with_content_mask`],
//! you can ignore this restriction and paint anywhere inside of the window's bounds. This is useful for overlays
//! and popups and anything else that shows up 'on top' of other elements.
//! With great power, comes great responsibility.
//!
//! However, most of the time, you won't need to implement your own elements. GPUI provides a number of
//! elements that should cover most common use cases out of the box and it's recommended that you use those
//! to construct `components`, using the [`RenderOnce`] trait and the `#[derive(IntoElement)]` macro. Only implement
//! elements when you need to take manual control of the layout and painting process, such as when using
//! your own custom layout algorithm or rendering a code editor.
/// Implemented by types that participate in laying out and painting the contents of a window.
/// Elements form a tree and are laid out according to web-based layout rules, as implemented by Taffy.
/// You can create custom elements by implementing this trait, see the module-level documentation
/// for more details.
/// The type of state returned from [`Element::request_layout`]. A mutable reference to this state is subsequently
/// provided to [`Element::prepaint`] and [`Element::paint`].
/// The type of state returned from [`Element::prepaint`]. A mutable reference to this state is subsequently
/// provided to [`Element::paint`].
/// If this element has a unique identifier, return it here. This is used to track elements across frames, and
/// will cause a GlobalElementId to be passed to the request_layout, prepaint, and paint methods.
///
/// The global id can in turn be used to access state that's connected to an element with the same id across
/// frames. This id must be unique among children of the first containing element with an id.
/// Source location where this element was constructed, used to disambiguate elements in the
/// inspector and navigate to their source code.
/// Before an element can be painted, we need to know where it's going to be and how big it is.
/// Use this method to request a layout from Taffy and initialize the element's state.
/// After laying out an element, we need to commit its bounds to the current frame for hitbox
/// purposes. The state argument is the same state that was returned from [`Element::request_layout()`].
/// Once layout has been completed, this method will be called to paint the element to the screen.
/// The state argument is the same state that was returned from [`Element::request_layout()`].
/// Returns the accessible role for this element, if any.
/// Elements that return `None` are not included in the accessibility tree.
///
/// Note: inclusion in accessibility tree requires non-`None` [`id`][Element::id].
///
/// See the [accessibility guide](crate::_accessibility) for an overview.
/// Write accessibility properties to the given node.
/// Called only when `a11y_role()` returns `Some`.
///
/// See the [accessibility guide](crate::_accessibility) for an overview.
/// Add synthetic child nodes to an [`Element`] that has an
/// [`.id()`][Element::id] and a [`.role()`][Element::a11y_role].
///
/// Some elements may want to inject accessibility nodes that do not
/// correspond to any GPUI element. For example, a custom text field element
/// may want to inject synthetic child nodes for the text content.
///
/// See [Synthetic children](crate::_accessibility#synthetic-children) in
/// the accessibility guide for more detail.
/// Convert this element into a dynamically-typed [`AnyElement`].
/// Implemented by any type that can be converted into an element.
/// The specific type of element into which the implementing type is converted.
/// Useful for converting other types into elements automatically, like Strings
/// Convert self into a type that implements [`Element`].
/// Convert self into a dynamically-typed [`AnyElement`].
/// An object that can be drawn to the screen. This is the trait that distinguishes "views" from
/// other entities. Views are `Entity`'s which `impl Render` and drawn to the screen.
/// Render this view into an element tree.
/// You can derive [`IntoElement`] on any type that implements this trait.
/// It is used to construct reusable `components` out of plain data. Think of
/// components as a recipe for a certain pattern of elements. RenderOnce allows
/// you to invoke this pattern, without breaking the fluent builder pattern of
/// the element APIs.
/// Render this component into an element tree. Note that this method
/// takes ownership of self, as compared to [`Render::render()`] method
/// which takes a mutable reference.
/// This is a helper trait to provide a uniform interface for constructing elements that
/// can accept any number of any kind of child elements
/// Extend this element's children with the given child elements.
/// Add a single child element to this element.
/// Add multiple child elements to this element.

// Associated Rust state types are erased into an owning State at the same
// dynamic boundary as Element. Concrete implementations downcast their own
// states; no state is cloned between layout, prepaint and paint.
pub interface ElementState {
	state_type() string
}

pub struct UnitState {}

pub fn (_ &UnitState) state_type() string { return 'unit' }

pub struct State implements Owned, Drop {
mut:
	values []ElementState
}

pub fn state(value ElementState) State { return State{ values: [value] } }

pub fn unit_state() State { return state(UnitState{}) }

pub fn (value &State) type_name() string { return value.values[0].state_type() }

pub fn (value &'a State) downcast_mut['a](key TypeKey) ?StateBorrow['a] {
	inner := &value.values[0]
	if key.matches_state(inner) { return StateBorrow['a]{ owner: value, refs: [&value.values[0]] } }
	return none
}

pub fn (mut value State) drop() {
	for value.values.len > 0 { drop_owned(value.values.pop()) }
	unsafe { value.values.free() }
}

pub struct LayoutRequest {
pub:
	layout_id u64
pub mut:
	state State @[required]
}

pub struct PaintOutput {
pub mut:
	request_layout State @[required]
	prepaint       State @[required]
}

// Method prefixes distinguish Element trait calls from AnyElement's inherent
// methods; V has no overloads. The zero-or-one ID arrays are borrowed Options.
pub interface Element {
	element_id() ?ElementId
	element_source_location() ?SourceLocation
	element_a11y_role() ?string
	element_write_a11y_info(mut node A11yNode)
mut:
	element_request_layout(global_id &[]GlobalElementId, inspector_id &[]InspectorElementId, mut window Window, mut app App) LayoutRequest
	element_prepaint(global_id &[]GlobalElementId, inspector_id &[]InspectorElementId, bounds Bounds, mut request State, mut window Window, mut app App) State
	element_paint(global_id &[]GlobalElementId, inspector_id &[]InspectorElementId, bounds Bounds, mut request State, mut prepaint State, mut window Window, mut app App)
	element_a11y_synthetic_children(mut prepaint State, mut builder A11ySubtreeBuilder)
}

pub fn element_identifier(element &Element) ?ElementId { return element.element_id() }

pub fn element_source_location(element &Element) ?SourceLocation {
	return element.element_source_location()
}

pub fn element_request_layout(mut element Element, global_id &[]GlobalElementId, inspector_id &[]InspectorElementId, mut window Window, mut app App) LayoutRequest {
	return element.element_request_layout(global_id, inspector_id, mut window, mut app)
}

pub fn element_prepaint(mut element Element, global_id &[]GlobalElementId, inspector_id &[]InspectorElementId, bounds Bounds, mut request State, mut window Window, mut app App) State {
	return element.element_prepaint(global_id, inspector_id, bounds, mut request, mut window, mut app)
}

pub fn element_paint(mut element Element, global_id &[]GlobalElementId, inspector_id &[]InspectorElementId, bounds Bounds, mut request State, mut prepaint State, mut window Window, mut app App) {
	element.element_paint(global_id, inspector_id, bounds, mut request, mut prepaint, mut window, mut app)
}

pub fn default_a11y_role() ?string { return none }

pub fn default_write_a11y_info(mut _node A11yNode) {}

pub fn default_a11y_synthetic_children(mut _state State, mut _builder A11ySubtreeBuilder) {}

pub fn into_element[T](element T) T { return element }

pub fn into_any_element(element Element) AnyElement { return into_any(element) }

pub fn into_any(element Element) AnyElement {
	if element is AnyElement { return element.into_any() }
	return new_please_call_into_any_to_avoid_double_box(element)
}

pub interface Render {
mut:
	render(mut window Window, mut app App) AnyElement
}

pub fn render_view(mut view Render, mut window Window, mut app App) AnyElement {
	return view.render(mut window, mut app)
}

// A component is consumed by this generic bridge; a view remains mutably borrowed.
pub fn render_once[T](component T, mut window Window, mut app App) AnyElement {
	return component.render_once(mut window, mut app)
}

pub interface ParentElement {
mut:
	extend(elements []AnyElement)
}

pub fn extend_parent(mut parent ParentElement, elements []AnyElement) { parent.extend(elements) }

pub fn child[T](parent T, element Element) T {
	mut result := parent
	result.extend([into_any_element(element)])
	return result
}

pub fn children[T](parent T, elements []Element) T {
	mut result := parent
	mut incoming := elements
	mut converted := []AnyElement{cap: incoming.len}
	for incoming.len > 0 { converted << into_any_element(incoming.pop_left()) }
	result.extend(converted)
	return result
}

pub struct Empty {}

pub fn (_ &Empty) element_id() ?ElementId { return none }

pub fn (_ &Empty) element_source_location() ?SourceLocation { return none }

pub fn (_ &Empty) element_a11y_role() ?string { return default_a11y_role() }

pub fn (_ &Empty) element_write_a11y_info(mut node A11yNode) { default_write_a11y_info(mut node) }

pub fn (mut _empty Empty) element_a11y_synthetic_children(mut value State, mut builder A11ySubtreeBuilder) {
	default_a11y_synthetic_children(mut value, mut builder)
}

pub fn (mut _empty Empty) element_request_layout(_global_id &[]GlobalElementId, _inspector_id &[]InspectorElementId, mut window Window, mut app App) LayoutRequest {
	return LayoutRequest{ layout_id: window.host.request_layout(Style{ display: .none }, []u64{}, mut app), state: unit_state() }
}

pub fn (mut _empty Empty) element_prepaint(_global_id &[]GlobalElementId, _inspector_id &[]InspectorElementId, _bounds Bounds, mut _request State, mut _window Window, mut _app App) State {
	return unit_state()
}

pub fn (mut _empty Empty) element_paint(_global_id &[]GlobalElementId, _inspector_id &[]InspectorElementId, _bounds Bounds, mut _request State, mut _prepaint State, mut _window Window, mut _app App) {}

pub fn (mut _empty Empty) render(mut _window Window, mut _app App) AnyElement {
	return into_any(Empty{})
}

// The concrete view retains a table of borrowed slots and its owner. A
// nongeneric return preserves the ownership loan through current V inference.
pub struct TypeKey {
mut:
	matches_state   fn (&ElementState) bool = no_state_match
	matches_element fn (&Element) bool      = no_element_match
}

fn no_state_match(_ &ElementState) bool { return false }

fn no_element_match(_ &Element) bool { return false }

fn state_matches[T](value &ElementState) bool { return value is T }

fn element_matches[T](value &Element) bool { return value is T }

pub fn type_key[T]() TypeKey {
	mut key := TypeKey{}
	$if T is ElementState {
		key.matches_state = state_matches[T]
	}
	$if T is Element {
		key.matches_element = element_matches[T]
	}
	return key
}

pub struct StateBorrow['a] implements Owned, Drop {
	owner &'a State
mut:
	refs []&'a ElementState
}

pub fn (view &StateBorrow['a]) value['a]() &'a ElementState { return view.refs[0] }

pub fn (mut view StateBorrow['a]) drop['a]() {
	unsafe { view.refs.free() }
}
