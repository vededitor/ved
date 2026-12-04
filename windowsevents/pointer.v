module windowsevents

import sync.arc

fn (window &Window) finish_input(owners []arc.Arc[windowsevents.Callback], input Input) !CallbackReply {
	result := owners[0].get().invoke(&owners[0].get().resource, window, &CallbackEvent{ input: input }) or {
		window.restore_callback(.input, owners)
		return err
	}
	window.restore_callback(.input, owners)
	return CallbackReply{ ...result, present: true }
}

fn (window &Window) client_point(handle u64, point DevicePoint) DevicePoint {
	return window.call(NativeCall{ op: .screen_to_client, target: handle, point: point }) or {
		window.log(.error, err.msg())
		return point
	}.point
}

fn (window &Window) restore_cursor_after_hide() {
	if !window.owner.get().shared_state.cursor_visible.get().swap(true) {
		window.log_call(NativeCall{ op: .set_cursor, target: window.owner.get().config.hwnd, other: window.snapshot().current_cursor or { 0 } })
	}
}

fn (window &Window) start_tracking_mouse(handle u64, flags u32) ! {
	{
		mut guard := window.owner.get().borrow_mut()
		if guard.data.value.hovered {
			drop_owned(guard)
			return
		}
		guard.data.value.hovered = true
		drop_owned(guard)
	}
	window.log_call(NativeCall{ op: .track_mouse, target: handle, flags: flags, count: hover_default })
	_ := window.invoke_callback(.hovered, CallbackEvent{ boolean: true })!
}

fn (window &Window) handle_mouse_move_msg(handle u64, lparam i64, wparam u64) !Handled {
	window.start_tracking_mouse(handle, tme_leave)!
	window.restore_cursor_after_hide()
	scale := window.snapshot().scale_factor
	position := logical_point(f32(signed_loword(lparam)), f32(signed_hiword(lparam)), scale)
	flags := loword(wparam)
	mut pressed := ?MouseButton(none)
	if flags & mk_lbutton != 0 {
		pressed = .left
	} else if flags & mk_rbutton != 0 {
		pressed = .right
	} else if flags & mk_mbutton != 0 {
		pressed = .middle
	} else if flags & mk_xbutton1 != 0 {
		pressed = .back
	} else if flags & mk_xbutton2 != 0 {
		pressed = .forward
	}
	{
		mut guard := window.owner.get().borrow_mut()
		if pressed == none && position == guard.data.value.mouse_position {
			drop_owned(guard)
			return done(1)
		}
		guard.data.value.mouse_position = position
		drop_owned(guard)
	}
	owners := window.take_callback(.input)
	if owners.len == 0 { return done(1) }
	modifiers := window.current_modifiers() or {
		window.restore_callback(.input, owners)
		return err
	}
	result := window.finish_input(owners, Input{ kind: .mouse_move, position: position, pressed_button: pressed, modifiers: modifiers })!
	return done(if result.propagate { 1 } else { 0 })
}

fn (window &Window) handle_mouse_leave_msg() !Handled {
	{
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.hovered = false
		drop_owned(guard)
	}
	window.owner.get().shared_state.cursor_visible.get().store(true)
	_ := window.invoke_callback(.hovered, CallbackEvent{ boolean: false })!
	return done(0)
}

fn (window &Window) pointer_input(handle u64, kind InputKind, button MouseButton, lparam i64, nonclient bool) !Input {
	snapshot := window.snapshot()
	physical := DevicePoint{ x: int(signed_loword(lparam)), y: int(signed_hiword(lparam)) }
	point := if nonclient { window.client_point(handle, physical) } else { physical }
	mut clicks := if nonclient { u32(1) } else { snapshot.click_count }
	if kind == .mouse_down {
		clicks = u32(window.call(NativeCall{ op: .click_update, target: window.owner.get().config.hwnd, button: button, point: point })!.count)
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.click_count = clicks
		drop_owned(guard)
	}
	return Input{ kind: kind, button: button, position: logical_point(f32(point.x), f32(point.y), snapshot.scale_factor), modifiers: window.current_modifiers()!, click_count: clicks, first_mouse: false }
}

