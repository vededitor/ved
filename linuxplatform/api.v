// SPDX-License-Identifier: Apache-2.0
module linuxplatform

pub fn (platform &LinuxPlatform) with_common(action fn (mut CommonData)) {
	platform.inner.get().common.with_common(action)
}

pub fn (platform &LinuxPlatform) platform_info() PlatformInfo {
	return PlatformInfo{ freebsd: platform.inner.get().features.freebsd }
}

pub fn (platform &LinuxPlatform) background_executor() Resource {
	return platform.inner.get().common.inner.get().background.clone()
}

pub fn (platform &LinuxPlatform) foreground_executor() Resource {
	return platform.inner.get().common.inner.get().foreground.clone()
}

pub fn (platform &LinuxPlatform) text_system() Resource {
	return platform.inner.get().common.inner.get().text_system.clone()
}

pub struct DummyKeyboardMapper implements Copy {}

pub fn (_ &LinuxPlatform) keyboard_mapper() DummyKeyboardMapper { return DummyKeyboardMapper{} }

pub fn (_ &LinuxPlatform) on_thermal_state_change(callback Callback) {
	mut owned := callback
	owned.drop()
}

pub fn (_ &LinuxPlatform) thermal_state() ThermalState { return .nominal }

pub fn (platform &LinuxPlatform) power_mode() PowerMode {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	return data.power_mode
}

pub fn (platform &LinuxPlatform) on_power_mode_change(callback Callback) ! {
	mut common := platform.common_clone()
	defer { common.drop() }
	common.set_callback(.power_mode_change, callback)
	mut data := unsafe { common.inner.get() }
	data.gate.mutex.lock()
	started := data.power_mode_listeners.len != 0
	data.gate.mutex.unlock()
	if data.features.graphical() && !started {
		task := data.host.spawn_job(Job{ kind: .monitor_power, host: data.host.clone(), executor: data.background.clone(), subjects: [data.power_sender.clone()] })!
		data.gate.mutex.lock()
		data.power_mode_listeners << task
		data.gate.mutex.unlock()
	}
}

pub fn (platform &LinuxPlatform) prevent_idle_sleep(reason &string) Task {
	if !platform.inner.get().features.graphical() {
		return failed_task('Idle sleep prevention for ${debug_text(reason)} requires a Linux windowing backend')
	}
	return platform.prevent_idle_sleep_checked(reason) or { failed_task(err.msg().clone()) }
}

fn (platform &LinuxPlatform) prevent_idle_sleep_checked(reason &string) !Task {
	mut executor := platform.background_executor()
	defer { executor.drop() }
	host := &platform.inner.get().host
	mut channel := host.call(Call{ op: .one_shot_new })!
	defer { channel.drop() }
	host.detached(Job{ kind: .inhibit, host: host.clone(), executor: executor.clone(), subjects: [channel.resource_clone(0)!], text: reason.clone() })!
	return host.spawn_job(Job{ kind: .await_inhibit, host: host.clone(), executor: executor.clone(), subjects: [channel.resource_clone(1)!] })
}

pub fn (platform &LinuxPlatform) compositor_name() !string {
	mut reply := platform.connection_call(Call{ op: .compositor_name })!
	defer { reply.drop() }
	return reply.text.clone()
}

pub fn (platform &LinuxPlatform) graphical_environment() ![]GraphicalEnvironment {
	mut reply := platform.connection_call(Call{ op: .graphical_environment })!
	defer { reply.drop() }
	return reply.environments.clone()
}

pub fn (platform &LinuxPlatform) app_path() !OsString {
	mut reply := platform.inner.get().host.call(Call{ op: .current_exe })!
	defer { reply.drop() }
	if reply.paths.len != 1 {
		return error('linuxplatform: current executable path is unavailable')
	}
	return reply.paths[0].clone()
}

