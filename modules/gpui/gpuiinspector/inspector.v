// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui/src/inspector.rs at 1ee5d079.
module gpuiinspector

import sync.arc

pub struct InspectorElementPath implements IClone {
pub:
	global_id []string
	source_file string
	source_line u32
	source_column u32
}
pub fn (path &InspectorElementPath) clone() InspectorElementPath {
	return InspectorElementPath{global_id: path.global_id.clone(), source_file: path.source_file.clone(),
		source_line: path.source_line, source_column: path.source_column}
}
pub fn (path &InspectorElementPath) into() InspectorElementPath { return path.clone() }

pub struct InspectorElementId {
pub:
	path arc.Arc[InspectorElementPath]
	instance_id u64
}
pub fn (id &InspectorElementId) clone() InspectorElementId {
	return InspectorElementId{path: id.path.clone(), instance_id: id.instance_id}
}
pub fn (id &InspectorElementId) into() InspectorElementId { return id.clone() }
pub fn (id &InspectorElementId) equals(other &InspectorElementId) bool {
	if id.instance_id != other.instance_id { return false }
	a := id.path.get()
	b := other.path.get()
	return a.global_id == b.global_id && a.source_file == b.source_file
		&& a.source_line == b.source_line && a.source_column == b.source_column
}

pub struct Element { pub: kind string payload string }
pub interface Ui2Window {
mut:
	refresh()
}
pub struct MissingUi2Window {}
pub fn (_ &MissingUi2Window) refresh() { panic('UI2 inspector window adapter is not connected') }

// Type-erased values retain their concrete ownership behind a V interface.
// A stable type key replaces Rust TypeId; callers must use one key per type.
pub interface InspectorState {
	type_key() string
}
pub struct StateSlot { pub mut: values []InspectorState }

pub interface InspectorElementRenderer {
mut:
	render(id InspectorElementId, value &InspectorState, mut window Ui2Window, mut cx Ui2Context) Element
}
pub interface InspectorElementFactory {
mut:
	create(mut window Ui2Window, mut cx Ui2Context) InspectorElementRenderer
}
pub interface InspectorRenderer {
mut:
	render(mut inspector Inspector, mut window Ui2Window, mut cx Ui2Context) Element
}

pub struct InspectorElementRegistry {
pub mut:
	factories_by_type_id map[string][]InspectorElementFactory
}
pub fn (mut registry InspectorElementRegistry) register(type_id string, factory InspectorElementFactory) {
	registry.factories_by_type_id[type_id] = [factory]
}

pub struct Ui2Context {
pub mut:
	inspector_element_registry InspectorElementRegistry
	inspector_renderer []InspectorRenderer
}

struct InspectedElement {
	id InspectorElementId
mut:
	states map[string][]InspectorState
}
fn new_inspected_element(id InspectorElementId) InspectedElement { return InspectedElement{id: id} }

pub struct Inspector {
mut:
	active_elements []InspectedElement
	renderers map[string][]InspectorElementRenderer
pub mut:
	pick_depth ?f32 = f32(0)
}
pub fn new() Inspector { return Inspector{} }

pub fn (mut inspector Inspector) select(id InspectorElementId, mut window Ui2Window) {
	inspector.set_active_element_id(id, mut window)
	inspector.pick_depth = none
}
pub fn (mut inspector Inspector) hover(id InspectorElementId, mut window Ui2Window) {
	if inspector.is_picking() {
		if inspector.set_active_element_id(id, mut window) { inspector.pick_depth = f32(0) }
	}
}
pub fn (mut inspector Inspector) set_active_element_id(id InspectorElementId, mut window Ui2Window) bool {
	if inspector.active_elements.len > 0 {
		if id.equals(&inspector.active_elements[0].id) { return false }
	}
	inspector.active_elements = [new_inspected_element(id)]
	window.refresh()
	return true
}

pub fn (inspector &'a Inspector) active_element_id['a]() ?&'a InspectorElementId {
	if inspector.active_elements.len > 0 { return &inspector.active_elements[0].id }
	return none
}

pub fn (mut inspector Inspector) with_active_element_state[R](type_id &string, mut window Ui2Window,
	callback fn (mut StateSlot, mut Ui2Window) R) R {
	mut slot := StateSlot{}
	if inspector.active_elements.len > 0 {
		mut active := inspector.active_elements.pop()
		if active.states[*type_id].len > 0 {
			state := active.states[*type_id].pop()
			active.states.delete(type_id.clone())
			if state.type_key() != *type_id { panic('registered inspector state type') }
			slot.values << state
		}
		result := callback(mut slot, mut window)
		if slot.values.len > 0 {
			state := slot.values.pop()
			if state.type_key() != *type_id { panic('registered inspector state type') }
			active.states[*type_id] = [state]
		}
		inspector.active_elements << active
		return result
	}
	return callback(mut slot, mut window)
}

pub fn (mut inspector Inspector) start_picking() { inspector.pick_depth = f32(0) }
pub fn (inspector &Inspector) is_picking() bool { return inspector.pick_depth != none }

pub fn (mut inspector Inspector) render_inspector_states(mut window Ui2Window, mut cx Ui2Context) []Element {
	mut elements := []Element{}
	if inspector.active_elements.len > 0 {
		mut active := inspector.active_elements.pop()
		for type_id in active.states.keys() {
			if type_id !in inspector.renderers {
				if cx.inspector_element_registry.factories_by_type_id[type_id].len > 0 {
					mut factory := cx.inspector_element_registry.factories_by_type_id[type_id].pop()
					cx.inspector_element_registry.factories_by_type_id.delete(type_id.clone())
					renderer := factory.create(mut window, mut cx)
					cx.inspector_element_registry.factories_by_type_id[type_id] = [factory]
					inspector.renderers[type_id] = [renderer]
				} else { continue }
			}
			if inspector.renderers[type_id].len > 0 {
				mut renderer := inspector.renderers[type_id].pop()
				inspector.renderers.delete(type_id.clone())
				state := active.states[type_id].pop()
				if state.type_key() != type_id { panic('registered inspector state type') }
				elements << renderer.render(active.id.clone(), &state, mut window, mut cx)
				active.states[type_id] = [state]
				inspector.renderers[type_id] = [renderer]
			}
		}
		inspector.active_elements << active
	}
	return elements
}

pub fn (mut inspector Inspector) render(mut window Ui2Window, mut cx Ui2Context) Element {
	if cx.inspector_renderer.len > 0 {
		mut renderer := cx.inspector_renderer.pop()
		result := renderer.render(mut inspector, mut window, mut cx)
		cx.inspector_renderer << renderer
		return result
	}
	return Element{kind: 'empty'}
}

// V specializes the reflected function for T, preserving the consuming T -> T
// signature without a runtime Box<dyn Any> downcast or unchecked cast.
pub struct FunctionReflection[T] implements IClone {
pub:
	name string
	function fn (T) T @[required]
	documentation ?string
}
pub fn (reflection &FunctionReflection[T]) invoke[T](value T) T { return reflection.function(value) }
