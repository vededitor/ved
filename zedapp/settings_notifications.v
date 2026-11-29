// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// zed.rs:1928. A local-settings error is already surfaced by its project. A
// parse failure suppresses a new migration error, but does not erase an older
// migration notification; success/not-needed is the branch that dismisses it.
pub fn notify_settings_errors(result SettingsParseResult, is_user bool, mut cx AppContext) {
	if result.parse_status == .failed {
		settings_type := if is_user { 'user' } else { 'global' }
		cx.errors << 'Failed to load ${settings_type} settings: ${result.error}'
	}
	if result.parse_status == .unchanged { return }
	parse_id := 'failed-to-parse-settings-${is_user}'
	mut showed_parse_error := false
	if result.parse_status == .failed {
		if !result.error_is_local_settings {
			show_settings_notification(SettingsNotification{
				id:              parse_id
				message:         'Invalid user settings file\n${result.error}'
				primary_message: 'Open Settings File'
				primary_icon:    'Settings'
				primary_action:  NotificationAction{ action: 'zed::OpenSettingsFile' }
			}, mut cx)
			showed_parse_error = true
		}
	} else {
		dismiss_settings_notification(parse_id, mut cx)
	}
	migration_id := 'failed-to-migrate-settings-${is_user}'
	match result.migration_status {
		.succeeded, .not_needed { dismiss_settings_notification(migration_id, mut cx) }
		.failed {
			if !showed_parse_error {
				show_settings_notification(SettingsNotification{
					id:              migration_id
					message:         'Failed to migrate settings\n${result.migration_error}'
					primary_message: 'Open Settings File'
					primary_icon:    'Settings'
					primary_action:  NotificationAction{ action: 'zed::OpenSettingsFile' }
				}, mut cx)
			}
		}
	}
}

pub fn init_global_config_error_notifications(mut cx AppContext) {
	cx.settings_runtime.global_config_observer_registered = true
	cx.emit(HostRequest{ operation: 'settings.observe_new_observer' })
}

pub fn on_global_settings_observer_created(observer_id u64, mut cx AppContext) {
	if !cx.settings_runtime.global_config_observer_registered { return }
	cx.settings_runtime.global_config_observers[observer_id] = true
	cx.emit(HostRequest{ operation: 'settings.subscribe_observer', subject_id: observer_id })
}

pub fn on_global_config_event(observer_id u64, event GlobalConfigEvent, mut cx AppContext) {
	if observer_id !in cx.settings_runtime.global_config_observers { return }
	if event.kind == .other { return }
	file_kind := if event.kind == .tasks_updated { 'tasks' } else { 'debug scenarios' }
	action := if event.kind == .tasks_updated { 'zed::OpenTasks' } else { 'zed::OpenDebugTasks' }
	id := 'invalid-global-${file_kind}-file'
	if message := event.error {
		show_settings_notification(SettingsNotification{
			id:              id
			message:         'Invalid global ${file_kind} file\n${message}'
			primary_message: 'Open File'
			primary_icon:    'Settings'
			primary_action:  NotificationAction{ action: action }
		}, mut cx)
	} else {
		dismiss_settings_notification(id, mut cx)
	}
}

pub fn CursorHideModeSetting.from_settings(content &SettingsContent) CursorHideModeSetting {
	mode := content.hide_mouse or { HideMouseMode.on_typing_and_action }
	return CursorHideModeSetting{ value: mode }
}

pub fn init_cursor_hide_mode(mut cx AppContext) {
	apply_cursor_hide_mode(mut cx)
	cx.settings_runtime.cursor_observer_registered = true
	cx.emit(HostRequest{ operation: 'settings.observe_store', text: 'cursor_hide_mode' })
}

fn apply_cursor_hide_mode(mut cx AppContext) {
	setting := CursorHideModeSetting.from_settings(&SettingsContent{ hide_mouse: cx.settings.hide_mouse })
	cx.emit(HostRequest{ operation: 'app.set_cursor_hide_mode', text: setting.value.str() })
}

pub fn init_app_appearance(mut cx AppContext) {
	apply_app_appearance(mut cx)
	cx.settings_runtime.appearance_observer_registered = true
	cx.emit(HostRequest{ operation: 'settings.observe_store', text: 'app_appearance' })
}

fn apply_app_appearance(mut cx AppContext) {
	// System follows the OS without an override; static and forced themes
	// use the currently loaded theme's appearance, not the system appearance.
	mut clear_override := false
	if mode := cx.settings.theme.mode { clear_override = mode == 'system' }
	cx.emit(HostRequest{
		operation: 'app.set_window_appearance'
		text:      if clear_override { '' } else { cx.settings.active_theme_appearance.clone() }
		flags:     {
			'override': !clear_override
		}
	})
}

pub fn ReduceMotionSetting.from_settings(content &SettingsContent) ReduceMotionSetting {
	return ReduceMotionSetting{ value: content.reduce_motion or { ReduceMotionMode.off } }
}

pub fn init_reduce_motion(mut cx AppContext) {
	apply_reduce_motion(mut cx)
	cx.settings_runtime.motion_observer_registered = true
	cx.emit(HostRequest{ operation: 'settings.observe_store', text: 'reduce_motion' })
}

fn apply_reduce_motion(mut cx AppContext) {
	setting := ReduceMotionSetting.from_settings(&SettingsContent{ reduce_motion: cx.settings.reduce_motion })
	cx.emit(HostRequest{
		operation: 'app.set_reduce_motion'
		flags:     {
			'enabled': setting.value == .on
		}
	})
}

