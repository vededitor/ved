// SPDX-License-Identifier: Apache-2.0
module macosplatform

import encoding.utf8
import sync.arc

pub fn primary_display(owner &Platform) ?arc.Arc[macosplatform.Resource] {
	return owner.get().host.object(NativeCall{ op: .primary_display })
}

pub fn displays(owner &Platform) []arc.Arc[macosplatform.Resource] {
	return owner.get().host.optional_object(NativeCall{ op: .all_displays })
}

pub fn is_screen_capture_supported(owner &Platform) bool {
	return owner.get().host.screen_capture && os_version(&owner.get().host).at_least(12, 3, 0)
}

pub fn screen_capture_sources(owner &Platform) Receiver {
	return owner.get().host.capture_sources()
}

pub fn active_window(owner &Platform) ?u64 {
	reply := owner.get().host.native(NativeCall{ op: .active_window })
	defer { drop_owned(reply) }
	if reply.get().window_handles.len == 0 { return none }
	return reply.get().window_handles[0]
}

// Returns windows ordered front-to-back; the active window is first.
pub fn window_stack(owner &Platform) ?[]u64 {
	reply := owner.get().host.native(NativeCall{ op: .ordered_windows })
	defer { drop_owned(reply) }
	return reply.get().window_handles.clone()
}

pub fn open_window(owner &Platform, handle u64, options WindowParams) !arc.Arc[macosplatform.Resource] {
	// Reject native anchored popups so callers can fall back to GPUI popovers.
	if options.kind == .anchored_popup {
		drop_owned(options)
		return error('PopupNotSupportedError')
	}
	guard := owner.get().borrow_mut()
	cursor := guard.data.cursor_visible.clone()
	objects := [guard.data.foreground.clone(), guard.data.background.clone(),
		guard.data.renderer.clone()]
	drop_owned(guard)
	reply := owner.get().host.native_result(NativeCall{ op: .open_window, number: i64(handle), window_params: options, objects: objects, cursor: [cursor] })!
	defer { drop_owned(reply) }
	if reply.get().objects.len == 0 { return error('MacWindow::open adapter returned no window') }
	return reply.get().objects[0].clone()
}

pub fn window_appearance(owner &Platform) WindowAppearance {
	native := owner.get().host.optional_object(NativeCall{ op: .effective_appearance, objects: [application(owner)] })
	reply := owner.get().host.native(NativeCall{ op: .native_appearance, objects: native })
	value := reply.get().appearance
	drop_owned(reply)
	return value
}

pub fn set_window_appearance(owner &Platform, appearance ?WindowAppearance) {
	mut objects := [application(owner)]
	if value := appearance {
		name := match value {
			.light { 'NSAppearanceNameAqua' }
			.dark { 'NSAppearanceNameDarkAqua' }
			.vibrant_light { 'NSAppearanceNameVibrantLight' }
			.vibrant_dark { 'NSAppearanceNameVibrantDark' }
		}
		native := owner.get().host.optional_object(NativeCall{ op: .appearance_named, texts: [name] })
		for i := 0; i < native.len; i++ { objects << native[i].clone() }
		drop_owned(native)
	}
	// With no native appearance, nil clears the app override and follows the
	// system-wide light/dark setting again.
	owner.get().host.perform(NativeCall{ op: .set_appearance, objects: objects })
}

pub fn open_url(owner &Platform, url &string) {
	native := owner.get().host.optional_object(NativeCall{ op: .url_with_string, texts: [url.clone()] })
	if native.len == 0 {
		drop_owned(native)
		owner.get().host.log_message('Failed to create NSURL from string: ${url}')
		return
	}
	owner.get().host.perform(NativeCall{ op: .open_url, objects: native })
}

pub fn thermal_state(owner &Platform) ThermalState {
	reply := owner.get().host.native(NativeCall{ op: .thermal_state })
	value := reply.get().thermal
	drop_owned(reply)
	return value
}

pub fn power_mode(owner &Platform) PowerMode {
	reply := owner.get().host.native(NativeCall{ op: .power_mode })
	value := reply.get().power
	drop_owned(reply)
	return value
}

pub fn prevent_idle_sleep(owner &Platform, reason &string) Task {
	activity := owner.get().host.object(NativeCall{
		op:    .begin_activity
		texts: [
			reason.clone(),
			'NSActivityOptions::UserInitiated',
		]
	})
	return ready_task(TaskResult{ done: true, objects: [activity] })
}

fn window_number(host &Host, windows &[]arc.Arc[macosplatform.Resource]) ?i64 {
	if windows.len == 0 { return none }
	return host.number(NativeCall{ op: .window_number, objects: [windows[0].clone()] })
}

