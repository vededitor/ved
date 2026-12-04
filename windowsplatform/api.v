module windowsplatform

import sync.arc

pub fn (platform &Platform) platform_info() PlatformInfo {
	return PlatformInfo{ os: .windows, target: .native }
}

pub fn (platform &Platform) background_executor() Object {
	return platform.owner.get().background.clone()
}

pub fn (platform &Platform) foreground_executor() Object {
	return platform.owner.get().foreground.clone()
}

pub fn (platform &Platform) text_system() Object { return platform.owner.get().text.clone() }

pub fn (platform &Platform) keyboard_layout() !Object {
	return platform.owner.get().backend.object(NativeCall{ op: .keyboard_layout }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return platform.owner.get().backend.object(NativeCall{ op: .unknown_keyboard_layout })
	}
}

pub fn (platform &Platform) keyboard_mapper() !Object {
	return platform.owner.get().backend.object(NativeCall{ op: .keyboard_mapper })
}

pub fn (platform &Platform) on_thermal_state_change(callback Callback) { drop_owned(callback) }

pub fn (platform &Platform) thermal_state() ThermalState { return .nominal }

pub fn (platform &Platform) prevent_idle_sleep(reason &string) Task {
	request := prevent_idle_sleep(&platform.owner.get().backend, reason) or { return failed_task(&platform.owner.get().backend, err.msg()) }
	return ready_task(&platform.owner.get().backend, TaskResult{ activities: [request] })
}

pub fn (platform &Platform) run(on_finish_launching Callback) ! {
	if !platform.owner.get().headless { platform.connect_initially() }
	_ := on_finish_launching.invoke(&on_finish_launching.resource, &platform.owner.get().inner, &CallbackEvent{ kind: .finish_launching })!
	drop_owned(on_finish_launching)
	for {
		reply := platform.owner.get().backend.call(NativeCall{ op: .get_message })!
		if reply.integer == 0 { break }
		if reply.messages.len == 0 {
			return error('GetMessageW returned no MSG while its BOOL was nonzero')
		}
		platform.owner.get().inner.process_message(&reply.messages[0])!
	}
	_ := platform.owner.get().inner.with_callback(.quit, CallbackEvent{ kind: .quit })!
}

pub fn (platform &Platform) activate(_ bool) {}

pub fn (platform &Platform) hide() {}

pub fn (platform &Platform) hide_other_apps() { panic('unimplemented: Windows hide_other_apps') }

pub fn (platform &Platform) unhide_other_apps() {
	panic('unimplemented: Windows unhide_other_apps')
}

pub fn (platform &Platform) displays() ![]Object {
	reply := platform.owner.get().backend.call(NativeCall{ op: .displays })!
	defer { drop_owned(reply) }
	return reply.objects.clone()
}

pub fn (platform &Platform) primary_display() ?Object {
	reply := platform.owner.get().backend.call(NativeCall{ op: .primary_display }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return none
	}
	defer { drop_owned(reply) }
	if reply.objects.len == 0 { return none }
	return reply.objects[0].clone()
}

pub fn (platform &Platform) is_screen_capture_supported() bool { return true }

pub fn (platform &Platform) screen_capture_sources() !Object {
	return platform.owner.get().backend.object(NativeCall{ op: .screen_capture_sources, objects: [platform.owner.get().foreground.clone()] })
}

pub fn (platform &Platform) active_window() ?u64 {
	reply := platform.owner.get().backend.call(NativeCall{ op: .get_active_window }) or { return none }
	window := platform.window_from_hwnd(reply.number) or { return none }
	defer { drop_owned(window) }
	return window.entity
}

pub fn (platform &Platform) open_window(handle u64, options WindowParams) !WindowRecord {
	if !platform.is_windowed() {
		drop_owned(options)
		return error('cannot open windows while headless')
	}
	reply := platform.owner.get().backend.call(NativeCall{ op: .window_new, values: [handle], creation: [platform.generate_creation_info()], window_params: [options] })!
	defer { drop_owned(reply) }
	if reply.windows.len == 0 || reply.windows[0].frame_signals.len == 0 {
		return error('WindowsWindow.new returned no window/frame signal')
	}
	platform.owner.get().windows.add(TrackedWindow{ handle: reply.windows[0].handle, frame_signal: reply.windows[0].frame_signals[0].clone(), presentable: new_flag(false) })
	return reply.windows[0].clone()
}

pub fn (platform &Platform) window_appearance() Appearance {
	reply := platform.owner.get().backend.call(NativeCall{ op: .system_appearance }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return .light
	}
	return reply.appearance
}

