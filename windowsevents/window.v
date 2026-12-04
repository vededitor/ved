module windowsevents

import sync.arc

fn (window &Window) is_maximized() !bool {
	return !window.snapshot().fullscreen && window.call(NativeCall{ op: .is_zoomed, target: window.owner.get().config.hwnd })!.boolean
}

fn (window &Window) handle_move_msg(handle u64, lparam i64) !Handled {
	mut guard := window.owner.get().borrow_mut()
	origin := logical_point(f32(signed_loword(lparam)), f32(signed_hiword(lparam)), guard.data.value.scale_factor)
	guard.data.value.origin = origin
	size := guard.data.value.logical_size
	display := guard.data.value.display
	drop_owned(guard)
	center_x := origin.x + size.width / 2
	center_y := origin.y + size.height / 2
	if center_x < display.bounds.origin.x || center_x > display.bounds.origin.x + display.bounds.size.width || center_y < display.bounds.origin.y || center_y > display.bounds.origin.y + display.bounds.size.height {
		monitor := window.call(NativeCall{ op: .monitor_from_window, target: handle, flags: monitor_defaulttonull })!.count
		if monitor != 0 && display.handle != monitor {
			reply := window.call(NativeCall{ op: .new_display, target: monitor })!
			if !reply.found { return unhandled() }
			window.set_display(reply.display)!
		}
	}
	_ := window.invoke_callback(.moved, CallbackEvent{})!
	return done(0)
}

fn (window &Window) handle_get_min_max_info_msg(lparam i64) !Handled {
	state := window.snapshot()
	size := state.min_size or { return unhandled() }
	_ := window.call(NativeCall{ op: .write_minmax, lparam: lparam, point: DevicePoint{ x: int(size.width * state.scale_factor) + state.border_offset.width, y: int(size.height * state.scale_factor) + state.border_offset.height } })!
	return done(0)
}

fn (window &Window) handle_size_msg(wparam u64, lparam i64) !Handled {
	window.report_visibility()!
	mut retired := []arc.Arc[windowsevents.Callback]{}
	mut guard := window.owner.get().borrow_mut()
	if wparam == size_minimized {
		for guard.data.restore_frame.len > 0 { retired << guard.data.restore_frame.pop() }
		if guard.data.callbacks[int(CallbackKind.request_frame)].owners.len > 0 {
			guard.data.restore_frame << guard.data.callbacks[int(CallbackKind.request_frame)].owners.pop()
		}
		drop_owned(guard)
		for retired.len > 0 {
			mut old := retired.pop()
			old.drop()
		}
		return done(0)
	}
	width := if loword(u64(lparam)) > 0 { int(loword(u64(lparam))) } else { 1 }
	height := if hiword(u64(lparam)) > 0 { int(hiword(u64(lparam))) } else { 1 }
	scale := guard.data.value.scale_factor
	should_resize := guard.data.restore_frame.len == 0
	if !should_resize {
		for guard.data.callbacks[int(CallbackKind.request_frame)].owners.len > 0 {
			retired << guard.data.callbacks[int(CallbackKind.request_frame)].owners.pop()
		}
		guard.data.callbacks[int(CallbackKind.request_frame)].owners << guard.data.restore_frame.pop()
	}
	drop_owned(guard)
	for retired.len > 0 {
		mut old := retired.pop()
		old.drop()
	}
	window.handle_size_change(DeviceSize{ width: width, height: height }, scale, should_resize)!
	return done(0)
}

fn (window &Window) handle_size_change(size DeviceSize, scale f32, resize bool) ! {
	logical := Size{ width: f32(size.width) / scale, height: f32(size.height) / scale }
	{
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.logical_size = logical
		drop_owned(guard)
	}
	if resize {
		_ := window.call(NativeCall{ op: .renderer_resize, target: window.owner.get().config.hwnd, size: size }) or {
			window.log(.error, 'Failed to resize renderer, invalidating devices: ${err}')
			window.owner.get().shared_state.invalidate_devices.get().store(true)
			NativeReply{}
		}
	}
	_ := window.invoke_callback(.resize, CallbackEvent{ size: logical, scale_factor: scale })!
}

