module windowsevents

pub fn (window &Window) handle_msg(handle u64, message u32, wparam u64, lparam i64) !i64 {
	result := match message {
		wm_mouseactivate { done(ma_activate) }
		wm_activate { window.handle_activate_msg(wparam)! }
		wm_create { window.handle_create_msg(handle) }
		wm_move { window.handle_move_msg(handle, lparam)! }
		wm_size { window.handle_size_msg(wparam, lparam)! }
		wm_getminmaxinfo { window.handle_get_min_max_info_msg(lparam)! }
		wm_entersizemove, wm_entermenuloop { window.handle_size_move_loop(handle)! }
		wm_exitsizemove, wm_exitmenuloop { window.handle_size_move_loop_exit(handle) }
		wm_timer { window.handle_timer_msg(handle, wparam)! }
		wm_nccalcsize { window.handle_calc_client_size(handle, wparam, lparam)! }
		wm_dpichanged { window.handle_dpi_changed_msg(handle, wparam, lparam)! }
		wm_displaychange { window.handle_display_change_msg(handle)! }
		wm_nchittest { window.handle_hit_test_msg(handle, lparam)! }
		wm_paint { window.handle_paint_msg(handle)! }
		wm_close { window.handle_close_msg()! }
		wm_destroy { window.handle_destroy_msg(handle)! }
		wm_mousemove { window.handle_mouse_move_msg(handle, lparam, wparam)! }
		wm_mouseleave, wm_ncmouseleave { window.handle_mouse_leave_msg()! }
		wm_ncmousemove { window.handle_nc_mouse_move_msg(handle, lparam)! }
		wm_nclbuttondblclk, wm_nclbuttondown {
			window.handle_nc_mouse_down_msg(handle, .left, wparam, lparam)!
		}
		wm_ncrbuttondown { window.handle_nc_mouse_down_msg(handle, .right, wparam, lparam)! }
		wm_ncmbuttondown { window.handle_nc_mouse_down_msg(handle, .middle, wparam, lparam)! }
		wm_nclbuttonup { window.handle_nc_mouse_up_msg(handle, .left, wparam, lparam)! }
		wm_ncrbuttonup { window.handle_nc_mouse_up_msg(handle, .right, wparam, lparam)! }
		wm_ncmbuttonup { window.handle_nc_mouse_up_msg(handle, .middle, wparam, lparam)! }
		wm_lbuttondown { window.handle_mouse_down_msg(handle, .left, lparam)! }
		wm_rbuttondown { window.handle_mouse_down_msg(handle, .right, lparam)! }
		wm_mbuttondown { window.handle_mouse_down_msg(handle, .middle, lparam)! }
		wm_xbuttondown { window.handle_xbutton_msg(handle, wparam, lparam, true)! }
		wm_lbuttonup { window.handle_mouse_up_msg(handle, .left, lparam)! }
		wm_rbuttonup { window.handle_mouse_up_msg(handle, .right, lparam)! }
		wm_mbuttonup { window.handle_mouse_up_msg(handle, .middle, lparam)! }
		wm_xbuttonup { window.handle_xbutton_msg(handle, wparam, lparam, false)! }
		wm_mousewheel { window.handle_mouse_wheel_msg(handle, wparam, lparam)! }
		wm_mousehwheel { window.handle_mouse_horizontal_wheel_msg(handle, wparam, lparam)! }
		wm_syskeyup { window.handle_syskeyup_msg(wparam, lparam)! }
		wm_keyup { window.handle_keyup_msg(wparam, lparam)! }
		wm_char { window.handle_char_msg(wparam)! }
		wm_ime_startcomposition { window.handle_ime_position(handle)! }
		wm_ime_composition { window.handle_ime_composition(handle, lparam)! }
		wm_setcursor { window.handle_set_cursor(handle, lparam)! }
		wm_settingchange { window.handle_system_settings_changed(handle, wparam, lparam)! }
		wm_inputlangchange { window.handle_input_language_changed() }
		wm_showwindow { window.handle_window_visibility_changed(handle, wparam)! }
		dm_pointerhittest { window.handle_dm_pointer_hit_test(wparam)! }
		wm_getobject { window.handle_wm_getobject(wparam, lparam)! }
		wm_gpui_presentability_changed { window.handle_presentability_changed(wparam)! }
		wm_gpui_cursor_style_changed, wm_gpui_force_update_window, wm_gpui_gpu_device_lost {
			window.handle_gpui_events(handle, message, wparam, lparam)!
		}
		else { unhandled() }
	}
	if result.is_handled { return result.value }
	return window.call(NativeCall{ op: .def_window_proc, target: handle, message: message, wparam: wparam, lparam: lparam })!.integer
}

