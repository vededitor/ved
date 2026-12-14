// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub fn (mut window Window) handle_input(focus_handle &FocusHandle, handler_id u64, mut cx App) {
	window.invalidator.debug_assert_paint(&cx)
	if window.state.focus == ?u64(focus_handle.id) {
		window.next_frame.input_handlers << ?PlatformInputHandler(PlatformInputHandler{ id: handler_id, focus: focus_handle.id })
	} else {
		// The rejected Rust InputHandler argument is dropped even though no
		// platform wrapper is installed for an unfocused component.
		cx.release_input_handler(handler_id)
	}
}

pub fn (window &Window) notify_text_input_changed(focus_handle &FocusHandle, mut cx App) {
	if window.input.focused_text_input == ?u64(focus_handle.id) && window.state.focus == ?u64(focus_handle.id) {
		cx.emit(HostEffect{ kind: 'platform.text_input_state_changed', window_id: window.window_id_value(), message: 'content_changed' })
	}
}

pub fn (window &Window) notify_text_selection_changed(focus_handle &FocusHandle, mut cx App) {
	if window.input.focused_text_input == ?u64(focus_handle.id) && window.state.focus == ?u64(focus_handle.id) {
		cx.emit(HostEffect{ kind: 'platform.text_input_state_changed', window_id: window.window_id_value(), message: 'selection_changed' })
	}
}

pub fn (mut window Window) apply_text_input_configuration(mut cx App) ! {
	mut configuration := (&cx.input).default_text_input_configuration.clone()
	if handler := cx.input.input_handler(window.window_id_value()) {
		cx.set_input_handler(window.window_id_value(), none)
		result := window.query_input_configuration(handler.id, mut cx) or {
			cx.set_input_handler(window.window_id_value(), handler)
			return err
		}
		cx.set_input_handler(window.window_id_value(), handler)
		configuration = result.clone()
	}
	if old := (&window.input).last_text_input_configuration {
		if old == configuration { return }
	}
	cx.emit(HostEffect{ kind: 'platform.set_text_input_configuration', window_id: window.window_id_value(), payload: json2.encode(configuration.clone()) })
	window.input.last_text_input_configuration = configuration
}

pub fn (mut window Window) reset_cursor_style(mut cx App) ! {
	// Only the hovered/active window changes the platform cursor. A drag can
	// begin before its cursor request has been recorded by the next paint.
	if !window.state.hovered { return }
	mut style := ?string(none)
	if drag := (&cx.input).active_drag { style = drag.cursor_style }
	if style == none { style = window.rendered_frame.cursor_style(&window) }
	cx.emit(HostEffect{ kind: 'platform.set_cursor_style', window_id: window.window_id_value(), text: style or { 'Arrow' } })
}

pub fn (mut window Window) dispatch_keystroke(keystroke Keystroke, mut cx App) !bool {
	// The native Keystroke helper supplies the actual simulated-IME mapping.
	key := cx.native_value[Keystroke](HostRequest{ kind: 'keystroke.with_simulated_ime', payload: json2.encode(keystroke) })!
	result := window.dispatch_event(PlatformInput{ kind: .key_down, keystroke: key.clone(), is_held: false, prefer_character_input: false }, mut cx)!
	if !result.propagate { return true }
	if input := key.key_char {
		if handler := cx.input.input_handler(window.window_id_value()) {
			window.dispatch_handler_input(handler, input, mut cx)!
			return true
		}
	}
	return false
}

fn (mut window Window) dispatch_handler_input(handler PlatformInputHandler, text string, mut cx App) ! {
	cx.set_input_handler(window.window_id_value(), none)
	window.call_handler_input(handler.id, text, mut cx) or {
		cx.set_input_handler(window.window_id_value(), handler)
		return err
	}
	cx.set_input_handler(window.window_id_value(), handler)
}

fn (mut window Window) call_handler_input(handler_id u64, text string, mut cx App) ! {
	if callbacks := (&cx.input).handler_callbacks(handler_id) {
		if callback := callbacks.dispatch_text {
			callback(handler_id, text, mut window, mut cx)!
			return
		}
	}
	cx.native_call(HostRequest{ kind: 'input_handler.dispatch_input', window_id: window.window_id_value(), handler_id: handler_id, text: text })!
}

fn (mut window Window) query_input_configuration(handler_id u64, mut cx App) !TextInputConfiguration {
	if callbacks := (&cx.input).handler_callbacks(handler_id) {
		if callback := callbacks.configuration { return callback(handler_id, mut window, mut cx)! }
	}
	result := cx.native_value[NativeInputConfiguration](HostRequest{ kind: 'input_handler.text_input_configuration', window_id: window.window_id_value(), handler_id: handler_id })!
	return result.configuration.clone()
}