pub fn (platform &Platform) can_select_mixed_files_and_dirs() bool { return false }

pub fn (platform &Platform) on_system_wake(callback Callback) {
	platform.owner.get().inner.set_callback(.system_wake, callback)
	guard := platform.owner.get().borrow_mut()
	already := guard.data.suspend_handles.len > 0
	drop_owned(guard)
	if already { return }
	reply := platform.owner.get().backend.call(NativeCall{ op: .register_suspend_resume, hwnd: platform.owner.get().handle }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return
	}
	mut updated := platform.owner.get().borrow_mut()
	updated.data.suspend_handles << reply.number
	drop_owned(updated)
}

pub fn (platform &Platform) power_mode() PowerMode {
	guard := platform.owner.get().inner.owner.get().borrow_mut()
	low := guard.data.low_power
	drop_owned(guard)
	return if low { .low_power } else { .high_power }
}

pub fn (platform &Platform) on_power_mode_change(callback Callback) {
	platform.owner.get().inner.set_callback(.low_power_mode_change, callback)
	guard := platform.owner.get().borrow_mut()
	already := guard.data.power_handles.len > 0
	drop_owned(guard)
	if already { return }
	reply := platform.owner.get().backend.call(NativeCall{ op: .register_power_setting, hwnd: platform.owner.get().handle }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return
	}
	mut updated := platform.owner.get().borrow_mut()
	updated.data.power_handles << reply.number
	drop_owned(updated)
}

pub fn (platform &Platform) set_app_identity(identifier &string, name &string) {
	if platform.owner.get().has_package_identity { return }
	_ := platform.owner.get().backend.call(NativeCall{ op: .set_app_user_model_id, paths: [NativeString{ units: nul_terminated(identifier) }] }) or {
		platform.owner.get().backend.log(.warn, 'failed to set the process AppUserModelID: ${err.msg()}')
		NativeReply{}
	}
	mut guard := platform.owner.get().borrow_mut()
	guard.data.identities = [AppIdentity{ identifier: identifier.clone(), name: name.clone() }]
	drop_owned(guard)
}

pub fn (platform &Platform) show_system_notification(notification SystemNotification) {
	defer { drop_owned(notification) }
	guard := platform.owner.get().borrow_mut()
	mut identity := []string{}
	if guard.data.identities.len > 0 {
		identity << guard.data.identities[0].identifier.clone()
		identity << guard.data.identities[0].name.clone()
	}
	drop_owned(guard)
	platform.owner.get().backend.log_call(NativeCall{
		op:      .show_notification
		objects: [
			platform.owner.get().notifications.clone(),
			notification.object.clone(),
		]
		boolean: platform.owner.get().has_package_identity
		strings: identity
	})
}

pub fn (platform &Platform) dismiss_system_notification(tag &string) Task {
	platform.owner.get().backend.log_call(NativeCall{ op: .dismiss_notification, objects: [platform.owner.get().notifications.clone()], strings: [tag.clone()] })
	return ready_task(&platform.owner.get().backend, TaskResult{})
}

pub fn (platform &Platform) on_system_notification_response(callback Callback) {
	platform.owner.get().backend.log_call(NativeCall{
		op:        .notification_response
		objects:   [
			platform.owner.get().notifications.clone(),
			platform.owner.get().foreground.clone(),
		]
		callbacks: [arc.new(callback)]
	})
}

pub fn (platform &Platform) set_menus(menus []Menu) ! {
	defer { drop_owned(menus) }
	mut owned := []Menu{cap: menus.len}
	for index in 0 .. menus.len {
		object := platform.owner.get().backend.object(NativeCall{ op: .menu_owned, objects: [menus[index].object.clone()] })!
		owned << Menu{ object: object }
	}
	mut guard := platform.owner.get().inner.owner.get().borrow_mut()
	mut old := []Menu{}
	for guard.data.menus.len > 0 { old << guard.data.menus.pop() }
	guard.data.menus = owned
	drop_owned(guard)
	drop_owned(old)
}

pub fn (platform &Platform) get_menus() ?[]Menu {
	guard := platform.owner.get().inner.owner.get().borrow_mut()
	menus := guard.data.menus.clone()
	drop_owned(guard)
	return menus
}

pub fn (platform &Platform) app_path() !NativeString {
	reply := platform.owner.get().backend.call(NativeCall{ op: .current_exe })!
	defer { drop_owned(reply) }
	if reply.native_strings.len == 0 { return error('current_exe returned no path') }
	return reply.native_strings[0].clone()
}

