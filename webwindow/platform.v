// SPDX-License-Identifier: Apache-2.0
module webwindow

pub fn (window &'a WebWindow) window_handle['a]() !WindowHandle['a] {
	return WindowHandle['a]{ window: window, canvas: &window.inner.inner.get().canvas }
}

pub fn (window &WebWindow) display_handle() !DisplayHandle { return DisplayHandle{} }

pub fn (window &WebWindow) bounds() Bounds {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.bounds
	}
}

pub fn (window &WebWindow) is_maximized() bool { return false }

pub fn (window &WebWindow) window_bounds() WindowBounds {
	return WindowBounds{ bounds: window.bounds() }
}

pub fn (window &WebWindow) content_size() Size {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.bounds.size
	}
}

pub fn (mut window WebWindow) resize(size Size) {
	inner := window.inner.inner.get()
	width_property := 'width'
	width := '${display_number_f32(size.width)}px'
	height := '${display_number_f32(size.height)}px'
	inner.host.set_style_property(&inner.canvas, &width_property, &width) or {}
	inner.host.viewport_set_canvas_height(&inner.viewport, &inner.canvas, &height)
}

pub fn (window &WebWindow) scale_factor() f32 {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.scale_factor
	}
}

pub fn (window &WebWindow) appearance() WindowAppearance {
	inner := window.inner.inner.get()
	return current_appearance(&inner.browser_window, &inner.host)
}

pub fn (window &WebWindow) display() NativeHandle { return window.display.clone() }

pub fn (window &WebWindow) mouse_position() Point {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.mouse_position
	}
}

pub fn (window &WebWindow) modifiers() Modifiers {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.modifiers
	}
}

pub fn (window &WebWindow) capslock() Capslock {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.capslock
	}
}

pub fn (mut window WebWindow) set_input_handler(handler InputHandler) {
	window.inner.set_input_handler(handler)
}

pub fn (window &WindowRef) set_input_handler(handler InputHandler) {
	inner := window.inner.get()
	lock inner.state {
		inner.state.input_handlers.clear()
		inner.state.input_handlers << handler
	}
}

pub fn (mut window WebWindow) take_input_handler() ?InputHandler {
	inner := window.inner.inner.get()
	lock inner.state {
		if inner.state.input_handlers.len == 0 { return none }
		return inner.state.input_handlers.pop()
	}
}

pub fn (mut window WebWindow) set_text_input_configuration(configuration TextInputConfiguration) {
	inner := window.inner.inner.get()
	mut owned_configuration := configuration
	inner.host.ime_apply_configuration(&inner.ime_mirror, &owned_configuration)
	owned_configuration.drop()
}

pub fn (window &WebWindow) show_soft_keyboard() {
	inner := window.inner.inner.get()
	inner.host.show_virtual_keyboard(window.inner.clone())
}

pub fn (window &WebWindow) hide_soft_keyboard() {
	inner := window.inner.inner.get()
	if !inner.touch_input { return }
	inner.host.set_virtual_keyboard_enabled(&window.inner, false)
	// Restart the browser input session without a software keyboard, but
	// keep receiving hardware keys that can move the caret back into an
	// editable region. GPUI focus, not this DOM element, owns their target.
	window.inner.set_focus_status_suppressed(true)
	inner.host.ime_blur(&inner.ime_mirror)
	window.inner.set_focus_status_suppressed(false)
	// Chrome can coalesce a same-task blur/focus and leave the keyboard
	// visible. Restore the hardware-key receiver after this task instead.
	callback := inner.host.make_closure(WindowClosure{ kind: .restore_keyboard, weak: [window.inner.downgrade()] })
	_ = inner.host.set_timeout(&inner.browser_window, callback) or {
		message := 'failed to restore keyboard event receiver: ${err.msg()}'
		inner.host.warn(&message)
		i32(0)
	}
}

pub fn (window &WindowRef) set_focus_status_suppressed(suppressed bool) {
	inner := window.inner.get()
	lock inner.control {
		inner.control.suppress_focus_status_events = suppressed
	}
}

pub fn (window &WindowRef) focus_status_suppressed() bool {
	inner := window.inner.get()
	rlock inner.control {
		return inner.control.suppress_focus_status_events
	}
}