fn (window &Window) handle_mouse_down_msg(handle u64, button MouseButton, lparam i64) !Handled {
	window.log_call(NativeCall{ op: .set_capture, target: handle })
	owners := window.take_callback(.input)
	if owners.len == 0 { return done(1) }
	input := window.pointer_input(handle, .mouse_down, button, lparam, false) or {
		window.restore_callback(.input, owners)
		return err
	}
	result := window.finish_input(owners, input)!
	return done(if result.propagate { 1 } else { 0 })
}

fn (window &Window) handle_mouse_up_msg(handle u64, button MouseButton, lparam i64) !Handled {
	window.log_call(NativeCall{ op: .release_capture })
	owners := window.take_callback(.input)
	if owners.len == 0 { return done(1) }
	input := window.pointer_input(handle, .mouse_up, button, lparam, false) or {
		window.restore_callback(.input, owners)
		return err
	}
	result := window.finish_input(owners, input)!
	return done(if result.propagate { 1 } else { 0 })
}

fn (window &Window) handle_xbutton_msg(handle u64, wparam u64, lparam i64, down bool) !Handled {
	button := match hiword(wparam) {
		xbutton1 { MouseButton.back }
		xbutton2 { MouseButton.forward }
		else { return done(1) }
	}
	return if down {
		window.handle_mouse_down_msg(handle, button, lparam)!
	} else {
		window.handle_mouse_up_msg(handle, button, lparam)!
	}
}

fn (window &Window) handle_mouse_wheel_msg(handle u64, wparam u64, lparam i64) !Handled {
	modifiers := window.current_modifiers()!
	owners := window.take_callback(.input)
	if owners.len == 0 { return done(1) }
	snapshot := window.snapshot()
	amount := if modifiers.shift {
		snapshot.wheel_scroll_chars
	} else {
		snapshot.wheel_scroll_lines
	}
	distance := f32(signed_hiword(i64(wparam))) / f32(wheel_delta) * f32(amount)
	point := window.client_point(handle, DevicePoint{ x: int(signed_loword(lparam)), y: int(signed_hiword(lparam)) })
	input := Input{ kind: .scroll, position: logical_point(f32(point.x), f32(point.y), snapshot.scale_factor), delta: if modifiers.shift {
		Point{ x: distance }
	} else {
		Point{ y: distance }
	}, modifiers: modifiers }
	result := window.finish_input(owners, input)!
	return done(if result.propagate { 1 } else { 0 })
}

fn (window &Window) handle_mouse_horizontal_wheel_msg(handle u64, wparam u64, lparam i64) !Handled {
	owners := window.take_callback(.input)
	if owners.len == 0 { return done(1) }
	snapshot := window.snapshot()
	distance := -f32(signed_hiword(i64(wparam))) / f32(wheel_delta) * f32(snapshot.wheel_scroll_chars)
	point := window.client_point(handle, DevicePoint{ x: int(signed_loword(lparam)), y: int(signed_hiword(lparam)) })
	modifiers := window.current_modifiers() or {
		window.restore_callback(.input, owners)
		return err
	}
	input := Input{ kind: .scroll, position: logical_point(f32(point.x), f32(point.y), snapshot.scale_factor), delta: Point{ x: distance }, modifiers: modifiers }
	result := window.finish_input(owners, input)!
	return done(if result.propagate { 1 } else { 0 })
}