pub fn (platform &Platform) path_for_auxiliary_executable(_ &string) !NativeString {
	return error('not yet implemented')
}

pub fn (platform &Platform) set_cursor_style(style CursorStyle) {
	reply := platform.owner.get().backend.call(NativeCall{ op: .load_cursor, cursor: style }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return
	}
	cursor := if reply.present { ?u64(reply.number) } else { ?u64(none) }
	guard := platform.owner.get().inner.owner.get().borrow_mut()
	changed := guard.data.current_cursor != cursor
	drop_owned(guard)
	if changed {
		platform.post_message(.cursor_style_changed, platform.owner.get().inner.owner.get().validation, i64(cursor or { 0 }))
		mut updated := platform.owner.get().inner.owner.get().borrow_mut()
		updated.data.current_cursor = cursor
		drop_owned(updated)
	}
}

pub fn (platform &Platform) hide_cursor_until_mouse_moves() {
	guard := platform.owner.get().inner.owner.get().borrow_mut()
	was_visible := guard.data.cursor_visible.swap(false)
	drop_owned(guard)
	if !was_visible { return }
	windows := platform.owner.get().windows.owner.get().borrow_read()
	defer { drop_owned(windows) }
	for index in 0 .. windows.data.windows.len {
		reply := platform.owner.get().backend.call(NativeCall{ op: .lookup_window, hwnd: windows.data.windows[index].handle }) or { continue }
		defer { drop_owned(reply) }
		if reply.windows.len > 0 && reply.windows[0].hovered {
			platform.owner.get().backend.log_call(NativeCall{ op: .set_cursor, hwnd: 0 })
			break
		}
	}
}

pub fn (platform &Platform) is_cursor_visible() bool {
	guard := platform.owner.get().inner.owner.get().borrow_mut()
	visible := guard.data.cursor_visible.load()
	drop_owned(guard)
	return visible
}

pub fn (platform &Platform) should_auto_hide_scrollbars() bool {
	return should_auto_hide_scrollbars(&platform.owner.get().backend) or {
		platform.owner.get().backend.log(.error, err.msg())
		false
	}
}

pub fn (platform &Platform) write_to_clipboard(item ClipboardItem) {
	defer { drop_owned(item) }
	platform.owner.get().backend.log_call(NativeCall{ op: .clipboard_write, objects: [item.object.clone()] })
}

pub fn (platform &Platform) read_from_clipboard() ?ClipboardItem {
	reply := platform.owner.get().backend.call(NativeCall{ op: .clipboard_read }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return none
	}
	defer { drop_owned(reply) }
	if reply.objects.len == 0 { return none }
	return ClipboardItem{ object: reply.objects[0].clone() }
}

pub fn (platform &Platform) register_url_scheme(_ &string) Task {
	return failed_task(&platform.owner.get().backend, 'register_url_scheme unimplemented')
}

pub fn (platform &Platform) perform_dock_menu_action(action u64) {
	platform.owner.get().backend.post(Message{ hwnd: platform.owner.get().handle, kind: .dock_menu_action, wparam: platform.owner.get().inner.owner.get().validation, lparam: i64(action) }) or { platform.owner.get().backend.log(.error, err.msg()) }
}

pub fn (platform &Platform) on_keyboard_layout_change(callback Callback) {
	platform.owner.get().inner.set_callback(.keyboard_layout_change, callback)
}

pub fn (platform &Platform) on_displays_changed(callback Callback) {
	platform.owner.get().inner.set_callback(.displays_changed, callback)
}

pub fn (platform &Platform) on_open_urls(callback Callback) {
	platform.owner.get().inner.set_callback(.open_urls, callback)
}

pub fn (platform &Platform) on_quit(callback Callback) {
	platform.owner.get().inner.set_callback(.quit, callback)
}

pub fn (platform &Platform) on_reopen(callback Callback) {
	platform.owner.get().inner.set_callback(.reopen, callback)
}

pub fn (platform &Platform) on_system_sleep(callback Callback) {
	platform.owner.get().inner.set_callback(.system_sleep, callback)
}

pub fn (platform &Platform) on_app_menu_action(callback Callback) {
	platform.owner.get().inner.set_callback(.app_menu_action, callback)
}

pub fn (platform &Platform) on_will_open_app_menu(callback Callback) {
	platform.owner.get().inner.set_callback(.will_open_app_menu, callback)
}

pub fn (platform &Platform) on_validate_app_menu_command(callback Callback) {
	platform.owner.get().inner.set_callback(.validate_app_menu_command, callback)
}