fn (window &WindowRef) restore_keyboard_receiver() {
	inner := window.inner.get()
	if inner.host.ime_keyboard_enabled(&inner.ime_mirror) { return }
	mut active := false
	rlock inner.state {
		active = inner.state.is_active
	}
	if !active { return }
	window.set_focus_status_suppressed(true)
	inner.host.ime_focus(&inner.ime_mirror)
	window.set_focus_status_suppressed(false)
}

pub fn (window &WebWindow) visual_viewport_bounds() Bounds {
	inner := window.inner.inner.get()
	return inner.host.viewport_visible_bounds(&inner.viewport)
}

pub fn (window &WebWindow) prepare_frame() bool { return window.inner.sample_viewport() }

pub fn (window &WebWindow) insets() WindowInsets {
	inner := window.inner.inner.get()
	return inner.host.viewport_insets(&inner.viewport)
}

pub fn (window &WebWindow) text_input_state_changed(change TextInputStateChange) {
	inner := window.inner.inner.get()
	// React to editability transitions, not each frame: manually dismissing
	// the keyboard must remain effective until another editing gesture.
	// On desktop, the DOM input remains the keyboard event receiver even
	// when GPUI focuses a read-only surface. Blurring it would also disable
	// hardware shortcuts, unlike a native window.
	if inner.touch_input {
		match change {
			.focus_gained { window.show_soft_keyboard() }
			.focus_lost { window.hide_soft_keyboard() }
			.selection_changed, .content_changed {}
		}
		return
	}
	match change {
		.focus_gained {
			inner.host.ime_set_read_only(&inner.ime_mirror, false)
			if !inner.host.ime_is_focused(&inner.ime_mirror) {
				inner.host.focus_ime_mirror(window.inner.clone())
			}
		}
		.focus_lost { inner.host.ime_set_read_only(&inner.ime_mirror, true) }
		.selection_changed, .content_changed {}
	}
}

pub fn (window &WebWindow) prompt(_level PromptLevel, _message &string, _detail ?&string, _answers &[]PromptButton) ?PromptReceiver {
	return none
}

pub fn (window &WebWindow) activate() {
	inner := window.inner.inner.get()
	lock inner.state {
		inner.state.is_active = true
	}
}

pub fn (window &WebWindow) is_active() bool {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.is_active
	}
}

pub fn (window &WebWindow) visibility() WindowVisibility {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.visibility
	}
}

pub fn (window &WebWindow) is_hovered() bool {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.is_hovered
	}
}

pub fn (window &WebWindow) background_appearance() WindowBackgroundAppearance { return .opaque }

pub fn (mut window WebWindow) set_title(title &string) {
	inner := window.inner.inner.get()
	lock inner.state {
		inner.state.title = title.clone()
	}
	mut document := inner.host.document(&inner.browser_window)
	if !document.is_empty() { inner.host.document_set_title(&document, title) }
	document.release()
}

pub fn (window &WebWindow) set_background_appearance(_background WindowBackgroundAppearance) {}

pub fn (window &WebWindow) minimize() {
	message := 'WebWindow::minimize is not supported in the browser'
	window.inner.inner.get().host.warn(&message)
}

pub fn (window &WebWindow) zoom() {
	message := 'WebWindow::zoom is not supported in the browser'
	window.inner.inner.get().host.warn(&message)
}

pub fn (window &WebWindow) toggle_fullscreen() {
	inner := window.inner.inner.get()
	mut document := inner.host.document(&inner.browser_window)
	if document.is_empty() { return }
	// `is_fullscreen` is updated by the `fullscreenchange` listener once
	// the transition actually happens (or not, if the request fails).
	if inner.host.document_fullscreen(&document) {
		inner.host.exit_fullscreen(&document)
	} else {
		inner.host.request_fullscreen(&inner.canvas) or {}
	}
	document.release()
}

pub fn (window &WebWindow) is_fullscreen() bool {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.state.is_fullscreen
	}
}