fn (window &Window) handle_nc_mouse_move_msg(handle u64, lparam i64) !Handled {
	window.start_tracking_mouse(handle, tme_leave | tme_nonclient)!
	window.restore_cursor_after_hide()
	owners := window.take_callback(.input)
	if owners.len == 0 { return unhandled() }
	scale := window.snapshot().scale_factor
	point := window.client_point(handle, DevicePoint{ x: int(signed_loword(lparam)), y: int(signed_hiword(lparam)) })
	modifiers := window.current_modifiers() or {
		window.restore_callback(.input, owners)
		return err
	}
	result := window.finish_input(owners, Input{ kind: .mouse_move, position: logical_point(f32(point.x), f32(point.y), scale), modifiers: modifiers })!
	return if result.propagate { unhandled() } else { done(0) }
}

fn (window &Window) handle_nc_mouse_down_msg(handle u64, button MouseButton, wparam u64, lparam i64) !Handled {
	owners := window.take_callback(.input)
	if owners.len > 0 {
		input := window.pointer_input(handle, .mouse_down, button, lparam, true) or {
			window.restore_callback(.input, owners)
			return err
		}
		result := window.finish_input(owners, input)!
		if !result.propagate { return done(0) }
	}
	if button == .left && u32(wparam) in [u32(htminbutton), htmaxbutton, htclose] {
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.nc_button_pressed = u32(wparam)
		drop_owned(guard)
		return done(0)
	}
	return unhandled()
}

fn (window &Window) handle_nc_mouse_up_msg(handle u64, button MouseButton, wparam u64, lparam i64) !Handled {
	owners := window.take_callback(.input)
	if owners.len > 0 {
		input := window.pointer_input(handle, .mouse_up, button, lparam, true) or {
			window.restore_callback(.input, owners)
			return err
		}
		result := window.finish_input(owners, input)!
		if !result.propagate { return done(0) }
	}
	mut guard := window.owner.get().borrow_mut()
	last := guard.data.value.nc_button_pressed
	guard.data.value.nc_button_pressed = none
	drop_owned(guard)
	if button != .left { return unhandled() }
	pressed := last or { return unhandled() }
	if pressed != u32(wparam) { return unhandled() }
	match pressed {
		htminbutton {
			if window.owner.get().config.is_minimizable {
				window.log_call(NativeCall{ op: .show_window_async, target: handle, integer: sw_minimize })
			}
			return done(0)
		}
		htmaxbutton {
			if window.owner.get().config.is_resizable {
				maximized := window.is_maximized()!
				window.log_call(NativeCall{ op: .show_window_async, target: handle, integer: if maximized {
					sw_normal
				} else {
					sw_maximize
				} })
			}
			return done(0)
		}
		htclose {
			window.log_call(NativeCall{ op: .post_message, target: handle, message: wm_close })
			return done(0)
		}
		else { return unhandled() }
	}
}

fn (window &Window) handle_cursor_changed(lparam i64) Handled {
	mut guard := window.owner.get().borrow_mut()
	had_cursor := guard.data.value.current_cursor != none
	guard.data.value.current_cursor = if lparam == 0 { ?u64(none) } else { ?u64(u64(lparam)) }
	changed := had_cursor != (guard.data.value.current_cursor != none)
	drop_owned(guard)
	if changed {
		window.log_call(NativeCall{ op: .set_cursor, target: window.owner.get().config.hwnd, other: u64(lparam) })
	}
	return done(0)
}

fn (window &Window) handle_set_cursor(handle u64, lparam i64) !Handled {
	if !window.call(NativeCall{ op: .is_window_enabled, target: handle })!.boolean || loword(u64(lparam)) in [
		u16(htleft),
		htright,
		httop,
		httopleft,
		httopright,
		htbottom,
		htbottomleft,
		htbottomright,
	] {
		return unhandled()
	}
	cursor := if window.owner.get().shared_state.cursor_visible.get().load() {
		window.snapshot().current_cursor or { 0 }
	} else {
		u64(0)
	}
	window.log_call(NativeCall{ op: .set_cursor, target: handle, other: cursor })
	return done(0)
}
