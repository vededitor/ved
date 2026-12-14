// SPDX-License-Identifier: Apache-2.0
module macosplatform

import encoding.utf8
import sync.arc

fn callback_index(data &PlatformData, kind CallbackKind) int {
	for i := 0; i < data.callbacks.len; i++ { if data.callbacks[i].kind == kind { return i } }
	return -1
}

fn install_callback(owner &Platform, kind CallbackKind, callback Callback) {
	mut old := []Callback{}
	mut guard := owner.get().borrow_mut()
	mut index := callback_index(guard.data, kind)
	if index < 0 {
		guard.data.callbacks << CallbackEntry{ kind: kind }
		index = guard.data.callbacks.len - 1
	}
	for guard.data.callbacks[index].callbacks.len > 0 {
		old << guard.data.callbacks[index].callbacks.pop()
	}
	guard.data.callbacks[index].callbacks << callback
	drop_owned(guard)
	drop_owned(old)
}

fn take_callbacks(owner &Platform, kind CallbackKind) []Callback {
	mut result := []Callback{}
	mut guard := owner.get().borrow_mut()
	index := callback_index(guard.data, kind)
	if index >= 0 {
		for guard.data.callbacks[index].callbacks.len > 0 {
			result << guard.data.callbacks[index].callbacks.pop()
		}
	}
	drop_owned(guard)
	return result
}

fn restore_callback(owner &Platform, kind CallbackKind, callback Callback) {
	mut guard := owner.get().borrow_mut()
	index := callback_index(guard.data, kind)
	if index >= 0 && guard.data.callbacks[index].callbacks.len == 0 {
		guard.data.callbacks[index].callbacks << callback
		drop_owned(guard)
	} else {
		drop_owned(guard)
		drop_owned(callback)
	}
}

fn take_callback(mut callbacks []Callback) Callback { return callbacks.pop() }

fn invoke_stored(owner &Platform, kind CallbackKind, args CallbackArgs, once bool) bool {
	mut callbacks := take_callbacks(owner, kind)
	if callbacks.len == 0 {
		drop_owned(args)
		return false
	}
	callback := take_callback(mut callbacks)
	mut result := false
	if kind in [.open_urls, .notification_response] {
		result = callback.invoke_owned(&callback.native, owner, args)
	} else {
		result = callback.invoke(&callback.native, owner, &args)
		drop_owned(args)
	}
	if once { drop_owned(callback) } else { restore_callback(owner, kind, callback) }
	return result
}

fn has_callback(data &PlatformData, kind CallbackKind) bool {
	index := callback_index(data, kind)
	return index >= 0 && data.callbacks[index].callbacks.len > 0
}

fn platform_object(owner &Platform) PlatformObject {
	return PlatformObject{ ivar: IvarInfo{ exists: true, encoding: '^v', encoding_is_pointer: true }, platform: owner.downgrade() }
}

