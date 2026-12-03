// SPDX-License-Identifier: Apache-2.0
module gpuidiv

// V's generic methods preserve the Rust Stateful<E> delegation. E supplies
// the same element methods; the production Div instantiation is exercised.
pub struct Stateful[E] implements Owned {
mut:
	element E
}

// div.rs adapted L4175-L4175
// A wrapper around an element that can store state, produced after assigning an ElementId.
fn (mut state Stateful[E]) borrow_style() &StyleRefinement { return state.element.borrow_style() }

fn (mut state Stateful[E]) borrow_interactivity() &Interactivity {
	return state.element.borrow_interactivity()
}

pub fn (state &Stateful[E]) element_id() ?u64 { return state.element.element_id() }

pub fn (state &Stateful[E]) source_location() ?SourceLocation {
	return state.element.source_location()
}

pub fn (state &Stateful[E]) a11y_role() ?A11yRole { return state.element.a11y_role() }

pub fn (state &Stateful[E]) write_a11y_info(mut node A11yNode) {
	state.element.write_a11y_info(mut node)
}

pub fn (mut state Stateful[E]) a11y_synthetic_children(mut window Window, mut app App) []A11yNode {
	return state.element.a11y_synthetic_children(mut window, mut app)
}

pub fn (mut state Stateful[E]) request_layout(id ?u64, inspector_id ?u64, mut window Window, mut app App) DivFrameState {
	return state.element.request_layout(id, inspector_id, mut window, mut app)
}

pub fn (mut state Stateful[E]) prepaint(id ?u64, inspector_id ?u64, bounds Bounds, frame &DivFrameState, mut window Window, mut app App) ?Hitbox {
	return state.element.prepaint(id, inspector_id, bounds, frame, mut window, mut app)
}

pub fn (mut state Stateful[E]) paint(id ?u64, inspector_id ?u64, bounds Bounds, hitbox ?Hitbox, mut window Window, mut app App) {
	state.element.paint(id, inspector_id, bounds, hitbox, mut window, mut app)
}

pub fn (mut state Stateful[E]) extend(elements []NativeElement) { state.element.extend(elements) }

pub fn (state &Stateful[E]) style() StyleRefinement { return state.element.style() }

pub fn (state &Stateful[E]) interactivity() InteractivitySnapshot {
	return state.element.interactivity()
}

pub fn (mut state Stateful[E]) set_style(style StyleRefinement) { state.element.set_style(style) }

pub fn (mut state Stateful[E]) update_interactivity(update fn (mut Interactivity)) {
	state.element.update_interactivity(update)
}