fn (window &Window) handle_window_visibility_changed(handle u64, wparam u64) !Handled {
	window.report_visibility()!
	if wparam == 1 { _ := window.draw_window(handle, false)! }
	return unhandled()
}

fn (window &Window) handle_presentability_changed(wparam u64) !Handled {
	if wparam != window.owner.get().config.validation_number { return unhandled() }
	window.report_visibility()!
	return done(0)
}

fn (window &Window) report_visibility() ! {
	if window.snapshot().last_visibility == none { return }
	window.defer_task(.visibility, false)!
}

pub fn (mut task DeferredTask) run() ! {
	if task.done { return }
	task.done = true
	match task.kind {
		.active {
			_ := task.window.invoke_callback(.active, CallbackEvent{ boolean: task.activated })!
		}
		.display { _ := task.window.invoke_callback(.display_changed, CallbackEvent{})! }
		.visibility {
			visible := task.window.call(NativeCall{ op: .is_window_presentable, target: task.window.owner.get().config.hwnd })!.boolean
			visibility := if visible { Visibility.visible } else { Visibility.hidden }
			{
				mut guard := task.window.owner.get().borrow_mut()
				if previous := guard.data.value.last_visibility {
					if previous == visibility {
						drop_owned(guard)
						return
					}
				}
				guard.data.value.last_visibility = visibility
				drop_owned(guard)
			}
			_ := task.window.invoke_callback(.visibility, CallbackEvent{ visibility: visibility })!
		}
	}
}

fn (window &Window) handle_gpui_events(handle u64, message u32, wparam u64, lparam i64) !Handled {
	if wparam != window.owner.get().config.validation_number { return unhandled() }
	return match message {
		wm_gpui_cursor_style_changed { window.handle_cursor_changed(lparam) }
		wm_gpui_force_update_window { window.draw_window(handle, true)! }
		wm_gpui_gpu_device_lost { window.handle_device_lost(lparam)! }
		else { panic('unreachable GPUI window event') }
	}
}

fn (window &Window) draw_window(handle u64, force_render bool) !Handled {
	draw_guard := window.owner.get().shared_state.coordinator.get().try_begin_draw() or {
		window.log(.debug, 'deferring re-entrant draw of window ${handle}')
		if force_render {
			mut guard := window.owner.get().borrow_mut()
			guard.data.value.force_render_pending = true
			drop_owned(guard)
		}
		window.log_call(NativeCall{ op: .validate_rect, target: handle })
		return done(0)
	}
	defer { drop_owned(draw_guard) }
	owners := window.take_callback(.request_frame)
	if owners.len == 0 { return unhandled() }
	window.perform_draw(handle, force_render, owners[0].get()) or {
		window.restore_callback(.request_frame, owners)
		return err
	}
	window.restore_callback(.request_frame, owners)
	window.update_ime_enabled(handle)!
	window.log_call(NativeCall{ op: .validate_rect, target: handle })
	return done(0)
}

fn (window &Window) perform_draw(handle u64, force bool, request_frame &Callback) ! {
	_ := window.call(NativeCall{ op: .direct_manipulation_update, target: handle })!
	events := window.call(NativeCall{ op: .direct_manipulation_drain, target: handle })!
	if events.inputs.len > 0 { window.dispatch_manipulation_events(&events.inputs)! }
	mut forced := force
	mut guard := window.owner.get().borrow_mut()
	if !forced {
		forced = guard.data.value.force_render_pending
		guard.data.value.force_render_pending = false
	}
	drop_owned(guard)
	if forced { _ := window.call(NativeCall{ op: .renderer_mark_drawable, target: handle })! }
	mut signal_guard := window.owner.get().borrow_mut()
	signal := signal_guard.data.value.frame_signal
	signal_guard.data.value.frame_signal = none
	drop_owned(signal_guard)
	mut options := RequestFrameOptions{ force_render: forced }
	if value := signal {
		options = RequestFrameOptions{ force_render: forced, signal_at: value.at, signal_source: value.source }
	}
	_ := request_frame.invoke(&request_frame.resource, window, &CallbackEvent{ frame: options })!
}

fn (window &Window) dispatch_manipulation_events(events &[]Input) ! {
	owners := window.take_callback(.input)
	if owners.len == 0 { return }
	for index in 0 .. events.len {
		_ := owners[0].get().invoke(&owners[0].get().resource, window, &CallbackEvent{ input: (*events)[index].clone() }) or {
			window.restore_callback(.input, owners)
			return err
		}
	}
	window.restore_callback(.input, owners)
}