// Hold the inner window weakly: the waker is stored in the window's
// invalidator, and `callbacks.request_frame` captures a clone of that
// invalidator, so a strong reference here would form a cycle and leak
// the window on close.
pub fn (window &WebWindow) frame_waker() FrameWaker {
	return FrameWaker{ inner: window.inner.downgrade() }
}

// The browser is the only display, and it never changes.
pub fn (window &WebWindow) on_display_changed(callback Callback) { drop_owned(callback) }

pub fn (window &WebWindow) draw(scene &Scene) { window.inner.draw(scene) }

pub fn (window &WindowRef) draw(scene &Scene) {
	inner := window.inner.get()
	mut pending := ?PhysicalSize(none)
	lock inner.control {
		pending = inner.control.pending_physical_size
		inner.control.pending_physical_size = none
	}
	if size := pending {
		if inner.host.canvas_width(&inner.canvas) != size.width || inner.host.canvas_height(&inner.canvas) != size.height {
			inner.host.canvas_set_width(&inner.canvas, size.width)
			inner.host.canvas_set_height(&inner.canvas, size.height)
		}
		lock inner.state {
			inner.host.renderer_update_size(&inner.state.renderer, DrawableSize{ width: i32(size.width), height: i32(size.height) })
		}
	}
	lock inner.state {
		inner.host.renderer_draw(&inner.state.renderer, scene)
	}
}

pub fn (window &WebWindow) sprite_atlas() NativeHandle {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.host.renderer_atlas(&inner.state.renderer)
	}
}

pub fn (window &WebWindow) is_subpixel_rendering_supported() bool {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.host.renderer_dual_source_blending(&inner.state.renderer)
	}
}

pub fn (window &WebWindow) gpu_specs() ?GpuSpecs {
	inner := window.inner.inner.get()
	rlock inner.state {
		return inner.host.renderer_gpu_specs(&inner.state.renderer)
	}
}

pub fn (window &WebWindow) update_ime_position(_bounds Bounds) {}

pub fn (window &WebWindow) request_decorations(_decorations WindowDecorations) {}

pub fn (window &WebWindow) show_window_menu(_position Point) {}

pub fn (window &WebWindow) start_window_move() {}

pub fn (window &WebWindow) start_window_resize(_edge ResizeEdge) {}

pub fn (window &WebWindow) window_decorations() Decorations { return .server }

pub fn (mut window WebWindow) set_app_id(_app_id &string) {}

pub fn browser_window_controls() WindowControls {
	return WindowControls{ fullscreen: true, maximize: false, minimize: false, window_menu: false }
}

pub fn (window &WebWindow) window_controls() WindowControls { return browser_window_controls() }

pub fn (window &WebWindow) set_client_inset(_inset f32) {}

pub fn (window &WebWindow) on_request_frame(callback Callback) {
	window.inner.set_callback(.request_frame, callback)
}

pub fn (window &WebWindow) on_input(callback Callback) {
	window.inner.set_callback(.input, callback)
}

pub fn (window &WebWindow) on_active_status_change(callback Callback) {
	window.inner.set_callback(.active_status_change, callback)
}

pub fn (window &WebWindow) on_visibility_change(callback Callback) {
	window.inner.set_callback(.visibility_change, callback)
}

pub fn (window &WebWindow) on_hover_status_change(callback Callback) {
	window.inner.set_callback(.hover_status_change, callback)
}

pub fn (window &WebWindow) on_resize(callback Callback) {
	window.inner.set_callback(.resize, callback)
}

pub fn (window &WebWindow) on_visual_viewport_changed(callback Callback) {
	window.inner.set_callback(.visual_viewport_changed, callback)
}

pub fn (window &WebWindow) on_moved(callback Callback) {
	window.inner.set_callback(.moved, callback)
}

pub fn (window &WebWindow) on_should_close(callback Callback) {
	window.inner.set_callback(.should_close, callback)
}

pub fn (window &WebWindow) on_close(callback Callback) {
	window.inner.set_callback(.close, callback)
}

pub fn (window &WebWindow) on_hit_test_window_control(callback Callback) {
	window.inner.set_callback(.hit_test_window_control, callback)
}

pub fn (window &WebWindow) on_appearance_changed(callback Callback) {
	window.inner.set_callback(.appearance_changed, callback)
}