fn (mut window Window) query_accepts_text_input(handler_id u64, mut cx App) !bool {
	if callbacks := (&cx.input).handler_callbacks(handler_id) {
		if callback := callbacks.accepts_text { return callback(handler_id, mut window, mut cx)! }
	}
	result := cx.native_value[NativeInputBool](HostRequest{ kind: 'input_handler.accepts_text_input', window_id: window.window_id_value(), handler_id: handler_id })!
	return result.value
}

pub fn (mut window Window) dispatch_event(input PlatformInput, mut cx App) !DispatchEventResult {
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'profiler.begin_input', window_id: window.window_id_value(), message: input.kind.str() })
	}
	before := window.invalidator.update_count(&cx)
	// Modality controls focus-visible styling and hover suppression: keyboard
	// navigation must not highlight the element under a stationary pointer.
	old_modality := window.input.last_input_modality
	window.input.last_input_modality = match input.kind {
		.key_down { InputModality.keyboard }
		.mouse_move, .mouse_down { InputModality.mouse }
		.touch { InputModality.touch }
		else { old_modality }
	}
	if old_modality != window.input.last_input_modality { window.refresh(mut cx) }
	// Listeners can stop propagation or prevent the event's default behavior.
	cx.input.propagate_event = true
	window.input.default_prevented = false
	mut event := input.clone()
	// Keep mouse coordinates locally; native position APIs require the main
	// thread even when the consumer only needs the most recently seen point.
	match event.kind {
		.mouse_move, .mouse_down, .mouse_up, .scroll, .pinch {
			window.input.mouse_position = event.position
			window.input.modifiers = event.modifiers
		}
		.mouse_exited { window.input.modifiers = event.modifiers }
		.modifiers_changed {
			window.input.modifiers = event.modifiers
			window.input.capslock = event.capslock
		}
		.file_drop {
			// Translate operating-system file dragging into internal mouse/drag
			// events, retaining a restored drag when the native source owns it.
			match event.file_drop {
				.entered {
					window.input.mouse_position = event.position
					restored := cx.native_value[NativeInputBool](HostRequest{ kind: 'app.restore_platform_drag', window_id: window.window_id_value() })!
					if !restored.value && cx.input.active_drag == none {
						drag := cx.native_value[ActiveDrag](HostRequest{ kind: 'app.create_file_drag', window_id: window.window_id_value(), payload: json2.encode(event.paths.clone()) })!
						mut created := drag.clone()
						created.cursor_offset = event.position
						created.cursor_style = none
						created.external_payload_source = none
						cx.input.active_drag = created
					}
					event = PlatformInput{ kind: .mouse_move, position: event.position, pressed_button: .left }
				}
				.pending {
					window.input.mouse_position = event.position
					event = PlatformInput{ kind: .mouse_move, position: event.position, pressed_button: .left }
				}
				.submit {
					cx.emit(HostEffect{ kind: 'app.activate', flag: true })
					window.input.mouse_position = event.position
					event = PlatformInput{ kind: .mouse_up, position: event.position, button: .left, click_count: 1 }
				}
				.exited {
					result := cx.native_value[NativeInputBool](HostRequest{ kind: 'app.hand_restored_drag_to_platform', window_id: window.window_id_value() })!
					if !result.value { cx.input.active_drag = none }
					window.refresh(mut cx)
				}
				.ended {
					cx.native_call(HostRequest{ kind: 'app.end_platform_drag', window_id: window.window_id_value() })!
					window.refresh(mut cx)
				}
			}
		}
		.long_press {
			window.input.mouse_position = if event.phase == .started {
				event.start_position
			} else {
				event.position
			}
			if event.phase == .started { window.input.long_press_capture = none }
		}
		.touch_drag, .back_gesture { window.input.mouse_position = event.start_position }
		else {}
	}
	if event.is_mouse_event() {
		window.dispatch_mouse_event(&event, mut cx)!
	} else if event.is_key_event() {
		window.dispatch_key_event(&event, mut cx)!
	} else if event.kind == .touch {
		window.dispatch_touch_event(event.clone(), mut cx)!
	}
	if event.kind == .long_press {
		if (event.phase == .started && !window.input.default_prevented) || event.phase in [
			.ended,
			.cancelled,
		] {
			window.input.long_press_capture = none
		}
	}
	// Dispatch the leaving move before promoting the drag: native takeover is
	// the final chance for listeners to reset their pressed/hover state.
	window.promote_external_drag_to_platform(&event, mut cx)!
	caused_invalidation := window.invalidator.update_count(&cx) > before
	if caused_invalidation { window.state.input_rate_tracker.record_input(cx.now_ns) }
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'profiler.end_input', window_id: window.window_id_value(), flag: caused_invalidation })
	}
	return DispatchEventResult{ propagate: cx.input.propagate_event, default_prevented: window.input.default_prevented }
}

