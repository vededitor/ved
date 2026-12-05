// SPDX-License-Identifier: Apache-2.0
module ioswindow

import math

fn (pin &WindowPin) notify(kind CallbackKind, event CallbackEvent) {
	_ = pin.with_callback(kind, event) or { CallbackResult{} }
}

pub fn (pin &WindowPin) handle_touch(touch &NativeHandle, _event ?&NativeHandle) {
	state := pin.owner.get()
	env := state.environment.get()
	id := env.api.touch_id(&env.native, touch)
	pin.handle_touch_sample(touch, id)
}

fn (pin &WindowPin) handle_touch_sample(touch &NativeHandle, id u64) {
	state := pin.owner.get()
	env := state.environment.get()
	sample := env.api.touch(&env.native, touch, &state.view)
	lock state.data {
		state.data.mouse_position = sample.position
	}
	event := TouchEvent{ id: id, phase: sample.phase, position: sample.position, force: sample.force }
	pin.handle_keyboard_dismiss_touch(event)
	pin.notify(.input, CallbackEvent{ kind: .input, input: PlatformInput{ kind: .touch, touch: event } })
}

pub fn (pin &WindowPin) handle_scroll(recognizer &NativeHandle) {
	state := pin.owner.get()
	env := state.environment.get()
	event := env.api.scroll_event(&env.native, recognizer, &state.view) or { return }
	lock state.data {
		state.data.mouse_position = event.position
		state.data.modifiers = event.modifiers
	}
	pin.notify(.input, CallbackEvent{ kind: .input, input: PlatformInput{ kind: .scroll, scroll: event } })
}

pub fn (pin &WindowPin) begin_back_gesture(recognizer &NativeHandle) bool {
	state := pin.owner.get()
	env := state.environment.get()
	start := env.api.gesture_location(&env.native, recognizer, &state.view)
	result := pin.with_callback(.input, CallbackEvent{ kind: .input, input: PlatformInput{ kind: .back_gesture, back: BackGestureEvent{ phase: .started, start_position: start } } }) or { CallbackResult{} }
	claimed := result.dispatch.default_prevented
	lock state.data {
		state.data.back_gesture_start = if claimed { ?Point(start) } else { none }
	}
	return claimed
}

pub fn (pin &WindowPin) handle_back_gesture(recognizer &NativeHandle) {
	state := pin.owner.get()
	env := state.environment.get()
	mut starts := []Point{}
	rlock state.data {
		if start := state.data.back_gesture_start { starts << start }
	}
	if starts.len == 0 { return }
	event := env.api.back_event(&env.native, recognizer, &state.view, starts[0]) or { return }
	if event.phase in [.committed, .cancelled] {
		lock state.data {
			state.data.back_gesture_start = none
		}
	}
	pin.notify(.input, CallbackEvent{ kind: .input, input: PlatformInput{ kind: .back_gesture, back: event } })
}

fn (pin &WindowPin) handle_keyboard_dismiss_touch(event TouchEvent) {
	state := pin.owner.get()
	mut hide := false
	lock state.data {
		if state.data.keyboard_height <= 0 {
			state.data.keyboard_dismiss_touch = none
			return
		}
		match event.phase {
			.started {
				if _ := state.data.keyboard_dismiss_touch {
				} else {
					state.data.keyboard_dismiss_touch = KeyboardDismissTouch{ id: event.id, start_position: event.position }
				}
			}
			.moved {
				touch := state.data.keyboard_dismiss_touch or { return }
				if touch.id != event.id { return }
				delta := Point{ x: event.position.x - touch.start_position.x, y: event.position.y - touch.start_position.y }
				if delta.y >= keyboard_dismiss_distance && math.abs(delta.y) > math.abs(delta.x) * 1.25 {
					state.data.keyboard_dismiss_touch = none
					hide = true
				}
			}
			.ended, .cancelled {
				if touch := state.data.keyboard_dismiss_touch {
					if touch.id == event.id { state.data.keyboard_dismiss_touch = none }
				}
			}
		}
	}
	if hide { pin.hide_keyboard() }
}

pub fn (pin &WindowPin) request_frame() {
	pin.notify(.request_frame, CallbackEvent{ kind: .request_frame })
}

