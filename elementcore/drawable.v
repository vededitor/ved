// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/gpui/src/element.rs.
module elementcore

// Preserved source documentation for the translated declarations in this file.
/// A wrapper around an implementer of [`Element`] that allows it to be drawn in a window.
/// The drawn element.
/// A wrapper around an implementer of [`Element`] that allows it to be drawn in a window.

pub enum DrawPhaseKind {
	start
	request_layout
	layout_computed
	prepaint
	painted
}

struct DrawPhase {
mut:
	kind            DrawPhaseKind
	layout_id       u64
	global_id       []GlobalElementId
	inspector_id    []InspectorElementId
	available_space AvailableSize
	node_id         u64
	bounds          Bounds
	request_layout  []State
	prepaint        []State
}

pub struct Drawable implements Owned, Drop {
mut:
	elements []Element
	phases   []DrawPhase
}

pub fn drawable(element Element) Drawable {
	return Drawable{ elements: [element], phases: [DrawPhase{}] }
}

pub fn (d &Drawable) phase() DrawPhaseKind { return d.phases[0].kind }

fn (mut d Drawable) take_phase() DrawPhase {
	result := d.phases.pop()
	d.phases << DrawPhase{}
	return result
}

fn (mut d Drawable) set_phase(phase DrawPhase) {
	drop_owned(d.phases.pop())
	d.phases << phase
}

pub fn (d &'a Drawable) inner_element['a]() &'a Element { return &d.elements[0] }

