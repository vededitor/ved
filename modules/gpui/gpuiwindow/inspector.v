// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct OptionalNativeElement implements IClone {
pub mut:
	value ?NativeElement
}

pub struct OptionalInspectorResult implements IClone {
pub mut:
	value ?string
}

pub struct InspectorElementState implements IClone {
pub mut:
	value ?ElementStateBox
}

pub type InspectorStateCallback = fn (state ?ElementStateBox, mut window Window, mut cx App) !(string, ?ElementStateBox)

pub struct InspectorCommand implements IClone {
pub mut:
	kind       string
	state      InspectorState
	element_id InspectorElementId
}

// Inspector methods receive Window in the sibling Rust module. This adapter
// therefore keeps a real Window callback, so selection can redraw or focus it.
pub type InspectorHandler = fn (command &InspectorCommand, mut window Window, mut cx App) !InspectorState

pub struct InspectorHitbox implements IClone {
pub mut:
	hitbox_id    u64
	inspector_id InspectorElementId
}

pub fn (mut window Window) toggle_inspector(mut cx App) ! {
	enabled := window.input.inspector != none
	if !enabled {
		window.input.inspector = cx.native_value[InspectorState](HostRequest{ kind: 'inspector.new', window_id: window.window_id_value() })!
	} else {
		if inspector := (&window.input).inspector_snapshot() {
			cx.emit(HostEffect{ kind: 'entity.release', entity_id: inspector.entity_id })
		}
		window.rendered_frame.next_inspector_instance_ids.clear()
		window.rendered_frame.inspector_hitboxes.clear()
		window.next_frame.next_inspector_instance_ids.clear()
		window.next_frame.inspector_hitboxes.clear()
		window.input.inspector = none
	}
	window.refresh(mut cx)
}

pub fn (window &Window) is_inspector_picking(cx &App) bool {
	if cx.core.inspector_enabled || cx.core.debug_assertions {
		if inspector := window.input.inspector { return inspector.picking }
	}
	return false
}

pub fn (mut window Window) with_inspector_state(id ?InspectorElementId, type_name string, callback InspectorStateCallback, mut cx App) !OptionalInspectorResult {
	inspector_id := id or { return OptionalInspectorResult{} }
	inspector := (&window.input).inspector_snapshot() or { return OptionalInspectorResult{} }
	if inspector.active_element_id != ?InspectorElementId(inspector_id) {
		return OptionalInspectorResult{}
	}
	// Rust clones the strong inspector entity before yielding Window to the
	// callback: toggling the inspector inside that callback must not free it.
	cx.emit(HostEffect{ kind: 'entity.retain', entity_id: inspector.entity_id })
	defer { cx.emit(HostEffect{ kind: 'entity.release', entity_id: inspector.entity_id }) }
	previous := cx.native_value[InspectorElementState](HostRequest{ kind: 'inspector.take_active_element_state', entity_id: inspector.entity_id, text: type_name.clone() })!
	result, updated := callback(previous.value, mut window, mut cx) or {
		// A failed V callback must still return the borrowed state to its owner.
		cx.native_call(HostRequest{ kind: 'inspector.replace_active_element_state', entity_id: inspector.entity_id, text: type_name.clone(), payload: json2.encode(previous) })!
		return err
	}
	cx.native_call(HostRequest{ kind: 'inspector.replace_active_element_state', entity_id: inspector.entity_id, text: type_name, payload: json2.encode(InspectorElementState{ value: updated }) })!
	return OptionalInspectorResult{ value: result }
}

pub fn (window &Window) inspector_enabled() bool { return window.input.inspector != none }

pub fn (frame &Frame) inspector_instance(path string) u64 {
	return frame.next_inspector_instance_ids[path]
}

pub fn (frame &Frame) inspector_hitbox(id u64) ?InspectorElementId {
	if value := frame.inspector_hitboxes[id] { return value.clone() }
	return none
}

pub fn (mut window Window) build_inspector_element_id(path string, cx &App) InspectorElementId {
	window.invalidator.debug_assert_paint_or_prepaint(cx)
	instance := (&window.next_frame).inspector_instance(path)
	window.next_frame.next_inspector_instance_ids[path.clone()] = instance + 1
	return InspectorElementId{ path: path, instance_id: instance }
}

pub fn (mut window Window) prepaint_inspector(width f32, mut cx App) !OptionalNativeElement {
	inspector := (&window.input).inspector_snapshot() or { return OptionalNativeElement{} }
	window.input.inspector = none
	element := window.element_from_view(inspector.entity_id, mut cx) or {
		window.input.inspector = inspector.clone()
		return err
	}
	window.element_prepaint_root(element.clone(), Point{ x: window.state.viewport_size.width - width }, AvailableSize.definite(Size{ width: width, height: window.state.viewport_size.height }), mut cx) or {
		window.input.inspector = inspector.clone()
		return err
	}
	window.input.inspector = inspector.clone()
	return OptionalNativeElement{ value: element }
}

