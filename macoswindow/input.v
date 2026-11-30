// SPDX-License-Identifier: Apache-2.0
module macoswindow

pub fn with_input_handler(window &WindowRef, request InputRequest) ![]InputReply {
	mut handlers := take_input_handler(window)
	if handlers.len == 0 { return []InputReply{} }
	handler := handlers.pop()
	result := handler.call(handler.owner.id, &request) or {
		set_input_handler(window, handler)
		return err
	}
	set_input_handler(window, handler)
	return [result]
}

fn run_input_callback(window &WindowRef, event InputEvent) !bool {
	replies := call_callback(window, CallbackEvent{ kind: .input, input: event }, true)!
	return replies.len > 0 && !replies[0].propagate
}

fn native_input_context_event(window &WindowRef, native_event &NativeHandle) !bool {
	return native_input_context_event_with_contexts(window, native_event,
		native_objects(&window.core.get().runtime, view_id(window), 'inputContext')!)
}

fn native_input_context_event_with_contexts(window &WindowRef, native_event &NativeHandle, contexts []NativeHandle) !bool {
	defer { drop_owned(contexts) }
	if contexts.len == 0 { return false }
	handled := invoke(window, NativeCall{ target: contexts[0].id, name: 'handleEvent:', objects: [native_event.clone()] })!
	return handled.boolean
}

fn platform_input(window &WindowRef, native_event &NativeHandle) ![]InputEvent {
	size := content_size(window)!
	translated := invoke(window, NativeCall{ domain: .platform, name: 'platform_input_from_native', target: native_event.id, objects: [native_event.clone()], numbers: [size.height] })!
	return translated.input.clone()
}

pub fn handle_key_equivalent(window &WindowRef, native_event &NativeHandle) !bool {
	routing := invoke(window, NativeCall{ domain: .native_views, name: 'is_routing_key_equivalent' })!
	if routing.boolean { return false }
	handled := handle_key_event(window, native_event, true)!
	if handled { draw_after_input(window)! }
	return handled
}

pub fn handle_key_down(window &WindowRef, native_event &NativeHandle) ! {
	handle_key_event(window, native_event, false)!
	draw_after_input(window)!
}

pub fn handle_key_up(window &WindowRef, native_event &NativeHandle) ! {
	handle_key_event(window, native_event, false)!
}

pub fn is_ime_input_source_active(runtime &Runtime) !bool {
	return ime_input_source_active_with_sources(runtime,
		native_objects(runtime, 0, 'TISCopyCurrentKeyboardInputSource')!)
}

fn ime_input_source_active_with_sources(runtime &Runtime, source []NativeHandle) !bool {
	defer { drop_owned(source) }
	if source.len == 0 { return false }
	source_type := host_call(runtime, NativeCall{ target: source[0].id, name: 'TISGetInputSourceProperty', strings: ['kTISPropertyInputSourceType'] })!
	mut input_mode := false
	if source_type.objects.len > 0 {
		equal := host_call(runtime, NativeCall{ target: source_type.objects[0].id, name: 'CFEqual', strings: ['kTISTypeKeyboardInputMode'] })!
		input_mode = equal.boolean
	}
	ascii_property := host_call(runtime, NativeCall{ target: source[0].id, name: 'TISGetInputSourceProperty', strings: ['kTISPropertyInputSourceIsASCIICapable'] })!
	mut ascii_capable := false
	if ascii_property.objects.len > 0 {
		ascii_capable = native_boolean(runtime, ascii_property.objects[0].id, 'CFBooleanGetValue')!
	}
	return input_mode && !ascii_capable
}

fn key_down_equal(a &InputEvent, b &InputEvent) bool {
	return a.keystroke == b.keystroke && a.is_held == b.is_held && a.prefer_character_input == b.prefer_character_input
}

fn printable_key(key &KeyStroke) bool {
	if key.key_char.len == 0 { return false }
	for character in key.key_char[0].runes() {
		if character < 0x20 || (character >= 0x7f && character <= 0x9f) { return false }
	}
	return true
}

pub fn handle_key_event(window &WindowRef, native_event &NativeHandle, key_equivalent bool) !bool {
	mut translated := platform_input(window, native_event)!
	if translated.len == 0 { return false }
	event := translated.pop()
	if event.kind == .key_up { return run_input_callback(window, event) }
	if event.kind != .key_down { return false }
	return handle_key_down_event(window, native_event, &event, key_equivalent)
}