fn (mut window Window) promote_external_drag_to_platform(event &PlatformInput, mut cx App) ! {
	if event.kind != .mouse_move || event.pressed_button != ?MouseButton(.left) { return }
	if (Bounds{ size: window.state.viewport_size }).contains(event.position) { return }
	can_start := cx.native_value[NativeInputBool](HostRequest{ kind: 'platform.can_start_external_drag', window_id: window.window_id_value() })!
	if !can_start.value { return }
	mut drag := if active := (&cx.input).active_drag { active.clone() } else { return }
	payload_source := drag.external_payload_source or { return }
	drag.external_payload_source = none
	cx.input.active_drag = drag.clone()
	result := window.invoke_callback(payload_source, CallbackInput{ message: 'external_drag_payload' }, mut cx)!
	payload := result.data or { return }
	started := cx.native_value[NativeInputBool](HostRequest{ kind: 'platform.start_external_drag', window_id: window.window_id_value(), payload: payload })!
	if started.value {
		handed := cx.native_value[NativeInputBool](HostRequest{ kind: 'app.hand_active_drag_to_platform', window_id: window.window_id_value() })!
		if handed.value { window.refresh(mut cx) }
	}
}

pub fn (window &Window) touch_prediction_enabled() bool {
	return window.input.touch_prediction_enabled
}

pub fn (mut window Window) set_touch_prediction_enabled(enabled bool) {
	window.input.touch_prediction_enabled = enabled
}

fn (mut window Window) dispatch_mouse_event(event &PlatformInput, mut cx App) ! {
	window.input.mouse_hit_test = window.rendered_frame.hit_test(window.input.mouse_position)
	if window.is_inspector_picking(&cx) {
		window.reset_cursor_style(mut cx)!
		window.handle_inspector_mouse_event(event, mut cx)!
		// Picking bypasses all other mouse handling, including capture cleanup.
		return
	}
	listeners := (&window.rendered_frame).mouse_listeners.clone()
	window.rendered_frame.mouse_listeners.clear()
	// Capture runs back to front, including handlers for points outside bounds.
	for optional_id in listeners {
		id := optional_id or { panic('consumed native mouse listener') }
		window.invoke_callback(id, CallbackInput{ event: event.clone(), phase: .capture }, mut cx) or {
			window.rendered_frame.mouse_listeners = listeners.clone()
			return err
		}
		if !cx.input.propagate_event { break }
	}
	if cx.input.propagate_event {
		// Ordinary handlers run in the reverse traversal during bubbling.
		for i := listeners.len - 1; i >= 0; i-- {
			id := listeners[i] or { panic('consumed native mouse listener') }
			window.invoke_callback(id, CallbackInput{ event: event.clone(), phase: .bubble }, mut cx) or {
				window.rendered_frame.mouse_listeners = listeners.clone()
				return err
			}
			if !cx.input.propagate_event { break }
		}
	}
	window.rendered_frame.mouse_listeners = listeners.clone()
	has_drag := cx.input.active_drag != none
	if has_drag {
		if event.kind == .mouse_move {
			// The active drag follows the pointer through a new rendered frame.
			window.refresh(mut cx)
		} else if event.kind == .mouse_up {
			// Release ends the active drag and redraws the window.
			cx.take_active_drag()
			window.refresh(mut cx)
		}
	}
	// Pointer capture automatically releases on mouse up.
	if event.kind == .mouse_up { window.input.captured_hitbox = none }
	// Resolve the cursor after listeners so a drag started by this event takes
	// effect immediately, without briefly using the item under the pointer.
	window.reset_cursor_style(mut cx)!
}

fn (mut window Window) input_preference(event &PlatformInput, mut cx App) !InputPreference {
	// A text handler takes precedence over bindings when the key event marks
	// its modifiers as suitable for character input (including AltGr cases).
	if event.kind != .key_down || !event.prefer_character_input { return .key_bindings }
	if window.accepts_text_input(mut cx)! { return .character_input }
	return .key_bindings
}

fn (mut window Window) accepts_text_input(mut cx App) !bool {
	handler := cx.input.input_handler(window.window_id_value()) or { return false }
	cx.set_input_handler(window.window_id_value(), none)
	result := window.query_accepts_text_input(handler.id, mut cx) or {
		cx.set_input_handler(window.window_id_value(), handler)
		return err
	}
	cx.set_input_handler(window.window_id_value(), handler)
	return result
}
