// SPDX-License-Identifier: Apache-2.0
module iosplatform

import os

pub fn (platform &IosPlatform) root_view_controller() NativeObjects {
	state := platform.inner.get()
	mut scene := state.api.scene_windows(&state.native)
	defer { scene.drop() }
	mut windows := NativeObjects{}
	if scene.has_scene {
		for index in 0 .. scene.windows.values.len {
			if state.api.is_key_window(&state.native, &scene.windows.values[index]) {
				windows.values << scene.windows.values[index].clone()
				break
			}
		}
		if windows.values.len == 0 && scene.windows.values.len > 0 {
			windows.values << scene.windows.values[0].clone()
		}
	} else {
		assert state.api.is_main_thread(&state.native), 'UIKit requires the main thread'
		windows = state.api.legacy_key_window(&state.native)
	}
	defer { windows.drop() }
	if windows.values.len == 0 { return NativeObjects{} }
	return state.api.root_controller(&state.native, &windows.values[0])
}

pub fn (platform &IosPlatform) presented_view_controller() NativeObjects {
	state := platform.inner.get()
	mut current := platform.root_view_controller()
	for current.values.len > 0 {
		mut presented := state.api.presented_controller(&state.native, &current.values[0])
		if presented.values.len == 0 {
			presented.drop()
			break
		}
		current.drop()
		current = presented
	}
	return current
}

pub fn (platform &IosPlatform) dismiss_presented_browser() {
	state := platform.inner.get()
	mut current := platform.root_view_controller()
	defer { current.drop() }
	if current.values.len == 0 { return }
	for {
		mut presented := state.api.presented_controller(&state.native, &current.values[0])
		if presented.values.len == 0 {
			presented.drop()
			return
		}
		if state.api.is_safari_controller(&state.native, &presented.values[0]) {
			state.api.dismiss_controller(&state.native, &presented.values[0], true)
			presented.drop()
			return
		}
		current.drop()
		current = presented
	}
}

pub fn (platform &IosPlatform) open_url_with_system(url &Resource) {
	state := platform.inner.get()
	assert state.api.is_main_thread(&state.native), 'UIKit requires the main thread'
	state.api.open_url_system(&state.native, url)
}

pub struct IosKeyboardLayout implements Copy {}

pub fn (_ IosKeyboardLayout) id() string { return 'ios-default' }

pub fn (_ IosKeyboardLayout) name() string { return 'iOS Default' }

pub struct DummyKeyboardMapper implements Copy {}

pub fn (_ &IosPlatform) platform_info() PlatformInfo { return PlatformInfo{} }

pub fn (platform &IosPlatform) on_displays_changed(callback Callback) {
	platform.set_callback(.displays, callback)
}

pub fn (platform &IosPlatform) background_executor() Resource {
	return platform.inner.get().background.clone()
}

pub fn (platform &IosPlatform) foreground_executor() Resource {
	return platform.inner.get().foreground.clone()
}

pub fn (platform &IosPlatform) text_system() Resource { return platform.inner.get().text.clone() }

pub fn (platform &IosPlatform) run(on_finish_launching Callback) {
	state := platform.inner.get()
	state.api.run_application(&state.native, platform, on_finish_launching)
}

fn (platform &IosPlatform) log(level LogLevel, text string) {
	state := platform.inner.get()
	state.api.log(&state.native, level, &text)
}

pub fn (platform &IosPlatform) quit() {
	platform.log(.warn, 'iOS apps cannot programmatically quit')
}

pub fn (platform &IosPlatform) restart(_ ?string, _ []string) {
	platform.log(.warn, 'iOS apps cannot restart themselves')
}

pub fn (platform &IosPlatform) activate(_ bool) { platform.dismiss_presented_browser() }

pub fn (_ &IosPlatform) hide() {}

pub fn (_ &IosPlatform) hide_other_apps() {}

pub fn (_ &IosPlatform) unhide_other_apps() {}

pub fn (platform &IosPlatform) displays() NativeObjects {
	state := platform.inner.get()
	return state.api.all_displays(&state.native)
}