pub fn (platform &LinuxPlatform) restart(binary_paths []OsString, arguments []OsString) {
	mut paths := OsStrings{ values: binary_paths }
	mut args := OsStrings{ values: arguments }
	defer {
		paths.drop()
		args.drop()
	}
	assert paths.values.len <= 1
	host := &platform.inner.get().host
	mut pid := host.call(Call{ op: .process_id }) or {
		host.log(.error, err.msg())
		return
	}
	defer { pid.drop() }
	if paths.values.len == 0 {
		paths.values << platform.app_path() or {
			host.log(.error, 'Failed to get app path: ${err.msg()}')
			return
		}
	}
	host.log(.info, 'Restarting process, using app path: ${debug_os(&paths.values[0])}')
	script := '\n            while kill -0 "\$0" 2>/dev/null; do\n                sleep 0.1\n            done\n\n            app_path="\$1"\n            shift\n            "\$app_path" "\$@"\n            '
	mut restart_args := [os_text('bash'), os_text('-c'), os_string(&script), os_text(pid.number.str()),
		paths.values[0].clone()]
	for arg in &args.values { restart_args << arg.clone() }
	host.call_void(Call{ op: .process_spawn, command: Command{ program: os_text('/usr/bin/env'), arguments: restart_args, process_group: 0 } }) or {
		host.log(.error, 'failed to spawn restart script: ${err.msg()}')
		return
	}
	platform.quit() or { host.log(.error, err.msg()) }
}

struct OsStrings implements Owned, Drop {
mut:
	values []OsString
}

@[markused]
fn (mut values OsStrings) drop() {
	values.values.clear()
	unsafe { values.values.free() }
}

pub fn (platform &LinuxPlatform) screen_capture_sources() !Task {
	if !platform.inner.get().features.screen_capture {
		return failed_task('gpui was compiled without the screen-capture feature')
	}
	mut connection := platform.connection_clone()
	defer { connection.drop() }
	if connection.is_headless() {
		return failed_task('Headless mode does not support screen capture.')
	}
	mut reply := connection.dispatch(&platform.inner.get().host, Call{ op: .screen_capture_sources })!
	defer { reply.drop() }
	return Task{ host: platform.host_clone(), native: reply.resource_clone(0)! }
}

pub fn (platform &LinuxPlatform) open_window(handle Resource, options WindowParams) !Resource {
	mut reply := platform.connection_call(Call{ op: .open_window, subjects: [handle, options.native] })!
	defer { reply.drop() }
	return reply.resource_clone(0)
}

pub fn (platform &LinuxPlatform) open_url(url &string) ! {
	platform.connection_void(Call{ op: .open_uri, text: url.clone() })!
}

pub fn (platform &LinuxPlatform) prompt_for_paths(options PathPromptOptions) !Task {
	if !platform.inner.get().features.graphical() { return ready_task(Reply{ status: .absent }) }
	mut identifier := platform.window_identifier()!
	defer { identifier.drop() }
	return platform.inner.get().host.spawn_job(Job{ kind: .open_paths, host: platform.host_clone(), executor: platform.foreground_executor(), subjects: identifier.resources.clone(), options: options })
}

pub fn (platform &LinuxPlatform) prompt_for_new_path(directory &OsString, suggested_names &[]string) !Task {
	assert suggested_names.len <= 1
	if !platform.inner.get().features.graphical() { return ready_task(Reply{ status: .absent }) }
	mut identifier := platform.window_identifier()!
	defer { identifier.drop() }
	return platform.inner.get().host.spawn_job(Job{ kind: .save_path, host: platform.host_clone(), executor: platform.foreground_executor(), subjects: identifier.resources.clone(), path: directory.clone(), strings: suggested_names.clone() })
}

pub fn (_ &LinuxPlatform) can_select_mixed_files_and_dirs() bool { return false }

pub fn (platform &LinuxPlatform) reveal_path(path &OsString) ! {
	platform.connection_void(Call{ op: .reveal_path, path: path.clone() })!
}

pub fn (platform &LinuxPlatform) open_with_system(path &OsString) ! {
	mut environments := platform.graphical_environment()!
	defer {
		environments.clear()
		unsafe { environments.free() }
	}
	platform.inner.get().host.detached(Job{
		kind:        .open_system
		host:        platform.host_clone()
		executor:    platform.background_executor()
		path:        path.clone()
		flag:        environments.len != 0
		environment: if environments.len == 0 {
			GraphicalEnvironment{}
		} else {
			environments[0].clone()
		}
	})!
}

