// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

pub fn new_interactivity() Interactivity { return Interactivity{} }
pub fn new_interactivity_at(location string) Interactivity {
	return Interactivity{ source_location: location }
}
pub fn (interactivity &Interactivity) construction_location() ?string {
	if location := interactivity.source_location { return location.clone() }
	return none
}

// Register the Rust on_mouse_down event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_mouse_down(button MouseButton, listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_down, phase: .bubble, hit_test: .hovered, button: button, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust capture_any_mouse_down event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) capture_any_mouse_down(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_down, phase: .capture, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_any_mouse_down event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_any_mouse_down(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_down, phase: .bubble, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_mouse_pressure event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_mouse_pressure(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_pressure, phase: .bubble, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust capture_mouse_pressure event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) capture_mouse_pressure(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_pressure, phase: .capture, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_mouse_up event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_mouse_up(button MouseButton, listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_up, phase: .bubble, hit_test: .hovered, button: button, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust capture_any_mouse_up event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) capture_any_mouse_up(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_up, phase: .capture, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_any_mouse_up event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_any_mouse_up(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_up, phase: .bubble, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_mouse_down_out event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_mouse_down_out(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_down, phase: .capture, hit_test: .outside_bounds, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_mouse_up_out event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_mouse_up_out(button MouseButton, listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_up, phase: .capture, hit_test: .outside_hover, button: button, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_mouse_move event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_mouse_move(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_move, phase: .bubble, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_mouse_exit event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_mouse_exit(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_exit, phase: .bubble, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_file_drop_exit event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_file_drop_exit(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .file_drop_exit, phase: .bubble, hit_test: .hovered_ignoring_input, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_drag_move event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_drag_move(type_id u64, listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .mouse_move, phase: .capture, hit_test: .drag_type, button: none, type_id: type_id, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_scroll event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_scroll(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .scroll, phase: .bubble, hit_test: .scroll, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_pinch event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_pinch(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .pinch, phase: .bubble, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_back_gesture event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_back_gesture(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .back_gesture, phase: .bubble, hit_test: .hovered, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: true, both_phases: false }
}

// Register the Rust capture_pinch event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) capture_pinch(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .pinch, phase: .capture, hit_test: .always, button: none, type_id: 0, propagate_other_phase: true, prevent_and_stop: false, both_phases: false }
}

// Register the Rust capture_action event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) capture_action(type_id u64, listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .action, phase: .capture, hit_test: .always, button: none, type_id: type_id, propagate_other_phase: true, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_action event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_action(type_id u64, listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .action, phase: .bubble, hit_test: .always, button: none, type_id: type_id, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_key_down event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_key_down(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .key_down, phase: .bubble, hit_test: .always, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust capture_key_down event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) capture_key_down(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .key_down, phase: .capture, hit_test: .always, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_key_up event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_key_up(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .key_up, phase: .bubble, hit_test: .always, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust capture_key_up event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) capture_key_up(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .key_up, phase: .capture, hit_test: .always, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

// Register the Rust on_modifiers_changed event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_modifiers_changed(listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .modifiers_changed, phase: .bubble, hit_test: .always, button: none, type_id: 0, propagate_other_phase: false, prevent_and_stop: false, both_phases: true }
}

// Register the Rust on_drop event predicate; listener ownership transfers here.
pub fn (mut i Interactivity) on_drop(type_id u64, listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .drop, phase: .bubble, hit_test: .hovered, button: none, type_id: type_id, propagate_other_phase: false, prevent_and_stop: false, both_phases: false }
}

pub fn (mut i Interactivity) on_scroll_wheel(listener Listener) { i.on_scroll(listener) }
pub fn (mut i Interactivity) on_boxed_action(type_id u64, action &HostResource, listener Listener) {
	i.listeners << ListenerBinding{ listener: listener, kind: .action, phase: .bubble, type_id: type_id, boxed_action: [action.clone()] }
}
pub fn (mut i Interactivity) can_drop(predicate Predicate) { i.can_drop_predicate = [predicate] }
pub fn (mut i Interactivity) on_click(listener Listener) { i.click_listeners << listener }
pub fn (mut i Interactivity) on_aux_click(listener Listener) { i.aux_click_listeners << listener }
pub fn (mut i Interactivity) on_drag(type_id u64, value HostResource, renderer DragRenderer) {
	assert i.drag_listener.len == 0, 'on_drag may be registered only once'
	i.drag_listener = [DragListener{ type_id: type_id, value: value, render: renderer }]
}
pub fn (mut i Interactivity) external_drag_payload(type_id u64, resolver PayloadResolver) {
	assert i.drag_listener.len == 1, 'external_drag_payload requires on_drag'
	assert i.drag_listener[0].type_id == type_id, 'external drag value type must match'
	assert i.drag_listener[0].external_payload.len == 0, 'payload resolver already registered'
	i.drag_listener[0].external_payload << resolver
}
pub fn (mut i Interactivity) on_hover(listener Listener) {
	assert i.hover_listener.len == 0, 'on_hover may be registered only once'
	i.hover_listener = [listener]
}
pub fn (mut i Interactivity) hover_listener_mode(mode HoverListenerMode) { i.hover_mode = mode }
pub fn (mut i Interactivity) tooltip(builder Builder) {
	assert i.tooltip_builder.len == 0, 'tooltip already registered'
	i.tooltip_builder = [TooltipBuilder{ builder: builder, hoverable: false }]
}
pub fn (mut i Interactivity) hoverable_tooltip(builder Builder) {
	assert i.tooltip_builder.len == 0, 'tooltip already registered'
	i.tooltip_builder = [TooltipBuilder{ builder: builder, hoverable: true }]
}
pub fn (mut i Interactivity) set_tooltip_show_delay(delay_ms i64) {
	assert delay_ms >= 0
	i.tooltip_show_delay = delay_ms
}
pub fn (mut i Interactivity) occlude_mouse() { i.hitbox_behavior = .block_mouse }
pub fn (mut i Interactivity) window_control_area(area WindowControlArea) { i.window_control = area }
pub fn (mut i Interactivity) block_mouse_except_scroll() { i.hitbox_behavior = .block_mouse_except_scroll }
pub fn (i &Interactivity) has_pinch_listeners() bool {
	for index in 0 .. i.listeners.len { if i.listeners[index].kind == .pinch { return true } }
	return false
}