fn handle_key_down_event(window &WindowRef, native_event &NativeHandle, event &InputEvent, key_equivalent bool) !bool {
	core := window.core.get()
	mut repeated_equivalent := false
	lock core.state {
		if key_equivalent {
			core.state.last_key_equivalent = [event.clone()]
		} else {
			if core.state.last_key_equivalent.len > 0 {
				repeated_equivalent = key_down_equal(&core.state.last_key_equivalent[0], event)
			}
			core.state.last_key_equivalent.clear()
		}
	}
	if repeated_equivalent { return false }
	marked := with_input_handler(window, InputRequest{ operation: .marked_range })!
	composing := marked.len > 0 && marked[0].present && marked[0].range.valid
	modifiers := event.keystroke.modifiers
	mut ime_printable := false
	if !composing && printable_key(&event.keystroke) && !modifiers.control && !modifiers.function && !modifiers.platform {
		if is_ime_input_source_active(&core.runtime)! {
			preference := with_input_handler(window, InputRequest{ operation: .prefers_ime })!
			ime_printable = preference.len > 0 && preference[0].boolean
		}
	}
	nonprinting := event.keystroke.key_char.len == 0 && !modifiers.control && !modifiers.function && !modifiers.platform
	if composing || ime_printable || nonprinting {
		lock core.state {
			core.state.keystroke_for_do_command = [event.keystroke.clone()]
			core.state.do_command_handled = none
		}
		handled := native_input_context_event(window, native_event)!
		mut command_handled := ?bool(none)
		lock core.state {
			core.state.keystroke_for_do_command.clear()
			command_handled = core.state.do_command_handled
			core.state.do_command_handled = none
		}
		if value := command_handled { return value }
		if handled { return true }
		return run_input_callback(window, event.clone())
	}
	if run_input_callback(window, event.clone())! { return true }
	if event.is_held && event.keystroke.key_char.len > 0 {
		enabled := with_input_handler(window, InputRequest{ operation: .apple_press_and_hold })!
		if enabled.len > 0 && !enabled[0].boolean {
			with_input_handler(window, InputRequest{ operation: .replace_text, text: event.keystroke.key_char[0].clone() })!
			return true
		}
	}
	if key_equivalent && modifiers != Modifiers{ function: true } { return false }
	return native_input_context_event(window, native_event)
}

pub fn do_command_by_selector(window &WindowRef) ! {
	core := window.core.get()
	mut keys := []KeyStroke{}
	lock core.state {
		keys = core.state.keystroke_for_do_command.clone()
		core.state.keystroke_for_do_command.clear()
	}
	mut callbacks := take_callback(window, .input)
	if callbacks.len == 0 { return }
	callback := callbacks.pop()
	if keys.len == 0 {
		put_callback(window, .input, [callback])
		return
	}
	keystroke := keys.pop()
	reply := callback.call(callback.owner.id, &CallbackEvent{ kind: .input, input: InputEvent{ kind: .key_down, keystroke: keystroke, is_held: false, prefer_character_input: false } }) or {
		put_callback(window, .input, [callback])
		return err
	}
	lock core.state {
		core.state.do_command_handled = !reply.propagate
	}
	put_callback(window, .input, [callback])
}

pub fn handle_view_event(window &WindowRef, native_event &NativeHandle) ! {
	core := window.core.get()
	native_type := native_text(&core.runtime, native_event.id, 'type')!
	lock core.state {
		if native_type == 'LeftMouseDown' {
			core.state.last_left_mouse_down_event = [native_event.clone()]
		}
		if native_type == 'LeftMouseUp' { core.state.last_left_mouse_down_event.clear() }
	}
	mut translated := platform_input(window, native_event)!
	if translated.len == 0 { return }
	mut event := translated.pop()
	if event.kind in [.mouse_move, .mouse_down, .mouse_up, .mouse_pressure, .mouse_exited, .scroll,
		.pinch] {
		rlock core.state {
			for cursor in core.state.cursor_visible { cursor.store(true) }
		}
	}
	if event.kind == .mouse_down && is_left_button(event.button) && event.modifiers.control {
		event.button = MouseButton.right
		event.modifiers.control = false
		event.click_count = 1
	} else if event.kind == .mouse_down && is_left_button(event.button) {
		lock core.state {
			if core.state.first_mouse {
				event.first_mouse = true
				core.state.first_mouse = false
			}
		}
	} else if event.kind == .mouse_up && is_left_button(event.button) && event.modifiers.control {
		event.button = MouseButton.right
		event.modifiers.control = false
		event.click_count = 1
	}
	if event.kind == .mouse_down { native_input_context_event(window, native_event)! }
	if event.kind == .mouse_move && event.pressed_button != none {
		mut drag := false
		mut drag_id := u64(0)
		lock core.state {
			if !core.state.external_files_dragged {
				core.state.synthetic_drag_counter++
				drag_id = core.state.synthetic_drag_counter
				drag = true
			}
		}
		if drag { synthetic_drag(window, drag_id, event.clone())! }
	}
	if event.kind == .mouse_up {
		lock core.state {
			core.state.synthetic_drag_counter++
		}
	}
	if event.kind == .modifiers_changed {
		mut duplicate := false
		lock core.state {
			if core.state.previous_modifiers_changed_event.len > 0 {
				duplicate = core.state.previous_modifiers_changed_event[0].modifiers == event.modifiers && core.state.previous_modifiers_changed_event[0].capslock == event.capslock
			}
			if !duplicate { core.state.previous_modifiers_changed_event = [event.clone()] }
		}
		if duplicate { return }
	}
	run_input_callback(window, event)!
}