fn (pin &WindowPin) safe_area_insets() Edges {
	state := pin.owner.get()
	env := state.environment.get()
	return env.api.snapshot(&env.native, &state.view).safe_area
}

fn (pin &WindowPin) current_insets() WindowInsets {
	state := pin.owner.get()
	safe := pin.safe_area_insets()
	mut height := f32(0)
	rlock state.data {
		height = state.data.keyboard_height
	}
	return WindowInsets{ safe_area: safe, ime: Edges{ bottom: height }, corner_radii: pin.display_corner_radii() }
}

fn (pin &WindowPin) display_corner_radii() Corners {
	state := pin.owner.get()
	env := state.environment.get()
	if !reports_corner_radii(env, &state.view) { return Corners{} }
	return env.api.snapshot(&env.native, &state.view).radii
}

fn (pin &WindowPin) notify_insets_changed() {
	pin.notify(.insets, CallbackEvent{ kind: .insets })
}

fn (pin &WindowPin) notify_appearance_changed() {
	pin.notify(.appearance, CallbackEvent{ kind: .appearance })
}

pub fn (pin &WindowPin) set_keyboard_height(height f32) {
	value := if height > 0 { height } else { f32(0) }
	state := pin.owner.get()
	lock state.data {
		if math.abs(state.data.keyboard_height - value) <= 0.5 { return }
		state.data.keyboard_height = value
		if value <= 0 { state.data.keyboard_dismiss_touch = none }
	}
	pin.notify_insets_changed()
}

pub fn (pin &WindowPin) show_keyboard() {
	state := pin.owner.get()
	pin.apply(&state.text_input_view, NativeCommand{ kind: .set_keyboard_visible, enabled: true })
}

pub fn (pin &WindowPin) hide_keyboard() {
	state := pin.owner.get()
	pin.apply(&state.text_input_view, NativeCommand{ kind: .set_keyboard_visible, enabled: false })
}

pub fn (pin &WindowPin) notify_active_status_change(active bool) {
	pin.log('GPUI iOS: Window active status changed to: ${active}')
	pin.notify(.active, CallbackEvent{ kind: .active, active: active })
}

pub fn (pin &WindowPin) notify_visibility_change(visibility Visibility) {
	state := pin.owner.get()
	mut changed := false
	lock state.data {
		changed = state.data.visibility != visibility
		state.data.visibility = visibility
	}
	if changed {
		pin.notify(.visibility, CallbackEvent{ kind: .visibility, visibility: visibility })
	}
}

pub fn (pin &WindowPin) handle_layout_change() {
	state := pin.owner.get()
	env := state.environment.get()
	view_bounds := env.api.snapshot(&env.native, &state.view).bounds
	mut display := env.api.window_display(&env.native, &state.window)
	defer { display.drop() }
	mut display_changed := false
	lock state.data {
		display_changed = state.data.display_id != display.id
		state.data.display_id = display.id
	}
	if display_changed { pin.notify(.display_changed, CallbackEvent{ kind: .display_changed }) }
	width := f32(view_bounds.size.width)
	height := f32(view_bounds.size.height)
	new_scale := display.scale
	mut old_bounds := Bounds{}
	mut old_scale := f32(0)
	rlock state.data {
		old_bounds = state.data.bounds
		old_scale = state.data.scale_factor
	}
	new_size := Size{ width: width, height: height }
	pin.notify_insets_changed()
	if old_bounds.size == new_size && math.abs(old_scale - new_scale) < 0.01 { return }
	pin.log('GPUI iOS: Layout changed — ${old_bounds.size} @${old_scale:.1f}x → ${new_size} @${new_scale:.1f}x')
	lock state.data {
		state.data.bounds = Bounds{ size: new_size }
		state.data.scale_factor = new_scale
	}
	mut layer := env.api.related(&env.native, &state.view, .layer)
	defer { layer.drop() }
	env.api.apply(&env.native, &layer, NativeCommand{ kind: .set_contents_scale, scalar: f64(new_scale) }, &[]NativeHandle{})
	lock state.renderer {
		env.api.drawable_size(&env.native, &state.renderer.renderers[0], PixelSize{ width: i32(width * new_scale), height: i32(height * new_scale) })
	}
	pin.notify(.resize, CallbackEvent{ kind: .resize, size: new_size, scale: new_scale })
}