pub fn debug_state(owner &Platform) DebugSnapshot {
	host := owner.get().host
	app := application(owner)
	key := host.optional_object(NativeCall{ op: .key_window, objects: [app.clone()] })
	main := host.optional_object(NativeCall{ op: .main_window, objects: [app.clone()] })
	key_number := window_number(&host, &key)
	main_number := window_number(&host, &main)
	drop_owned(key)
	drop_owned(main)
	current := host.object(NativeCall{ op: .current_cursor })
	mut style := ?CursorStyle(none)
	// Map native pointer identity back to a GPUI style, or None for another
	// AppKit cursor. Native cursor calls remain on the main-thread host.
	for candidate in [CursorStyle.arrow, .ibeam, .crosshair, .closed_hand, .open_hand, .pointing_hand,
		.resize_left, .resize_right, .resize_left_right, .resize_up, .resize_down, .resize_up_down,
		.resize_up_left_down_right, .resize_up_right_down_left, .resize_column, .resize_row,
		.ibeam_cursor_for_vertical_layout, .operation_not_allowed, .drag_link, .drag_copy,
		.contextual_menu] {
		native := host.object(NativeCall{ op: .native_cursor, style: candidate })
		matches := native.get().id == current.get().id
		drop_owned(native)
		if matches {
			style = candidate
			break
		}
	}
	drop_owned(current)
	result := DebugSnapshot{ current_cursor_style: style, app_is_active: host.flag(NativeCall{ op: .app_active, objects: [app.clone()] }), app_is_hidden: host.flag(NativeCall{ op: .app_hidden, objects: [app.clone()] }), app_occlusion_state_visible: host.flag(NativeCall{ op: .app_occlusion_visible, objects: [app.clone()] }), key_window_number: key_number, main_window_number: main_number, low_power_mode: host.flag(NativeCall{ op: .low_power_mode }) }
	drop_owned(app)
	return result
}

// The source returns serde_json::Value. The typed snapshot is also available to
// native callers; this encoder preserves that macro's keys, nulls and enum names.
pub fn (snapshot DebugSnapshot) json() string {
	mut cursor := 'null'
	if style := snapshot.current_cursor_style {
		name := match style {
			.arrow { 'Arrow' }
			.ibeam { 'IBeam' }
			.crosshair { 'Crosshair' }
			.closed_hand { 'ClosedHand' }
			.open_hand { 'OpenHand' }
			.pointing_hand { 'PointingHand' }
			.resize_left { 'ResizeLeft' }
			.resize_right { 'ResizeRight' }
			.resize_left_right { 'ResizeLeftRight' }
			.resize_up { 'ResizeUp' }
			.resize_down { 'ResizeDown' }
			.resize_up_down { 'ResizeUpDown' }
			.resize_up_left_down_right { 'ResizeUpLeftDownRight' }
			.resize_up_right_down_left { 'ResizeUpRightDownLeft' }
			.resize_column { 'ResizeColumn' }
			.resize_row { 'ResizeRow' }
			.ibeam_cursor_for_vertical_layout { 'IBeamCursorForVerticalLayout' }
			.operation_not_allowed { 'OperationNotAllowed' }
			.drag_link { 'DragLink' }
			.drag_copy { 'DragCopy' }
			.contextual_menu { 'ContextualMenu' }
		}
		cursor = '"${name}"'
	}
	mut key := 'null'
	if number := snapshot.key_window_number { key = number.str() }
	mut main := 'null'
	if number := snapshot.main_window_number { main = number.str() }
	return '{"current_cursor_style":${cursor},"app_is_active":${snapshot.app_is_active},"app_is_hidden":${snapshot.app_is_hidden},"app_occlusion_state_visible":${snapshot.app_occlusion_state_visible},"key_window_number":${key},"main_window_number":${main},"low_power_mode":${snapshot.low_power_mode}}'
}

pub fn show_system_notification(owner &Platform, notification Notification) {
	task := send_notification(owner, NotificationCommand{ kind: .show, notification: notification })
	owner.get().host.detach(task)
}

pub fn dismiss_system_notification(owner &Platform, tag &string) Task {
	return send_notification(owner, NotificationCommand{ kind: .dismiss, tag: tag.clone() })
}

fn send_notification(owner &Platform, command NotificationCommand) Task {
	guard := owner.get().borrow_mut()
	request := NotificationRequest{ state: guard.data.notifications.clone(), foreground: guard.data.foreground.clone(), background: guard.data.background.clone(), command: command }
	drop_owned(guard)
	return owner.get().host.notification_send(request)
}