pub fn watch_user_agents_md(fs_id u64, mut cx AppContext) u64 {
	watcher_id := cx.alloc_id()
	cx.settings_runtime.user_agents_watchers << watcher_id
	cx.emit(HostRequest{ operation: 'agent_settings.init_user_agents_md', subject_id: watcher_id, fs_id: fs_id })
	return watcher_id
}

pub fn on_user_agents_md_changed(watcher_id u64, state UserAgentsMdState, mut cx AppContext) {
	if watcher_id !in cx.settings_runtime.user_agents_watchers { return }
	// Rust NotificationId::unique<T> is unique to the local type, not a new
	// identity for every read callback or watcher registration.
	id := 'type:UserAgentsMdParseError'
	match state.kind {
		.loaded, .empty { dismiss_settings_notification(id, mut cx) }
		.error {
			path := (cx.paths['agents_file'] or { cx.settings_runtime.agents_file_path.clone() }).clone()
			cx.errors << 'Failed to load user AGENTS.md from ${path}: ${state.text}'
			show_settings_notification(SettingsNotification{ id: id, message: 'Failed to load ${path}\n${state.text}' }, mut cx)
		}
	}
}

pub fn watch_settings_files(fs_id u64, mut cx AppContext) u64 {
	cx.settings_runtime.migration_notification_present = true
	cx.emit(HostRequest{ operation: 'migration.install_notification' })
	watcher_id := cx.alloc_id()
	cx.settings_runtime.settings_watchers << watcher_id
	cx.emit(HostRequest{ operation: 'settings.watch_files', subject_id: watcher_id, fs_id: fs_id })
	return watcher_id
}

pub fn on_settings_file_changed(watcher_id u64, settings_file string, result SettingsParseResult, mut cx AppContext) {
	if watcher_id !in cx.settings_runtime.settings_watchers { return }
	is_user := settings_file == 'user'
	migrating_in_memory := result.migration_status == .succeeded
	notify_settings_errors(result, is_user, mut cx)
	emit_migration_changed('settings', migrating_in_memory, mut cx)
}

fn emit_migration_changed(kind string, migrating bool, mut cx AppContext) {
	if !cx.settings_runtime.migration_notification_present { return }
	cx.emit(HostRequest{
		operation: 'migration.content_changed'
		text:      kind
		flags:     {
			'migrating_in_memory': migrating
		}
	})
}

pub fn show_keymap_file_json_error(notification_id string, message string, mut cx AppContext) {
	show_settings_notification(SettingsNotification{
		id:              notification_id
		message:         'JSON parse error in keymap file. Bindings not reloaded.\n\n${message}'
		primary_message: 'Open Keymap File'
		primary_icon:    'Settings'
		primary_action:  NotificationAction{ action: 'zed::OpenKeymapFile' }
	}, mut cx)
}

pub fn show_keymap_file_load_error(notification_id string, message string, mut cx AppContext) {
	show_markdown_app_notification(notification_id, message, 'Open Keymap File', NotificationAction{ action: 'zed::OpenKeymapFile' }, mut cx)
}

pub fn show_markdown_app_notification(notification_id string, message string, primary_button_message string, primary_button_on_click NotificationAction, mut cx AppContext) {
	// Owned render data replaces the nested GPUI builder and shared callback.
	// The Markdown parser/renderer is external; source styling remains explicit.
	show_settings_notification(SettingsNotification{
		id:                notification_id
		message:           message
		markdown:          true
		primary_message:   primary_button_message
		primary_icon:      'Settings'
		primary_action:    primary_button_on_click
		image_cache_id:    'notification-cache'
		retain_all_images: true
		markdown_font:     'editor'
		text_style:        'ui'
	}, mut cx)
}

fn show_settings_notification(notification SettingsNotification, mut cx AppContext) {
	cx.settings_runtime.notifications[notification.id] = notification.clone()
	cx.emit(HostRequest{
		operation: 'notification.show'
		text:      notification.message.clone()
		data:      {
			'id':              notification.id.clone()
			'primary_message': notification.primary_message.clone()
			'primary_icon':    notification.primary_icon.clone()
			'primary_action':  notification.primary_action.action.clone()
			'image_cache':     notification.image_cache_id.clone()
			'markdown_font':   notification.markdown_font.clone()
			'text_style':      notification.text_style.clone()
		}
		flags:     {
			'markdown':          notification.markdown
			'retain_all_images': notification.retain_all_images
			'dismiss_on_click':  notification.primary_action.dismiss
		}
	})
}

fn dismiss_settings_notification(id string, mut cx AppContext) {
	cx.settings_runtime.notifications.delete(id)
	cx.emit(HostRequest{ operation: 'notification.dismiss', text: id })
}

pub fn activate_settings_notification(id string, window_id u64, mut cx AppContext) {
	notification := (cx.settings_runtime.notifications[id] or { return }).clone()
	if notification.primary_message.len == 0 { return }
	if notification.primary_action.action.len > 0 {
		cx.emit(HostRequest{ operation: 'window.dispatch_action', window_id: window_id, text: notification.primary_action.action.clone() })
	}
	if notification.primary_action.dismiss { dismiss_settings_notification(id, mut cx) }
}

pub fn on_app_settings_changed(mut cx AppContext) {
	if cx.settings_runtime.cursor_observer_registered { apply_cursor_hide_mode(mut cx) }
	if cx.settings_runtime.appearance_observer_registered { apply_app_appearance(mut cx) }
	if cx.settings_runtime.motion_observer_registered { apply_reduce_motion(mut cx) }
	on_keymap_settings_changed(mut cx)
	on_workspace_settings_changed(mut cx)
}