fn (window &Window) handle_size_move_loop(handle u64) !Handled {
	reply := window.call(NativeCall{ op: .set_timer, target: handle, index: size_move_loop_timer_id, count: user_timer_minimum })!
	if reply.count == 0 {
		window.log(.error, 'unable to create timer: native SetTimer returned zero')
	}
	return unhandled()
}

fn (window &Window) handle_size_move_loop_exit(handle u64) Handled {
	window.log_call(NativeCall{ op: .kill_timer, target: handle, index: size_move_loop_timer_id })
	return unhandled()
}

fn (window &Window) handle_timer_msg(handle u64, wparam u64) !Handled {
	if wparam != size_move_loop_timer_id { return unhandled() }
	for {
		reply := window.call(NativeCall{ op: .receiver_next, target: window.owner.get().config.hwnd })!
		defer { drop_owned(reply) }
		if !reply.found || reply.failed { break }
		runnable := reply.handle() or { return error('windowsevents runnable receiver returned no owning task') }
		defer { drop_owned(runnable) }
		_ := window.call(NativeCall{ op: .execute_runnable, target: runnable.get().id() })!
	}
	return window.handle_paint_msg(handle)
}

fn (window &Window) handle_paint_msg(handle u64) !Handled {
	return window.draw_window(handle, false)
}

fn (window &Window) handle_close_msg() !Handled {
	reply := window.invoke_callback(.should_close, CallbackEvent{})!
	return if !reply.present || reply.boolean { unhandled() } else { done(0) }
}

fn (window &Window) handle_destroy_msg(handle u64) !Handled {
	owners := window.take_callback(.close)
	defer { drop_owned(owners) }
	if parent := window.owner.get().config.parent_hwnd {
		window.log_call(NativeCall{ op: .enable_window, target: parent, boolean: true })
		window.log_call(NativeCall{ op: .set_foreground_window, target: parent })
	}
	if owners.len > 0 {
		_ := owners[0].get().invoke(&owners[0].get().resource, window, &CallbackEvent{})!
	}
	window.log_call(NativeCall{ op: .post_message, target: window.owner.get().config.platform_window, message: wm_gpui_close_one_window, wparam: window.owner.get().config.validation_number, lparam: i64(handle) })
	return done(0)
}

fn (window &Window) update_border(handle u64) {
	reply := window.call(NativeCall{ op: .border_update, target: handle }) or {
		window.log(.error, err.msg())
		return
	}
	mut guard := window.owner.get().borrow_mut()
	guard.data.value.border_offset = reply.size
	drop_owned(guard)
}

fn (window &Window) handle_calc_client_size(handle u64, wparam u64, lparam i64) !Handled {
	if !window.owner.get().config.hide_title_bar || window.snapshot().fullscreen || wparam == 0 {
		return unhandled()
	}
	mut top := window.call(NativeCall{ op: .read_calc_rect, lparam: lparam })!.rect.top
	result := window.call(NativeCall{ op: .def_window_proc, target: handle, message: wm_nccalcsize, wparam: wparam, lparam: lparam })!.integer
	_ := window.call(NativeCall{ op: .write_calc_top, lparam: lparam, integer: top })!
	if window.is_maximized()! {
		dpi := u32(window.call(NativeCall{ op: .get_dpi, target: handle })!.count)
		top += window.get_frame_thicknessx(dpi)!
		_ := window.call(NativeCall{ op: .write_calc_top, lparam: lparam, integer: top })!
	}
	return done(result)
}

fn (window &Window) handle_create_msg(handle u64) Handled {
	if !window.owner.get().config.hide_title_bar { return unhandled() }
	window.notify_frame_changed(handle)
	return done(0)
}