pub fn on_system_notification_response(owner &Platform, callback Callback) {
	guard := owner.get().borrow_mut()
	objects := [guard.data.notifications.clone(), guard.data.foreground.clone()]
	drop_owned(guard)
	owner.get().host.perform(NativeCall{ op: .notification_on_response, objects: objects, callbacks: [callback], platforms: [platform_object(owner)] })
}

pub fn app_path(owner &Platform) !string {
	bundle := owner.get().host.optional_object(NativeCall{ op: .main_bundle })
	if bundle.len == 0 {
		drop_owned(bundle)
		return error('app is not running inside a bundle')
	}
	reply := owner.get().host.native(NativeCall{ op: .bundle_path, objects: bundle })
	defer { drop_owned(reply) }
	if reply.get().texts.len == 0 { panic('bundlePath is nil') }
	return path_from_objc(&reply.get().texts[0])
}

pub fn path_from_objc(bytes &string) string {
	assert utf8.validate_str(*bytes), 'native path is not UTF-8'
	return bytes.clone()
}

pub fn path_for_auxiliary_executable(owner &Platform, name &string) !string {
	bundle := owner.get().host.optional_object(NativeCall{ op: .main_bundle })
	if bundle.len == 0 {
		drop_owned(bundle)
		return error('app is not running inside a bundle')
	}
	reply := owner.get().host.native(NativeCall{ op: .auxiliary_executable, objects: bundle, texts: [name.clone()] })
	defer { drop_owned(reply) }
	if reply.get().urls.len == 0 { return error('resource not found') }
	return ns_url_to_path(&reply.get().urls[0])
}

pub fn ns_url_to_path(url &NativeUrl) !string {
	if url.file_system_representation.len == 0 {
		mut absolute := ''
		if url.absolute.len > 0 { absolute = lossy_utf8(&url.absolute[0]) }
		return error('url is not a file path: ${absolute}')
	}
	return url.file_system_representation[0].clone()
}

pub fn add_recent_document(owner &Platform, path &string) {
	if utf8.validate_str(*path) {
		owner.get().host.perform(NativeCall{ op: .recent_document, texts: [path.clone()] })
	}
}

/// Match cursor style to one of macOS's NSCursor styles.
pub fn set_cursor_style(owner &Platform, style CursorStyle) {
	owner.get().host.perform(NativeCall{ op: .set_cursor_style, style: style })
}

pub fn hide_cursor_until_mouse_moves(owner &Platform) {
	guard := owner.get().borrow_mut()
	cursor := guard.data.cursor_visible.clone()
	drop_owned(guard)
	visible := cursor.swap(false)
	drop_owned(cursor)
	if visible { owner.get().host.perform(NativeCall{ op: .hide_cursor, flag: true }) }
}

pub fn is_cursor_visible(owner &Platform) bool {
	guard := owner.get().borrow_mut()
	visible := guard.data.cursor_visible.load()
	drop_owned(guard)
	return visible
}

pub fn should_auto_hide_scrollbars(owner &Platform) bool {
	return owner.get().host.flag(NativeCall{ op: .overlay_scrollbars })
}

pub fn read_from_clipboard(owner &Platform) ?ClipboardItem { return read_pasteboard(owner, false) }

pub fn read_from_find_pasteboard(owner &Platform) ?ClipboardItem {
	return read_pasteboard(owner, true)
}

fn read_pasteboard(owner &Platform, find bool) ?ClipboardItem {
	guard := owner.get().borrow_mut()
	boards := if find {
		clone_objects(&guard.data.find_pasteboard)
	} else {
		clone_objects(&guard.data.general_pasteboard)
	}
	drop_owned(guard)
	if boards.len == 0 {
		drop_owned(boards)
		return none
	}
	reply := owner.get().host.native(NativeCall{ op: .pasteboard_read, objects: boards })
	defer { drop_owned(reply) }
	if reply.get().clipboard.len == 0 { return none }
	return reply.get().clipboard[0].clone()
}

pub fn write_to_clipboard(owner &Platform, item ClipboardItem) {
	write_pasteboard(owner, false, item)
}

pub fn write_to_find_pasteboard(owner &Platform, item ClipboardItem) {
	write_pasteboard(owner, true, item)
}

fn write_pasteboard(owner &Platform, find bool, item ClipboardItem) {
	guard := owner.get().borrow_mut()
	boards := if find {
		clone_objects(&guard.data.find_pasteboard)
	} else {
		clone_objects(&guard.data.general_pasteboard)
	}
	drop_owned(guard)
	if boards.len == 0 {
		drop_owned(boards)
		drop_owned(item)
		return
	}
	owner.get().host.perform(NativeCall{ op: .pasteboard_write, objects: boards, clipboard: item })
}