pub fn (platform &LinuxPlatform) on_system_sleep(callback Callback) ! {
	common := &platform.inner.get().common
	common.set_callback(.system_sleep, callback)
	common.start_power_listener()!
}

pub fn (platform &LinuxPlatform) on_system_wake(callback Callback) ! {
	common := &platform.inner.get().common
	common.set_callback(.system_wake, callback)
	common.start_power_listener()!
}

pub fn (platform &LinuxPlatform) set_app_identity(_ &string, name &string) {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	data.app_names.clear()
	data.app_names << name.clone()
}

pub fn (platform &LinuxPlatform) show_system_notification(notification Notification) ! {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	names := data.app_names.clone()
	data.gate.mutex.unlock()
	data.host.call_void(Call{ op: .notification_show, subjects: [data.notifications.clone()], strings: names, notification: notification })!
}

pub fn (platform &LinuxPlatform) dismiss_system_notification(tag &string) !Task {
	data := platform.inner.get().common.inner.get()
	data.host.call_void(Call{ op: .notification_dismiss, subjects: [data.notifications.clone()], text: tag.clone() })!
	return ready_task(Reply{})
}

pub fn (platform &LinuxPlatform) on_system_notification_response(callback Callback) ! {
	data := platform.inner.get().common.inner.get()
	data.host.call_void(Call{
		op:       .notification_on_response
		subjects: [
			data.notifications.clone(),
			data.foreground.clone(),
		]
		callback: callback
	})!
}

pub fn (platform &LinuxPlatform) set_menus(menus []Menu, _ &Resource) {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	data.menus.clear()
	data.menus = menus
}

pub fn (platform &LinuxPlatform) get_menus() []Menu {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	return data.menus.clone()
}

pub fn (_ &LinuxPlatform) set_dock_menu(menu []MenuItem, _ &Resource) {
	mut owned := MenuItems{ values: menu }
	owned.drop()
}

struct MenuItems implements Owned, Drop {
mut:
	values []MenuItem
}

@[markused]
fn (mut items MenuItems) drop() {
	items.values.clear()
	unsafe { items.values.free() }
}

pub fn (_ &LinuxPlatform) path_for_auxiliary_executable(_ &string) !OsString {
	return error('Platform<LinuxPlatform>::path_for_auxiliary_executable is not implemented yet')
}

pub fn (platform &LinuxPlatform) set_cursor_style(style CursorStyle) ! {
	platform.connection_void(Call{ op: .set_cursor_style, number: u64(style) })!
}

pub fn (platform &LinuxPlatform) hide_cursor_until_mouse_moves() ! {
	platform.connection_void(Call{ op: .hide_cursor_until_mouse_moves })!
}

pub fn (platform &LinuxPlatform) should_auto_hide_scrollbars() bool {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	return data.auto_hide_scrollbars
}

pub fn (platform &LinuxPlatform) write_credentials(url &string, username &string, password &[]u8) !Task {
	return platform.inner.get().host.spawn_job(Job{ kind: .write_credentials, host: platform.host_clone(), executor: platform.background_executor(), text: url.clone(), other: username.clone(), bytes: password.clone() })
}

pub fn (platform &LinuxPlatform) read_credentials(url &string) !Task {
	return platform.inner.get().host.spawn_job(Job{ kind: .read_credentials, host: platform.host_clone(), executor: platform.background_executor(), text: url.clone() })
}

pub fn (platform &LinuxPlatform) delete_credentials(url &string) !Task {
	return platform.inner.get().host.spawn_job(Job{ kind: .delete_credentials, host: platform.host_clone(), executor: platform.background_executor(), text: url.clone() })
}

pub fn (platform &LinuxPlatform) window_appearance() WindowAppearance {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	return data.appearance
}

pub fn (platform &LinuxPlatform) button_layout() WindowButtonLayout {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	return data.button_layout
}

