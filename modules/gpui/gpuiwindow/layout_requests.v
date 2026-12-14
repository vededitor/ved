// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct NativeLayoutRequest implements IClone {
pub mut:
	scope               string
	style               NativeStyle
	rem_size            f32
	scale_factor        f32
	children            []u64
	measure_callback_id ?u64
	key                 ?MeasureKey
}

pub struct NativeLayoutBoundsInput {
pub mut:
	layout_id    u64
	scale_factor f32
}

fn (window &Window) assert_layout_engine_available() {
	assert !window.render.layout_engine_taken, 'layout engine is already borrowed by compute_layout'
}

pub fn (mut window Window) request_layout(style NativeStyle, children []u64, mut cx App) !u64 {
	window.invalidator.debug_assert_prepaint(&cx)
	window.assert_layout_engine_available()
	cx.render.layout_id_buffer.clear()
	cx.render.layout_id_buffer << children
	request := NativeLayoutRequest{ scope: window.render.element_id_stack.hash(), style: style, rem_size: window.rem_size(), scale_factor: window.state.scale_factor, children: cx.render.layout_id_buffer.clone() }
	result := cx.native_value[RenderIdResult](HostRequest{ kind: 'layout_engine.request_layout', window_id: window.window_id_value(), payload: json2.encode(request) })!
	return result.value
}

// Unkeyed measurement always declines cache reuse, even for identical inputs.
pub fn (mut window Window) request_measured_layout(style NativeStyle, measure SimpleMeasureCallback, mut cx App) !u64 {
	return window.register_layout_measure(style, LayoutMeasure{ key: MeasureKey{ type_name: '()' }, reuse: measure_never_reuse, simple_measure: measure }, mut cx)!
}

pub fn (mut window Window) request_keyed_measured_layout(style NativeStyle, key MeasureKey, measure SimpleMeasureCallback, mut cx App) !u64 {
	return window.register_layout_measure(style, LayoutMeasure{ key: key, reuse: measure_equal, simple_measure: measure }, mut cx)!
}

pub fn (mut window Window) request_keyed_measure(style NativeStyle, key MeasureKey, reuse MeasureReuse, measure MeasureCallback, mut cx App) !u64 {
	return window.register_layout_measure(style, LayoutMeasure{ key: key, reuse: reuse, measure: measure }, mut cx)!
}

fn (mut window Window) register_layout_measure(style NativeStyle, registration LayoutMeasure, mut cx App) !u64 {
	window.invalidator.debug_assert_prepaint(&cx)
	window.assert_layout_engine_available()
	callback_id := cx.allocate_id()
	window.render.layout_measures[callback_id] = registration.clone()
	request := NativeLayoutRequest{ scope: window.render.element_id_stack.hash(), style: style, rem_size: window.rem_size(), scale_factor: window.state.scale_factor, measure_callback_id: callback_id, key: registration.key.clone() }
	result := cx.native_value[RenderIdResult](HostRequest{ kind: 'layout_engine.request_keyed_measure', window_id: window.window_id_value(), payload: json2.encode(request) }) or {
		window.render.layout_measures.delete(callback_id)
		return err
	}
	return result.value
}

// Native layout invokes these registered V callbacks synchronously with the
// same mutable Window and App it received in compute_layout.
pub fn (mut window Window) measure_layout(callback_id u64, known KnownSize, available AvailableSize, final_measure bool, mut cx App) !Size {
	callback := window.render.layout_measure(callback_id) or { return error('layout measurement callback is unavailable') }
	if simple := callback.simple_measure { return simple(known, available, mut window, mut cx)! }
	return callback.measure(callback.key.clone(), known, available, final_measure, mut window, mut cx)!
}

// The native engine releases this registration when a measured node or its
// callback is dropped; the V registry owns its key for that exact lifetime.
pub fn (mut window Window) release_layout_measure(callback_id u64) {
	window.render.layout_measures.delete(callback_id)
}

pub fn (mut window Window) reuse_layout_measure(callback_id u64, previous_id u64) !bool {
	mut current := window.render.layout_measure(callback_id) or { return error('layout measurement callback is unavailable') }
	mut previous := window.render.layout_measure(previous_id) or { return error('previous layout measurement callback is unavailable') }
	result := current.reuse(mut current.key, mut previous.key)
	window.render.layout_measures[callback_id] = current
	window.render.layout_measures[previous_id] = previous
	return result
}

pub fn (mut window Window) compute_layout(layout_id u64, available AvailableSize, mut cx App) ! {
	window.invalidator.debug_assert_prepaint(&cx)
	window.assert_layout_engine_available()
	callback := cx.render.layout_compute or { return error('native layout_engine.compute_layout callback is unavailable') }
	window.render.layout_engine_taken = true
	defer { window.render.layout_engine_taken = false }
	callback(layout_id, available, mut window, mut cx)!
}

pub fn (mut window Window) layout_bounds(layout_id u64, mut cx App) !Bounds {
	window.invalidator.debug_assert_prepaint(&cx)
	window.assert_layout_engine_available()
	result := cx.native_value[RenderBoundsResult](HostRequest{ kind: 'layout_engine.layout_bounds', window_id: window.window_id_value(), payload: json2.encode(NativeLayoutBoundsInput{ layout_id: layout_id, scale_factor: window.state.scale_factor }) })!
	mut bounds := result.bounds
	bounds.origin = bounds.origin.add(window.pixel_snap_point(window.element_offset(&cx)))
	return bounds
}

pub fn (mut window Window) insert_hitbox(bounds Bounds, behavior HitboxBehavior, cx &App) Hitbox {
	window.invalidator.debug_assert_prepaint(cx)
	id := window.render.next_hitbox_id
	window.render.next_hitbox_id++
	hitbox := Hitbox{ id: id, bounds: bounds, content_mask: window.content_mask(cx), behavior: behavior }
	window.next_frame.hitboxes << hitbox
	return hitbox
}

pub fn (mut window Window) insert_window_control_hitbox(area WindowControlArea, hitbox Hitbox, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	window.next_frame.window_control_hitboxes << WindowControlHitbox{ area: area, hitbox: hitbox }
}

pub fn (mut window Window) set_key_context(context KeyContext, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	window.next_frame.dispatch_tree.set_key_context(context)
}

pub fn (mut window Window) set_focus_handle(handle &FocusHandle, cx &App) {
	window.invalidator.debug_assert_prepaint(cx)
	if window.state.focus == ?u64(handle.id) { window.next_frame.focus = handle.id }
	window.next_frame.dispatch_tree.set_focus_id(handle.id)
}

pub fn (mut window Window) set_view_id(view_id u64, cx &App) {
	window.invalidator.debug_assert_prepaint(cx)
	window.next_frame.dispatch_tree.set_view_id(view_id)
}
