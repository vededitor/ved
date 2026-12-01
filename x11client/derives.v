// SPDX-License-Identifier: Apache-2.0
module x11client

pub fn default_xdnd() Xdnd { return Xdnd{} }

pub fn default_scroll_axis_state() ScrollAxisState { return ScrollAxisState{} }

// Dependency-owned GPUI Point<Pixels> Debug and standard f32 formatting have typed leaves.
pub fn xdnd_debug(value &Xdnd, h &Host) string {
	point_debug := query(h, Request{ op: .gpui_point_debug, bounds: Bounds{ origin: value.position } }) or { panic(err.msg()) }
	if point_debug.texts.len != 1 { panic('GPUI Point Debug adapter must return one string') }
	return 'Xdnd { other_window: ' + value.other_window.str() + ', drag_type: ' + value.drag_type.str() + ', retrieved: ' + value.retrieved.str() + ', position: ' + point_debug.texts[0] + ' }'
}

pub fn scroll_axis_state_debug(value &ScrollAxisState, h &Host) string {
	multiplier := debug_f32(value.multiplier, h)
	mut number := 'None'
	if n := value.valuator_number { number = 'Some(' + n.str() + ')' }
	mut scroll := 'None'
	if n := value.scroll_value { scroll = 'Some(' + debug_f32(n, h) + ')' }
	return 'ScrollAxisState { valuator_number: ' + number + ', multiplier: ' + multiplier + ', scroll_value: ' + scroll + ' }'
}

pub fn pointer_device_state_debug(value &PointerDeviceState, h &Host) string {
	horizontal := scroll_axis_state_debug(&value.horizontal, h)
	vertical := scroll_axis_state_debug(&value.vertical, h)
	return 'PointerDeviceState { horizontal: ' + horizontal + ', vertical: ' + vertical + ' }'
}

fn debug_f32(value f32, h &Host) string {
	r := query(h, Request{ op: .rust_debug_f32, float_value: value }) or { panic(err.msg()) }
	if r.texts.len != 1 { panic('Rust f32 Debug adapter must return one string') }
	return r.texts[0].clone()
}

pub fn (e &EventHandlerError) msg() string { return event_handler_error_display(e) }

pub fn (e &EventHandlerError) code() int { return int(e.kind) + 1 }

fn display_f32(value f32, h &Host) string {
	r := query(h, Request{ op: .rust_display_f32, float_value: value }) or { panic(err.msg()) }
	if r.texts.len != 1 { panic('Rust f32 Display adapter must return one string') }
	return r.texts[0].clone()
}

fn debug_string(value string, h &Host) string {
	r := query(h, Request{ op: .rust_debug_string, texts: [value] }) or { panic(err.msg()) }
	if r.texts.len != 1 { panic('Rust string Debug adapter must return one string') }
	return r.texts[0].clone()
}

fn cursor_names_debug(names &[]string, h &Host) string {
	mut values := []string{}
	for name in names { values << debug_string(name.clone(), h) }
	return '[' + values.join(', ') + ']'
}

pub fn cursor_style_debug(value CursorStyle) string {
	return match value {
		.arrow { 'Arrow' }
		.ibeam { 'IBeam' }
		.crosshair { 'Crosshair' }
		.closed_hand { 'ClosedHand' }
		.open_hand { 'OpenHand' }
		.pointing_hand { 'PointingHand' }
		.resize_left { 'ResizeLeft' }
		.resize_right { 'ResizeRight' }
		.resize_left_right { 'ResizeLeftRight' }
		.resize_up { 'ResizeUp' }
		.resize_down { 'ResizeDown' }
		.resize_up_down { 'ResizeUpDown' }
		.resize_up_left_down_right { 'ResizeUpLeftDownRight' }
		.resize_up_right_down_left { 'ResizeUpRightDownLeft' }
		.resize_column { 'ResizeColumn' }
		.resize_row { 'ResizeRow' }
		.ibeam_cursor_for_vertical_layout { 'IBeamCursorForVerticalLayout' }
		.operation_not_allowed { 'OperationNotAllowed' }
		.drag_link { 'DragLink' }
		.drag_copy { 'DragCopy' }
		.contextual_menu { 'ContextualMenu' }
	}
}