pub fn (platform &LinuxPlatform) text_scale_factor() f32 {
	mut data := unsafe { platform.inner.get().common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	return data.text_scale_factor
}

pub fn (_ &LinuxPlatform) register_url_scheme(_ &string) Task {
	return failed_task('register_url_scheme unimplemented')
}

pub fn (platform &LinuxPlatform) write_to_primary(item ClipboardItem) ! {
	platform.connection_void(Call{ op: .write_primary, subjects: [item.native], text: item.text })!
}

pub fn (platform &LinuxPlatform) write_to_clipboard(item ClipboardItem) ! {
	platform.connection_void(Call{ op: .write_clipboard, subjects: [item.native], text: item.text })!
}

pub fn (_ &LinuxPlatform) add_recent_document(_ &OsString) {}

pub fn (platform &LinuxPlatform) on_keyboard_layout_change(callback Callback) {
	platform.inner.get().common.set_callback(.keyboard_layout_change, callback)
}

pub fn (platform &LinuxPlatform) on_displays_changed(callback Callback) {
	platform.inner.get().common.set_callback(.displays_changed, callback)
}

pub fn (platform &LinuxPlatform) on_open_urls(callback Callback) {
	platform.inner.get().common.set_callback(.open_urls, callback)
}

pub fn (platform &LinuxPlatform) on_quit(callback Callback) {
	platform.inner.get().common.set_callback(.quit, callback)
}

pub fn (platform &LinuxPlatform) on_reopen(callback Callback) {
	platform.inner.get().common.set_callback(.reopen, callback)
}

pub fn (platform &LinuxPlatform) on_app_menu_action(callback Callback) {
	platform.inner.get().common.set_callback(.app_menu_action, callback)
}

pub fn (platform &LinuxPlatform) on_will_open_app_menu(callback Callback) {
	platform.inner.get().common.set_callback(.will_open_app_menu, callback)
}

pub fn (platform &LinuxPlatform) on_validate_app_menu_command(callback Callback) {
	platform.inner.get().common.set_callback(.validate_app_menu_command, callback)
}

pub fn (platform &LinuxPlatform) on_text_scale_factor_change(callback Callback) {
	platform.inner.get().common.set_callback(.text_scale_factor_change, callback)
}

pub fn (platform &LinuxPlatform) keyboard_layout() ![]Resource {
	return platform.connection_resources(Call{ op: .keyboard_layout })
}

pub fn (platform &LinuxPlatform) primary_display() ![]Resource {
	return platform.connection_resources(Call{ op: .primary_display })
}

pub fn (platform &LinuxPlatform) displays() ![]Resource {
	return platform.connection_resources(Call{ op: .displays })
}

pub fn (platform &LinuxPlatform) active_window() ![]Resource {
	return platform.connection_resources(Call{ op: .active_window })
}

pub fn (platform &LinuxPlatform) window_stack() !ResourceList {
	mut reply := platform.connection_call(Call{ op: .window_stack })!
	defer { reply.drop() }
	return ResourceList{ present: reply.status != .absent, values: reply.resources.clone() }
}

pub fn (platform &LinuxPlatform) read_from_primary() ![]Resource {
	return platform.connection_resources(Call{ op: .read_primary })
}

pub fn (platform &LinuxPlatform) read_from_clipboard() ![]Resource {
	return platform.connection_resources(Call{ op: .read_clipboard })
}

pub fn (platform &LinuxPlatform) is_screen_capture_supported() !bool {
	if !platform.inner.get().features.screen_capture { return false }
	return platform.connection_bool(Call{ op: .is_screen_capture_supported })
}

pub fn (platform &LinuxPlatform) is_cursor_visible() !bool {
	return platform.connection_bool(Call{ op: .is_cursor_visible })
}

pub fn (platform &LinuxPlatform) activate(_ bool) {
	platform.inner.get().host.log(.info, 'activate is not implemented on Linux, ignoring the call')
}

pub fn (platform &LinuxPlatform) hide() {
	platform.inner.get().host.log(.info, 'hide is not implemented on Linux, ignoring the call')
}

pub fn (platform &LinuxPlatform) hide_other_apps() {
	platform.inner.get().host.log(.info, 'hide_other_apps is not implemented on Linux, ignoring the call')
}

pub fn (platform &LinuxPlatform) unhide_other_apps() {
	platform.inner.get().host.log(.info, 'unhide_other_apps is not implemented on Linux, ignoring the call')
}
