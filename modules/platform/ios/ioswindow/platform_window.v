// SPDX-License-Identifier: Apache-2.0
module ioswindow

pub struct WindowHandle['a] implements Owned {
pub:
	native           &'a NativeLease
	raw_view_pointer u64
}

pub struct DisplayHandle['a] implements Owned {
pub:
	window &'a NativeLease
}

pub struct PromptReceiver implements Owned, Drop {
mut:
	owner NativeHandle @[required]
}

fn (mut receiver PromptReceiver) drop() { receiver.owner.drop() }

pub fn (scene &'a Scene) lease['a]() &'a NativeLease { return scene.native.lease() }

pub fn (window &'a IosWindow) window_handle['a]() !WindowHandle['a] {
	state := window.deref().owner.get()
	env := state.environment.get()
	pointer := env.api.snapshot(&env.native, &state.view).raw_view_pointer
	if pointer == 0 { return error('window handle unavailable') }
	return WindowHandle{ native: state.view.lease(), raw_view_pointer: pointer }
}

pub fn (window &'a IosWindow) display_handle['a]() !DisplayHandle['a] {
	return DisplayHandle{ window: window.deref().native_lease() }
}

pub fn (window &IosWindow) bounds() Bounds {
	state := window.deref().owner.get()
	rlock state.data {
		return state.data.bounds
	}
}

pub fn (window &IosWindow) is_maximized() bool { return true }

pub fn (window &IosWindow) window_bounds() WindowBounds {
	return WindowBounds{ bounds: window.bounds() }
}

pub fn (window &IosWindow) content_size() Size { return window.bounds().size }

pub fn (mut window IosWindow) resize(_size Size) {
	// iOS windows cannot be resized programmatically
}

pub fn (window &IosWindow) scale_factor() f32 {
	state := window.deref().owner.get()
	rlock state.data {
		return state.data.scale_factor
	}
}

pub fn (window &IosWindow) appearance() Appearance {
	state := window.deref().owner.get()
	env := state.environment.get()
	return if env.api.snapshot(&env.native, &state.view).dark_appearance {
		Appearance.dark
	} else {
		Appearance.light
	}
}

pub fn (window &IosWindow) display() ?Display {
	state := window.deref().owner.get()
	env := state.environment.get()
	return env.api.window_display(&env.native, &state.window)
}

pub fn (window &IosWindow) on_display_changed(callback Callback) {
	window.deref().set_callback(.display_changed, callback)
}

pub fn (window &IosWindow) mouse_position() Point {
	state := window.deref().owner.get()
	rlock state.data {
		return state.data.mouse_position
	}
}

pub fn (window &IosWindow) modifiers() Modifiers {
	state := window.deref().owner.get()
	rlock state.data {
		return state.data.modifiers
	}
}

pub fn (window &IosWindow) capslock() Capslock {
	// Would need to check UIKeyModifierFlags
	return Capslock{}
}

pub fn (mut window IosWindow) set_input_handler(handler InputHandler) {
	pin := window.deref()
	state := pin.owner.get()
	pin.apply(&state.text_input_view, NativeCommand{ kind: .set_input_field, focus_id: handler.focus_id })
	lock state.callbacks {
		state.callbacks.handler_generation++
		state.callbacks.handlers = [handler]
	}
	pin.apply(&state.text_input_view, NativeCommand{ kind: .refresh_keyboard })
}

pub fn (mut window IosWindow) take_input_handler() InputHandlers {
	pin := window.deref()
	state := pin.owner.get()
	mut result := InputHandlers{}
	lock state.callbacks {
		state.callbacks.handler_generation++
		if state.callbacks.handlers.len > 0 { result.values << state.callbacks.handlers.pop() }
	}
	pin.apply(&state.text_input_view, NativeCommand{ kind: .refresh_keyboard })
	return result
}

pub fn (window &IosWindow) prompt(_level PromptLevel, _message &string, _detail ?&string, _answers &[]PromptButton) ?PromptReceiver {
	return none
}

pub fn (window &IosWindow) activate() {
	pin := window.deref()
	state := pin.owner.get()
	pin.apply(&state.window, NativeCommand{ kind: .make_key_visible })
}