pub fn set_active_window_cursor_style(runtime &Runtime, style CursorStyle) ! {
	set_active_window_cursor_from_key(runtime, style,
		native_objects(runtime, 0, 'NSApplication.keyWindow')!)!
}

fn set_active_window_cursor_from_key(runtime &Runtime, style CursorStyle, key []NativeHandle) ! {
	main := native_objects(runtime, 0, 'NSApplication.mainWindow') or {
		drop_owned(key)
		return err
	}
	set_active_window_cursor_from_windows(runtime, style, CursorWindowOwners{ key: key, main: main })!
}

struct CursorWindowOwners implements Owned {
	key  []NativeHandle
	main []NativeHandle
}

fn set_active_window_cursor_from_windows(runtime &Runtime, style CursorStyle, windows CursorWindowOwners) ! {
	set_active_window_cursor_from_owners(runtime, style, &windows)!
}

fn set_active_window_cursor_from_owners(runtime &Runtime, style CursorStyle, windows &CursorWindowOwners) ! {
	mut active := []NativeHandle{}
	if windows.key.len > 0 && is_gpui_window(runtime, &windows.key[0])! {
		active = windows.key.clone()
	} else if windows.main.len > 0 && is_gpui_window(runtime, &windows.main[0])! {
		active = windows.main.clone()
	}
	if active.len == 0 { return }
	reply := host_call(runtime, NativeCall{ domain: .platform, target: active[0].id, name: 'get_window_state' })!
	if reply.states.len == 0 { return error('managed active window has no attached state') }
	window := &reply.states[0]
	core := window.core.get()
	mut changed := false
	lock core.state {
		if core.state.cursor != style {
			core.state.cursor = style
			changed = true
		}
	}
	if changed {
		invoke(window, NativeCall{ target: window_id(window), name: 'invalidateCursorRectsForView:', objects: native_view_owners(window) })!
	}
}

pub fn native_cursor(runtime &Runtime, style CursorStyle) ![]NativeHandle {
	selector := match style {
		.arrow { 'arrowCursor' }
		.i_beam { 'IBeamCursor' }
		.crosshair { 'crosshairCursor' }
		.closed_hand { 'closedHandCursor' }
		.open_hand { 'openHandCursor' }
		.pointing_hand { 'pointingHandCursor' }
		.resize_left_right, .resize_column { 'resizeLeftRightCursor' }
		.resize_up_down, .resize_row { 'resizeUpDownCursor' }
		.resize_left { 'resizeLeftCursor' }
		.resize_right { 'resizeRightCursor' }
		.resize_up { 'resizeUpCursor' }
		.resize_down { 'resizeDownCursor' }
		.resize_up_left_down_right { '_windowResizeNorthWestSouthEastCursor' }
		.resize_up_right_down_left { '_windowResizeNorthEastSouthWestCursor' }
		.i_beam_vertical { 'IBeamCursorForVerticalLayout' }
		.operation_not_allowed { 'operationNotAllowedCursor' }
		.drag_link { 'dragLinkCursor' }
		.drag_copy { 'dragCopyCursor' }
		.contextual_menu { 'contextualMenuCursor' }
	}
	return native_objects(runtime, 0, 'NSCursor.${selector}')
}

pub fn reset_cursor_rects(window &WindowRef) ! {
	invoke(window, NativeCall{ target: view_id(window), name: 'super.NSView.resetCursorRects' })!
	owns := invoke(window, NativeCall{ domain: .native_views, name: 'native_view_sets_cursor' })!
	if owns.boolean { return }
	core := window.core.get()
	mut style := CursorStyle.arrow
	rlock core.state {
		style = core.state.cursor
	}
	reset_cursor_rects_with_cursor(window, native_cursor(&core.runtime, style)!)!
}

fn reset_cursor_rects_with_cursor(window &WindowRef, cursor []NativeHandle) ! {
	frame := native_rect(&window.core.get().runtime, view_id(window), 'bounds') or {
		drop_owned(cursor)
		return err
	}
	invoke(window, NativeCall{ target: view_id(window), name: 'addCursorRect:cursor:', rect: frame, objects: cursor })!
}

pub fn accepts_first_mouse(window &WindowRef) bool {
	core := window.core.get()
	lock core.state {
		core.state.first_mouse = true
	}
	return true
}

pub fn opaque_rect_for_window_move_when_in_titlebar(window &WindowRef) !Rect {
	core := window.core.get()
	mut owned := false
	rlock core.state {
		owned = core.state.app_owns_titlebar_drag
	}
	if owned { return native_rect(&core.runtime, view_id(window), 'bounds') }
	return Rect{}
}

pub fn view_did_change_effective_appearance(window &WindowRef) ! {
	call_callback(window, CallbackEvent{ kind: .appearance_changed }, true)!
	core := window.core.get()
	lock core.state {
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

fn is_left_button(button ?MouseButton) bool {
	value := button or { return false }
	return value == .left
}