pub fn (platform &IosPlatform) primary_display() NativeObjects {
	state := platform.inner.get()
	return NativeObjects{ values: [state.api.main_display(&state.native)] }
}

pub fn (_ &IosPlatform) active_window() ?u64 { return none }

pub fn (platform &IosPlatform) open_window(handle u64, options WindowParams) !Resource {
	state := platform.inner.get()
	window := state.api.create_window(&state.native, handle, options, platform)!
	state.api.register_window(&state.native, &window)
	return window
}

pub fn (platform &IosPlatform) window_appearance() WindowAppearance {
	state := platform.inner.get()
	mut root := platform.root_view_controller()
	defer { root.drop() }
	if root.values.len == 0 { return .light }
	return if state.api.controller_style(&state.native, &root.values[0]) == .dark {
		.dark
	} else {
		.light
	}
}

pub fn (platform &IosPlatform) open_url(url &string) {
	state := platform.inner.get()
	mut native_url := state.api.parse_url(&state.native, url)
	defer { native_url.drop() }
	if native_url.values.len == 0 {
		platform.log(.error, 'GPUI iOS: Could not parse URL: ${*url}')
		return
	}
	if url.starts_with('https://') || url.starts_with('http://') {
		mut controller := platform.presented_view_controller()
		defer { controller.drop() }
		if controller.values.len > 0 {
			mut browser := init_with_url(&state.native, &state.api, &native_url.values[0])
			state.api.present_controller(&state.native, &controller.values[0], &browser, true)
			browser.drop()
			return
		}
	}
	platform.open_url_with_system(&native_url.values[0])
}

// Typed stand-in for the missing objc2 SafariServices initializer declaration.
pub fn init_with_url(native &Resource, api &NativeApi, url &Resource) Resource {
	assert api.is_main_thread(native), 'UIKit requires the main thread'
	return api.safari_init_with_url(native, url)
}

pub fn (platform &IosPlatform) on_open_urls(callback Callback) {
	platform.set_callback(.open_urls, callback)
}

pub fn (_ &IosPlatform) register_url_scheme(_ &string) Task { return ready_task(TaskResult{}) }

pub fn (platform &IosPlatform) prompt_for_paths(_ PathPromptOptions) Receiver {
	mut sender, receiver := channel()
	if !sender.send(TaskResult{ errors: ['File picker not yet implemented for iOS'] }) {
		platform.log(.debug, 'GPUI iOS: File picker receiver was dropped')
	}
	sender.drop()
	return receiver
}

pub fn (platform &IosPlatform) prompt_for_new_path(_ &string, _ ?string) Receiver {
	mut sender, receiver := channel()
	if !sender.send(TaskResult{ errors: ['Save dialog not yet implemented for iOS'] }) {
		platform.log(.debug, 'GPUI iOS: Save dialog receiver was dropped')
	}
	sender.drop()
	return receiver
}

pub fn (_ &IosPlatform) can_select_mixed_files_and_dirs() bool { return false }

pub fn (_ &IosPlatform) reveal_path(_ &string) {}

pub fn (_ &IosPlatform) open_with_system(_ &string) {}

pub fn (platform &IosPlatform) on_quit(callback Callback) { platform.set_callback(.quit, callback) }

pub fn (_ &IosPlatform) on_reopen(callback Callback) { discard_callback(callback) }

pub fn (_ &IosPlatform) on_system_wake(callback Callback) { discard_callback(callback) }

pub fn (_ &IosPlatform) on_system_sleep(callback Callback) { discard_callback(callback) }

pub fn (_ &IosPlatform) prevent_idle_sleep(_ &string) Task {
	return ready_task(TaskResult{ errors: ['Idle sleep prevention is not implemented for iOS'] })
}

pub fn (platform &IosPlatform) on_app_lifecycle(callback Callback) {
	platform.set_callback(.lifecycle, callback)
}

pub fn (platform &IosPlatform) on_memory_warning(callback Callback) {
	platform.set_callback(.memory_warning, callback)
}

pub fn (_ &IosPlatform) set_menus(_ []Menu, _ &Keymap) {}

pub fn (_ &IosPlatform) set_dock_menu(_ []MenuItem, _ &Keymap) {}