pub fn (mut window Window) paint_inspector(element ?NativeElement, mut cx App) ! {
	if value := element { window.element_paint(value.clone(), mut cx)! }
}

pub fn (mut window Window) insert_inspector_hitbox(hitbox_id u64, inspector_id ?InspectorElementId, cx &App) {
	window.invalidator.debug_assert_paint_or_prepaint(cx)
	if !window.is_inspector_picking(cx) { return }
	if value := inspector_id { window.next_frame.inspector_hitboxes[hitbox_id] = value.clone() }
}

pub fn (mut window Window) paint_inspector_hitbox(mut cx App) ! {
	inspector := (&window.input).inspector_snapshot() or { return }
	hovered := window.hovered_inspector_hitbox(&inspector, &window.next_frame) or { return }
	for hitbox in window.next_frame.hitboxes {
		if hitbox.id == hovered.hitbox_id {
			// Source fill color is rgba(0x61afef4d); convert its sRGB channels to
			// the Hsla representation consumed by the scene, retaining alpha.
			color := Hsla{ h: f32((4.0 + (97.0 - 175.0) / 142.0) / 6.0), s: f32(142.0 / 174.0), l: f32(168.0 / 255.0), a: f32(77.0 / 255.0) }
			window.paint_quad(fill(hitbox.bounds, Background.from_color(color)), &cx)
			break
		}
	}
}

fn (mut window Window) apply_inspector_command(kind string, inspector InspectorState, id InspectorElementId, mut cx App) ! {
	callback := cx.input.inspector_handler or { return error('native inspector Window callback is unavailable') }
	cx.emit(HostEffect{ kind: 'entity.retain', entity_id: inspector.entity_id })
	defer { cx.emit(HostEffect{ kind: 'entity.release', entity_id: inspector.entity_id }) }
	result := callback(&InspectorCommand{ kind: kind, state: inspector.clone(), element_id: id }, mut window, mut cx)!
	if current := (&window.input).inspector_snapshot() {
		if current.entity_id == inspector.entity_id { window.input.inspector = result }
	}
}

pub fn (mut window Window) handle_inspector_mouse_event(event &PlatformInput, mut cx App) ! {
	mut inspector := (&window.input).inspector_snapshot() or { return }
	if event.kind in [.mouse_move, .mouse_down] {
		if hovered := window.hovered_inspector_hitbox(&inspector, &window.rendered_frame) {
			window.apply_inspector_command(if event.kind == .mouse_move {
				'hover'
			} else {
				'select'
			}, inspector, hovered.inspector_id.clone(), mut cx)!
		}
	} else if event.kind == .scroll {
		// Keep SCROLL_LINES=3 in sync with the X11 platform. A depth layer
		// consumes 36px, so line deltas first expand to 12px per line.
		delta_y := if event.delta_is_lines { event.delta.y * 12 } else { event.delta.y }
		if depth := inspector.pick_depth {
			mut value := depth + delta_y / 36
			max_depth := f32(window.input.mouse_hit_test.ids.len) - 0.5
			if value < 0 {
				value = 0
			} else if value > max_depth {
				value = max_depth
			}
			inspector.pick_depth = value
			window.input.inspector = inspector.clone()
			if hovered := window.hovered_inspector_hitbox(&inspector, &window.rendered_frame) {
				window.apply_inspector_command('set_active_element_id', inspector, hovered.inspector_id.clone(), mut cx)!
			}
		}
	}
}

pub fn (window &Window) hovered_inspector_hitbox(inspector &InspectorState, frame &Frame) ?InspectorHitbox {
	depth := inspector.pick_depth or { return none }
	max_skipped := if window.input.mouse_hit_test.ids.len > 0 {
		window.input.mouse_hit_test.ids.len - 1
	} else {
		0
	}
	// Rust's saturating float-to-i64 cast then checked usize conversion maps
	// negatives and NaN to zero. Clamp before V's cast to avoid overflow.
	skip := if !(depth > 0) {
		0
	} else if depth >= f32(max_skipped) {
		max_skipped
	} else {
		int(depth)
	}
	for i := skip; i < window.input.mouse_hit_test.ids.len; i++ {
		hitbox := window.input.mouse_hit_test.ids[i]
		if id := frame.inspector_hitbox(hitbox) {
			return InspectorHitbox{ hitbox_id: hitbox, inspector_id: id.clone() }
		}
	}
	return none
}