fn (window &Window) handle_dpi_changed_msg(handle u64, wparam u64, lparam i64) !Handled {
	maximized := window.is_maximized()!
	scale := f32(loword(wparam)) / f32(user_default_screen_dpi)
	{
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.scale_factor = scale
		drop_owned(guard)
	}
	window.update_border(handle)
	_ := window.call(NativeCall{ op: .direct_manipulation_scale, target: handle, scale_factor: scale })!
	if maximized {
		monitor := window.call(NativeCall{ op: .monitor_from_window, target: handle, flags: monitor_defaulttonearest })!.count
		reply := window.call(NativeCall{ op: .monitor_info, target: monitor })!
		if reply.found {
			rect := reply.rect
			device := DeviceSize{ width: rect.right - rect.left, height: rect.bottom - rect.top }
			_ := window.call(NativeCall{ op: .set_window_pos, target: handle, point: DevicePoint{ x: rect.left, y: rect.top }, size: device, flags: swp_nozorder | swp_noactivate | swp_framechanged }) or {
				window.log(.error, 'unable to set maximized window position after dpi has changed: ${err}')
				NativeReply{}
			}
			window.handle_size_change(device, scale, true)!
		}
	} else {
		rect := window.call(NativeCall{ op: .read_rect, lparam: lparam })!.rect
		_ := window.call(NativeCall{ op: .set_window_pos, target: handle, point: DevicePoint{ x: rect.left, y: rect.top }, size: DeviceSize{ width: rect.right - rect.left, height: rect.bottom - rect.top }, flags: swp_nozorder | swp_noactivate }) or {
			window.log(.error, 'unable to set window position after dpi has changed: ${err}')
			NativeReply{}
		}
	}
	return done(0)
}

fn (window &Window) handle_display_change_msg(handle u64) !Handled {
	monitor := window.call(NativeCall{ op: .monitor_from_window, target: handle, flags: monitor_defaulttonull })!.count
	if monitor == 0 {
		window.log(.error, 'No monitor detected!')
		return unhandled()
	}
	reply := window.call(NativeCall{ op: .new_display, target: monitor })!
	if !reply.found { return unhandled() }
	window.set_display(reply.display)!
	return done(0)
}

fn (window &Window) set_display(display Display) ! {
	{
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.display = display
		drop_owned(guard)
	}
	window.defer_task(.display, false)!
}

fn control_area_result(area ?WindowControlArea, config &Config) Handled {
	value := area or { return unhandled() }
	return match value {
		.drag {
			if config.is_movable { done(htcaption) } else { unhandled() }
		}
		.close { done(htclose) }
		.max {
			if config.is_resizable {
				done(htmaxbutton)
			} else if config.is_movable {
				done(htcaption)
			} else {
				done(htnowhere)
			}
		}
		.min {
			if config.is_minimizable {
				done(htminbutton)
			} else if config.is_movable {
				done(htcaption)
			} else {
				done(htnowhere)
			}
		}
	}
}

fn (window &Window) handle_hit_test_msg(handle u64, lparam i64) !Handled {
	if window.snapshot().fullscreen { return unhandled() }
	reply := window.invoke_callback(.hit_test, CallbackEvent{})!
	drag := if reply.present {
		control_area_result(reply.area, &window.owner.get().config)
	} else {
		unhandled()
	}
	if !window.owner.get().config.hide_title_bar { return drag }
	dpi := u32(window.call(NativeCall{ op: .get_dpi, target: handle })!.count)
	frame_y := window.get_frame_thicknessx(dpi)!
	frame_x := window.get_frame_thicknessy(dpi)!
	point := window.client_point(handle, DevicePoint{ x: int(signed_loword(lparam)), y: int(signed_hiword(lparam)) })
	if window.owner.get().config.is_resizable && !window.is_maximized()! && point.y >= 0 && point.y <= frame_y {
		if point.x <= 0 { return done(httopleft) }
		rect := window.call(NativeCall{ op: .get_window_rect, target: handle }) or {
			window.log(.error, err.msg())
			NativeReply{}
		}.rect
		right := rect.right - rect.left - 1
		return done(if right - 2 * frame_x <= point.x { httopright } else { httop })
	}
	return drag
}