pub fn (window &IosWindow) is_active() bool {
	state := window.deref().owner.get()
	env := state.environment.get()
	return env.api.snapshot(&env.native, &state.window).key_window
}

pub fn (window &IosWindow) is_hovered() bool {
	// Hover isn't really applicable on iOS
	return false
}

pub fn (mut window IosWindow) set_title(_title &string) {
	// iOS apps don't have window titles
}

pub fn (window &IosWindow) background_appearance() BackgroundAppearance { return .opaque }

pub fn (window &IosWindow) set_background_appearance(_appearance BackgroundAppearance) {
	// Could adjust view background color
}

pub fn (window &IosWindow) minimize() {
	// iOS apps cannot be minimized
}

pub fn (window &IosWindow) zoom() {
	// iOS apps cannot be zoomed
}

pub fn (window &IosWindow) toggle_fullscreen() {
	// iOS apps are always fullscreen
}

pub fn (window &IosWindow) is_fullscreen() bool { return true }

pub fn (window &IosWindow) on_request_frame(callback Callback) {
	window.deref().set_callback(.request_frame, callback)
}

pub fn (window &IosWindow) on_input(callback Callback) {
	window.deref().set_callback(.input, callback)
}

pub fn (window &IosWindow) on_active_status_change(callback Callback) {
	window.deref().set_callback(.active, callback)
}

pub fn (window &IosWindow) visibility() Visibility {
	state := window.deref().owner.get()
	rlock state.data {
		return state.data.visibility
	}
}

pub fn (window &IosWindow) on_visibility_change(callback Callback) {
	window.deref().set_callback(.visibility, callback)
}

pub fn (window &IosWindow) on_hover_status_change(callback Callback) {
	window.deref().set_callback(.hover, callback)
}

pub fn (window &IosWindow) on_resize(callback Callback) {
	window.deref().set_callback(.resize, callback)
}

pub fn (window &IosWindow) on_moved(callback Callback) {
	window.deref().set_callback(.moved, callback)
}

pub fn (window &IosWindow) on_should_close(callback Callback) {
	window.deref().set_callback(.should_close, callback)
}

pub fn (window &IosWindow) on_hit_test_window_control(callback Callback) {
	window.deref().set_callback(.hit_test, callback)
}

pub fn (window &IosWindow) on_close(callback Callback) {
	window.deref().set_callback(.close, callback)
}

pub fn (window &IosWindow) on_appearance_changed(callback Callback) {
	window.deref().set_callback(.appearance, callback)
}

pub fn (window &IosWindow) draw(scene &Scene) {
	state := window.deref().owner.get()
	env := state.environment.get()
	lock state.renderer {
		env.api.draw(&env.native, &state.renderer.renderers[0], scene)
	}
}

pub fn (window &IosWindow) sprite_atlas() NativeHandle {
	state := window.deref().owner.get()
	env := state.environment.get()
	lock state.renderer {
		return env.api.sprite_atlas(&env.native, &state.renderer.renderers[0])
	}
}

pub fn (window &IosWindow) is_subpixel_rendering_supported() bool { return false }

pub fn (window &IosWindow) gpu_specs() ?GpuSpecs { return none }

pub fn (window &IosWindow) update_ime_position(_bounds Bounds) {
	// iOS handles IME positioning automatically
}

pub fn (window &IosWindow) insets() WindowInsets { return window.deref().current_insets() }

pub fn (window &IosWindow) on_insets_changed(callback Callback) {
	window.deref().set_callback(.insets, callback)
}

pub fn (window &IosWindow) show_soft_keyboard() { window.deref().show_keyboard() }

pub fn (window &IosWindow) hide_soft_keyboard() { window.deref().hide_keyboard() }

pub fn (window &IosWindow) text_input_state_changed(change TextInputStateChange) {
	pin := window.deref()
	state := pin.owner.get()
	pin.apply(&state.text_input_view, NativeCommand{ kind: .state_changed, change: change })
}

pub fn (mut window IosWindow) set_text_input_configuration(configuration TextInputConfiguration) {
	pin := window.deref()
	state := pin.owner.get()
	pin.apply(&state.text_input_view, NativeCommand{ kind: .text_configuration, configuration: configuration })
}