pub fn (_ &IosPlatform) on_app_menu_action(callback Callback) { discard_callback(callback) }

pub fn (_ &IosPlatform) on_will_open_app_menu(callback Callback) { discard_callback(callback) }

pub fn (_ &IosPlatform) on_validate_app_menu_command(callback Callback) {
	discard_callback(callback)
}

pub fn (platform &IosPlatform) app_path() !string {
	state := platform.inner.get()
	return state.api.bundle_path(&state.native)
}

pub fn (platform &IosPlatform) path_for_auxiliary_executable(name &string) !string {
	path := platform.app_path()!
	return if os.is_abs_path(*name) { name.clone() } else { os.join_path(path, *name) }
}

pub fn (_ &IosPlatform) set_cursor_style(_ CursorStyle) {}

pub fn (_ &IosPlatform) hide_cursor_until_mouse_moves() {}

pub fn (_ &IosPlatform) is_cursor_visible() bool { return false }

pub fn (_ &IosPlatform) should_auto_hide_scrollbars() bool { return true }

pub fn (platform &IosPlatform) write_to_clipboard(item ClipboardItem) {
	state := platform.inner.get()
	if text := item.text { state.api.set_pasteboard_string(&state.native, &text) }
}

pub fn (platform &IosPlatform) read_from_clipboard() ?ClipboardItem {
	state := platform.inner.get()
	text := state.api.pasteboard_string(&state.native) or { return none }
	return ClipboardItem{ text: text }
}

pub fn (platform &IosPlatform) write_credentials(url &string, username &string, password &[]u8) Task {
	state := platform.inner.get()
	job := CredentialJob{ operation: .write, native: state.native.clone(), url: url.clone(), username: username.clone(), password: password.clone(), api: state.api }
	return state.api.spawn_background(&state.native, &state.background, job)
}

pub fn (platform &IosPlatform) read_credentials(url &string) Task {
	state := platform.inner.get()
	job := CredentialJob{ operation: .read, native: state.native.clone(), url: url.clone(), api: state.api }
	return state.api.spawn_background(&state.native, &state.background, job)
}

pub fn (platform &IosPlatform) delete_credentials(url &string) Task {
	state := platform.inner.get()
	job := CredentialJob{ operation: .delete_, native: state.native.clone(), url: url.clone(), api: state.api }
	return state.api.spawn_background(&state.native, &state.background, job)
}

pub fn (_ &IosPlatform) on_keyboard_layout_change(callback Callback) { discard_callback(callback) }

pub fn (platform &IosPlatform) thermal_state() ThermalState {
	state := platform.inner.get()
	return state.api.thermal_state(&state.native)
}

pub fn (platform &IosPlatform) on_thermal_state_change(callback Callback) {
	state := platform.inner.get()
	observer := state.api.observe_thermal(&state.native, &state.foreground, callback)
	platform.replace_process_observer(observer, true)
}

pub fn (platform &IosPlatform) power_mode() PowerMode {
	state := platform.inner.get()
	return state.api.power_mode(&state.native)
}

pub fn (platform &IosPlatform) on_power_mode_change(callback Callback) {
	state := platform.inner.get()
	observer := state.api.observe_power(&state.native, &state.foreground, callback)
	platform.replace_process_observer(observer, false)
}

fn (platform &IosPlatform) replace_process_observer(observer Resource, thermal bool) {
	state := platform.inner.get()
	mut old := NativeObjects{}
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		if thermal {
			for data.thermal_observer.len > 0 {
				old.values << data.thermal_observer.pop()
			}
			data.thermal_observer << observer
		} else {
			for data.power_observer.len > 0 { old.values << data.power_observer.pop() }
			data.power_observer << observer
		}
	}
	old.drop()
}

pub fn (_ &IosPlatform) keyboard_layout() IosKeyboardLayout { return IosKeyboardLayout{} }

pub fn (_ &IosPlatform) keyboard_mapper() DummyKeyboardMapper { return DummyKeyboardMapper{} }

fn discard_callback(callback Callback) {
	mut owned := callback
	owned.drop()
}