pub fn (d &'a Drawable) downcast_mut['a](key TypeKey) ?ElementBorrow['a] {
	inner := &d.elements[0]
	if key.matches_element(inner) { return ElementBorrow['a]{ owner: d, refs: [&d.elements[0]] } }
	return none
}

pub fn (mut d Drawable) request_layout(mut window Window, mut app App) u64 {
	mut phase := d.take_phase()
	if phase.kind != .start { panic('must call request_layout only once') }
	if id := d.elements[0].element_id() {
		phase.global_id << prepare_element_id(id, mut window)
	}
	if (window.features.inspector || window.features.debug_assertions) && window.host.inspector_enabled() {
		if source := d.elements[0].element_source_location() {
			phase.inspector_id << prepare_inspector_id(source, mut window)
		}
	}
	mut requested := d.elements[0].element_request_layout(&phase.global_id, &phase.inspector_id, mut window, mut app)
	if phase.global_id.len > 0 { window.element_id_stack.pop() }
	layout_id := requested.layout_id
	phase.kind = .request_layout
	phase.layout_id = layout_id
	phase.request_layout << requested.state
	d.set_phase(phase)
	return layout_id
}

fn creator_for(element &Element, id &GlobalElementId, window &Window) NodeCreator {
	ids := id.deref()
	mut last := ?string(none)
	if ids.len > 0 { last = (*ids)[ids.len - 1].debug() }
	return NodeCreator{
		view:            window.host.current_view_type_name()
		element_id:      last
		source_location: element.element_source_location()
	}
}

pub fn (mut d Drawable) prepaint(mut window Window, mut app App) {
	mut phase := d.take_phase()
	if phase.kind != .request_layout && phase.kind != .layout_computed {
		panic('must call request_layout before prepaint')
	}
	if id := d.elements[0].element_id() {
		window.element_id_stack.push(id)
		if window.features.debug_assertions {
			assert phase.global_id.len == 1 && window.element_id_stack.matches(&phase.global_id[0])
		}
	}
	bounds := window.host.layout_bounds(phase.layout_id)
	mut pushed_a11y_node := false
	if window.host.a11y_active() && phase.global_id.len > 0 {
		if role := d.elements[0].element_a11y_role() {
			node_id := phase.global_id[0].accesskit_node_id()
			scale := window.host.scale_factor()
			mut node := A11yNode{
				role:   role
				bounds: A11yRect{
					x0: f64(bounds.origin.x * scale)
					y0: f64(bounds.origin.y * scale)
					x1: f64((bounds.origin.x + bounds.size.width) * scale)
					y1: f64((bounds.origin.y + bounds.size.height) * scale)
				}
			}
			d.elements[0].element_write_a11y_info(mut node)
			window.host.record_a11y_bounds(node_id, bounds)
			pushed_a11y_node = window.host.push_a11y_node(node_id, node)
			if window.features.debug_assertions && pushed_a11y_node {
				creator := creator_for(&d.elements[0], &phase.global_id[0], &window)
				window.host.record_a11y_debug(node_id, NodeDebugInfo{ synthetic: false, creator: creator })
			}
		}
	}
	node_id := window.host.push_dispatch_node()
	phase.prepaint << d.elements[0].element_prepaint(&phase.global_id, &phase.inspector_id, bounds,
		mut phase.request_layout[0], mut window, mut app)
	window.host.pop_dispatch_node()
	if pushed_a11y_node {
		if phase.global_id.len > 0 {
			mut creator := ?NodeCreator(none)
			if window.features.debug_assertions {
				creator = creator_for(&d.elements[0], &phase.global_id[0], &window)
			}
			mut builder := A11ySubtreeBuilder{
				parent:  phase.global_id[0].accesskit_node_id()
				window:  &window
				creator: creator
			}
			d.elements[0].element_a11y_synthetic_children(mut phase.prepaint[0], mut builder)
		}
		window.host.pop_a11y_node()
	}
	if phase.global_id.len > 0 { window.element_id_stack.pop() }
	phase.kind = .prepaint
	phase.node_id = node_id
	phase.bounds = bounds
	d.set_phase(phase)
}

pub fn (mut d Drawable) paint(mut window Window, mut app App) PaintOutput {
	mut phase := d.take_phase()
	if phase.kind != .prepaint { panic('must call prepaint before paint') }
	if id := d.elements[0].element_id() {
		window.element_id_stack.push(id)
		if window.features.debug_assertions {
			assert phase.global_id.len == 1 && window.element_id_stack.matches(&phase.global_id[0])
		}
	}
	window.host.set_active_dispatch_node(phase.node_id)
	d.elements[0].element_paint(&phase.global_id, &phase.inspector_id, phase.bounds,
		mut phase.request_layout[0], mut phase.prepaint[0], mut window, mut app)
	if phase.global_id.len > 0 { window.element_id_stack.pop() }
	d.set_phase(DrawPhase{ kind: .painted })
	return PaintOutput{ request_layout: phase.request_layout.pop(), prepaint: phase.prepaint.pop() }
}

pub fn (mut d Drawable) layout_as_root(available AvailableSize, mut window Window, mut app App) Size {
	if d.phases[0].kind == .start { d.request_layout(mut window, mut app) }
	mut phase := d.take_phase()
	match phase.kind {
		.request_layout { window.host.compute_layout(phase.layout_id, available, mut app) }
		.layout_computed {
			if available != phase.available_space {
				window.host.compute_layout(phase.layout_id, available, mut app)
			}
		}
		else { panic('cannot measure after painting') }
	}
	phase.kind = .layout_computed
	phase.available_space = available
	layout_id := phase.layout_id
	d.set_phase(phase)
	return window.host.layout_bounds(layout_id).size
}

// The ElementObject paint shim discards both states, exactly as Rust's trait
// implementation does. Calling Drawable.paint directly transfers them instead.
pub fn (mut d Drawable) object_paint(mut window Window, mut app App) {
	drop_owned(d.paint(mut window, mut app))
}

pub fn (mut d Drawable) drop() {
	for d.phases.len > 0 { drop_owned(d.phases.pop()) }
	for d.elements.len > 0 { drop_owned(d.elements.pop()) }
	unsafe {
		d.phases.free()
		d.elements.free()
	}
}

pub struct ElementBorrow['a] implements Owned, Drop {
	owner &'a Drawable
mut:
	refs []&'a Element
}

pub fn (view &ElementBorrow['a]) value['a]() &'a Element { return view.refs[0] }

pub fn (mut view ElementBorrow['a]) drop['a]() {
	unsafe { view.refs.free() }
}