pub fn mac_platform_ivar(object &'a PlatformObject) &'a IvarInfo {
	assert object.ivar.exists, 'platform ivar is missing'
	assert utf8.validate_str(object.ivar.encoding), 'platform ivar encoding is not UTF-8'
	assert object.ivar.encoding_is_pointer, 'platform ivar has an unexpected type encoding'
	return &object.ivar
}

pub fn get_mac_platform(object &PlatformObject) Platform {
	_ = mac_platform_ivar(object)
	return Platform{ inner: object.platform.upgrade() or { panic('platform ivar is null or released') } }
}

pub fn will_finish_launching(owner &Platform) {
	// The autofill heuristic controller causes slowdown and high CPU usage.
	// We don't know exactly why. This disables the full heuristic controller.
	//
	// Adapted from: https://github.com/ghostty-org/ghostty/pull/8625
	name := 'NSAutoFillHeuristicControllerEnabled'
	if !owner.get().host.flag(NativeCall{ op: .user_default_exists, texts: [name] }) {
		owner.get().host.perform(NativeCall{ op: .user_default_set_false, texts: [name] })
	}
}

pub fn did_finish_launching(owner &Platform) {
	app := application(owner)
	guard := owner.get().borrow_mut()
	policy := guard.data.policy
	drop_owned(guard)
	owner.get().host.perform(NativeCall{ op: .set_activation_policy, objects: [app.clone()], number: native_activation_policy(policy) })
	delegate := owner.get().host.object(NativeCall{ op: .delegate, objects: [app] })
	defer { drop_owned(delegate) }
	owner.get().host.perform(NativeCall{ op: .register_notification, objects: [delegate.clone()], texts: [
		'NSTextInputContextKeyboardSelectionDidChangeNotification',
		'onKeyboardLayoutChange:',
	] })
	// Posted when a display is connected, disconnected, rearranged, or
	// changes mode, which includes its refresh rate.
	owner.get().host.perform(NativeCall{ op: .register_notification, objects: [delegate.clone()], texts: [
		'NSApplicationDidChangeScreenParametersNotification',
		'onScreenParametersChange:',
	] })
	mut state := owner.get().borrow_mut()
	register := (has_callback(state.data, .system_sleep) || has_callback(state.data, .system_wake)) && !state.data.power_observers_registered
	if register { state.data.power_observers_registered = true }
	drop_owned(state)
	if register { register_system_power_observers(&owner.get().host, &delegate) }
	invoke_stored(owner, .finish_launching, CallbackArgs{}, true)
}

/// `observer` must be the app delegate, whose class declares `onSystemSleep:`
/// and `onSystemWake:` (see `build_classes`).
pub fn register_system_power_observers(host &Host, observer &arc.Arc[macosplatform.Resource]) {
	// SAFETY: both selectors are declared on the delegate class with the
	// notification-handler signature these observers are invoked with.
	host.perform(NativeCall{ op: .register_workspace_notification, objects: [observer.clone()], texts: [
		'NSWorkspaceWillSleepNotification',
		'onSystemSleep:',
	] })
	host.perform(NativeCall{ op: .register_workspace_notification, objects: [observer.clone()], texts: [
		'NSWorkspaceDidWakeNotification',
		'onSystemWake:',
	] })
}

pub fn ensure_system_power_observers(owner &Platform) {
	guard := owner.get().borrow_mut()
	registered := guard.data.power_observers_registered
	drop_owned(guard)
	if registered { return }
	// The shared application must be created through APP_CLASS; before launch
	// there is no delegate and did_finish_launching registers the observers.
	delegates := owner.get().host.optional_object(NativeCall{ op: .delegate, objects: [application(owner)] })
	defer { drop_owned(delegates) }
	if delegates.len > 0 {
		register_system_power_observers(&owner.get().host, &delegates[0])
		mut state := owner.get().borrow_mut()
		state.data.power_observers_registered = true
		drop_owned(state)
	}
}

pub fn should_handle_reopen(owner &Platform, has_open_windows bool) bool {
	if !has_open_windows { invoke_stored(owner, .reopen, CallbackArgs{}, false) }
	return true
}

pub fn will_terminate(owner &Platform) { invoke_stored(owner, .quit, CallbackArgs{}, false) }

pub fn keyboard_layout_changed(owner &Platform) {
	layout := keyboard_layout(owner)
	id := owner.get().host.text(NativeCall{ op: .keyboard_layout_id, objects: [layout] })
	mapper := owner.get().host.object(NativeCall{ op: .new_keyboard_mapper, texts: [id] })
	mut guard := owner.get().borrow_mut()
	guard.data.keyboard_mapper = mapper
	drop_owned(guard)
	invoke_stored(owner, .keyboard_layout, CallbackArgs{}, false)
}

pub fn on_screen_parameters_change(owner &Platform) { defer_callback(owner, .displays_changed) }

pub fn system_sleep(owner &Platform) { defer_callback(owner, .system_sleep) }

pub fn system_wake(owner &Platform) { defer_callback(owner, .system_wake) }

fn defer_callback(owner &Platform, kind CallbackKind) {
	// The next main-queue turn avoids reentrant application-state borrows.
	owner.get().host.detach(schedule(owner.downgrade(), JobData{ kind: .callback, callback_kind: kind }, &owner.get().host, .main_queue, []Sender{}))
}

pub fn open_urls(owner &Platform, urls &[]NativeUrl) {
	mut strings := []string{}
	for i := 0; i < urls.len; i++ {
		if urls[i].absolute.len == 0 { continue }
		if utf8.validate_str(urls[i].absolute[0]) {
			strings << urls[i].absolute[0].clone()
		} else {
			owner.get().host.log_message('error converting path to string: invalid UTF-8')
		}
	}
	invoke_stored(owner, .open_urls, CallbackArgs{ urls: strings }, false)
}

pub fn handle_menu_item(owner &Platform, tag ?i64) { invoke_menu(owner, .menu_command, tag) }

pub fn validate_menu_item(owner &Platform, tag ?i64) bool {
	return invoke_menu(owner, .validate_menu_command, tag)
}

fn invoke_menu(owner &Platform, kind CallbackKind, tag ?i64) bool {
	mut callbacks := take_callbacks(owner, kind)
	if callbacks.len == 0 { return false }
	callback := take_callback(mut callbacks)
	index := tag or { i64(0) }
	mut actions := []Action{}
	guard := owner.get().borrow_mut()
	if index >= 0 && u64(index) < u64(guard.data.menu_actions.len) {
		actions << guard.data.menu_actions[int(index)].clone()
	}
	drop_owned(guard)
	mut result := false
	if actions.len > 0 {
		args := CallbackArgs{ actions: actions }
		result = callback.invoke(&callback.native, owner, &args)
		drop_owned(args)
	} else {
		drop_owned(actions)
	}
	restore_callback(owner, kind, callback)
	return result
}

pub fn menu_will_open(owner &Platform) {
	invoke_stored(owner, .will_open_menu, CallbackArgs{}, false)
}

pub fn handle_dock_menu(view &'a PlatformView) ?&'a arc.Arc[macosplatform.Resource] {
	if view.guard.data.dock_menu.len == 0 { return none }
	return &view.guard.data.dock_menu[0]
}

pub fn on_displays_changed(owner &Platform, callback Callback) {
	install_callback(owner, .displays_changed, callback)
}

pub fn on_open_urls(owner &Platform, callback Callback) {
	install_callback(owner, .open_urls, callback)
}

pub fn on_quit(owner &Platform, callback Callback) { install_callback(owner, .quit, callback) }

pub fn on_reopen(owner &Platform, callback Callback) { install_callback(owner, .reopen, callback) }

pub fn on_keyboard_layout_change(owner &Platform, callback Callback) {
	install_callback(owner, .keyboard_layout, callback)
}

pub fn on_app_menu_action(owner &Platform, callback Callback) {
	install_callback(owner, .menu_command, callback)
}

pub fn on_will_open_app_menu(owner &Platform, callback Callback) {
	install_callback(owner, .will_open_menu, callback)
}

pub fn on_validate_app_menu_command(owner &Platform, callback Callback) {
	install_callback(owner, .validate_menu_command, callback)
}

pub fn on_system_sleep(owner &Platform, callback Callback) {
	install_callback(owner, .system_sleep, callback)
	ensure_system_power_observers(owner)
}

pub fn on_system_wake(owner &Platform, callback Callback) {
	install_callback(owner, .system_wake, callback)
	ensure_system_power_observers(owner)
}

pub fn on_thermal_state_change(owner &Platform, callback Callback) {
	observer := owner.get().host.object(NativeCall{ op: .observe_thermal, objects: [foreground_executor(owner)], callbacks: [callback], platforms: [platform_object(owner)] })
	mut old := []arc.Arc[macosplatform.Resource]{}
	mut guard := owner.get().borrow_mut()
	for guard.data.thermal_observer.len > 0 { old << guard.data.thermal_observer.pop() }
	guard.data.thermal_observer << observer
	drop_owned(guard)
	drop_owned(old)
}

pub fn on_power_mode_change(owner &Platform, callback Callback) {
	observer := owner.get().host.object(NativeCall{ op: .observe_power, objects: [foreground_executor(owner)], callbacks: [callback], platforms: [platform_object(owner)] })
	mut old := []arc.Arc[macosplatform.Resource]{}
	mut guard := owner.get().borrow_mut()
	for guard.data.power_observer.len > 0 { old << guard.data.power_observer.pop() }
	guard.data.power_observer << observer
	drop_owned(guard)
	drop_owned(old)
}