fn (window &Window) handle_system_settings_changed(handle u64, wparam u64, lparam i64) !Handled {
	if wparam != 0 {
		_ := window.call(NativeCall{ op: .click_system_update, target: handle, wparam: wparam })!
		window.update_border(handle)
		reply := window.call(NativeCall{ op: .system_settings_update, target: handle, wparam: wparam })!
		if reply.found {
			mut guard := window.owner.get().borrow_mut()
			guard.data.value.wheel_scroll_lines = reply.wheel_scroll_lines
			guard.data.value.wheel_scroll_chars = reply.wheel_scroll_chars
			drop_owned(guard)
		}
	} else {
		result := window.handle_system_theme_changed(handle, lparam)!
		if !result.is_handled { return unhandled() }
	}
	return done(0)
}

fn (window &Window) handle_system_theme_changed(handle u64, lparam i64) !Handled {
	if lparam == 0 { return done(0) }
	reply := window.call(NativeCall{ op: .read_wide_parameter, lparam: lparam }) or {
		window.log(.error, err.msg())
		return done(0)
	}
	if reply.wide.len == 0 { return done(0) }
	parameter := decode_utf16(&reply.wide, false) or {
		window.log(.error, 'invalid UTF-16 system setting name')
		return done(0)
	}
	window.log(.info, 'System settings changed: ${parameter}')
	if parameter == 'ImmersiveColorSet' {
		appearance := window.call(NativeCall{ op: .system_appearance }) or {
			window.log(.error, 'unable to get system appearance when handling ImmersiveColorSet: ${err}')
			return unhandled()
		}.appearance
		{
			mut guard := window.owner.get().borrow_mut()
			if guard.data.value.appearance == appearance {
				drop_owned(guard)
				return done(0)
			}
			guard.data.value.appearance = appearance
			drop_owned(guard)
		}
		callback := window.invoke_callback(.appearance_changed, CallbackEvent{})!
		if !callback.present { return unhandled() }
		_ := window.call(NativeCall{ op: .configure_dwm_dark_mode, target: handle, appearance: appearance })!
	}
	return done(0)
}

fn (window &Window) handle_input_language_changed() Handled {
	window.log_call(NativeCall{ op: .post_message, target: window.owner.get().config.platform_window, message: wm_gpui_keyboard_layout_changed, wparam: window.owner.get().config.validation_number })
	return done(0)
}

fn (window &Window) handle_device_lost(lparam i64) !Handled {
	if lparam == 0 { return unhandled() }
	_ := window.call(NativeCall{ op: .renderer_device_lost, target: window.owner.get().config.hwnd, other: u64(lparam) }) or { panic('Device lost: ${err}') }
	{
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.force_render_pending = true
		drop_owned(guard)
	}
	return done(0)
}

fn (window &Window) handle_dm_pointer_hit_test(wparam u64) !Handled {
	_ := window.call(NativeCall{ op: .direct_manipulation_pointer, target: window.owner.get().config.hwnd, wparam: wparam })!
	return unhandled()
}

fn (window &Window) get_frame_thicknessx(dpi u32) !int {
	return int(window.call(NativeCall{ op: .get_system_metrics_for_dpi, index: sm_cxsizeframe, count: dpi })!.integer + window.call(NativeCall{ op: .get_system_metrics_for_dpi, index: sm_cxpaddedborder, count: dpi })!.integer)
}

fn (window &Window) get_frame_thicknessy(dpi u32) !int {
	return int(window.call(NativeCall{ op: .get_system_metrics_for_dpi, index: sm_cysizeframe, count: dpi })!.integer + window.call(NativeCall{ op: .get_system_metrics_for_dpi, index: sm_cxpaddedborder, count: dpi })!.integer)
}

fn (window &Window) notify_frame_changed(handle u64) {
	window.log_call(NativeCall{ op: .set_window_pos, target: handle, flags: swp_framechanged | swp_noactivate | swp_nocopybits | swp_nomove | swp_noownerzorder | swp_noreposition | swp_nosendchanging | swp_nosize | swp_nozorder })
}
