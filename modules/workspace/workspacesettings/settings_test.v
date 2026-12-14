// vtest vflags: -ownership
module workspacesettings

import modules.settings.workspacecontent as content
import time

fn resolved_content() SettingsContent {
	return resolved_with_focus(content.FocusFollowsMouse{})
}

fn resolved_with_focus(focus content.FocusFollowsMouse) SettingsContent {
	return SettingsContent{
		workspace: content.WorkspaceSettingsContent{
			active_pane_modifiers: content.ActivePaneModifiers{border_size: content.PixelSetting{value: 2}, inactive_opacity: content.InactiveOpacity{value: 0.6}}
			bottom_dock_layout: .full
			pane_split_direction_horizontal: .up
			pane_split_direction_vertical: .left
			centered_layout: content.CenteredLayoutSettings{}
			confirm_quit: true
			show_call_status_icon: true
			autosave: content.AutosaveSetting{kind: .after_delay, milliseconds: 500}
			restore_on_startup: .last_session
			cli_default_open_behavior: .new_window
			default_open_behavior: .existing_window
			restore_on_file_reopen: true
			reveal_if_open: true
			drop_target_size: f32(0.3)
			use_system_path_prompts: false
			use_system_prompts: false
			accessible_mode: true
			command_aliases: {'Save': content.new_command_alias('SaveAll'.to_owned())}
			max_tabs: content.nonzero_usize(4) or { panic(err) }
			when_closing_with_no_tabs: .keep_window_open
			on_new_window: .readme
			on_last_window_closed: .quit_app
			text_rendering_mode: .grayscale
			use_display_p3: true
			resize_all_panels_in_dock: [content.DockPosition.left, .bottom]
			close_on_file_delete: true
			close_panel_on_toggle: true
			window_title_format: 'name'.to_owned()
			window_title_separator: ':'.to_owned()
			use_system_window_tabs: true
			fullscreen_mode: .simple
			zoomed_padding: true
			window_decorations: .server
			focus_follows_mouse: focus
		}
		tab_bar: content.TabBarSettingsContent{show: true, show_nav_history_buttons: false, show_tab_bar_buttons: true, show_pinned_tabs_in_separate_row: true}
		status_bar: content.StatusBarSettingsContent{show: true, show_active_file: true, active_language_button: true, cursor_position_button: false, line_endings_button: true, active_encoding_button: .non_utf8, pending_keystrokes_indicator: true}
	}
}

fn test_resolved_settings_copy_all_fields_and_retain_source_owners() {
	source := resolved_content()
	settings := from_settings(&source)
	assert settings.active_pane_modifiers.border_size or { 0 } == 2
	assert settings.bottom_dock_layout == .full
	assert settings.window_title_format == 'name' && settings.window_title_separator == ':'
	assert settings.focus_follows_mouse.debounce_ms == 250
	assert settings.focus_follows_mouse.debounce == 250 * time.millisecond
	assert !settings.focus_follows_mouse.enabled
	assert settings.command_aliases['Save'].value == 'SaveAll'
	assert source.workspace.command_aliases['Save'].value == 'SaveAll'
	assert (settings.max_tabs or { panic('missing') }).get() == 4
	assert settings.resize_all_panels_in_dock == [.left, .bottom]
	assert settings.fullscreen_mode == .simple && settings.window_decorations == .server
	assert tab_bar_from_settings(&source).show_pinned_tabs_in_separate_row
	assert status_bar_from_settings(&source).active_encoding_button == .non_utf8
}

fn record_accessible(value bool, mut app Ui2App) { app.observed_values << value }
fn subscribe_then_drop(mut app Ui2App) { token := observe_accessible_mode(mut app, record_accessible); assert token.observer.strong_count() == 1 }
fn test_accessible_observation_only_changes_and_subscription_lifetime() {
	mut app := Ui2App{}
	kept := observe_accessible_mode(mut app, record_accessible)
	subscribe_then_drop(mut app)
	app.settings_changed()
	assert app.observed_values.len == 0
	app.settings = WorkspaceSettings{accessible_mode: true}
	app.settings_changed()
	app.settings_changed()
	app.settings = WorkspaceSettings{accessible_mode: false}
	app.settings_changed()
	assert app.observed_values == [true, false]
	assert kept.observer.strong_count() == 1
	assert closing_last_window_quits_app_on_platform(&app, false)
	assert !closing_last_window_quits_app_on_platform(&app, true)
}

fn test_workspacecontent_alias_json_refactor_roundtrip_and_errors() {
	source := '{"command_aliases":{"Save":"SaveAll","Other":"target"}}'.to_owned()
	decoded := content.workspace_settings_content_from_json(&source) or { panic(err) }
	assert decoded.command_aliases['Save'].value == 'SaveAll'
	serialized := decoded.to_json()
	roundtrip := content.workspace_settings_content_from_json(&serialized) or { panic(err) }
	assert roundtrip.command_aliases['Other'].value == 'target'
	assert decoded.command_aliases['Other'].value == 'target'
	assert source.contains('SaveAll')
	invalid := '{"command_aliases":false}'
	content.workspace_settings_content_from_json(&invalid) or { return }
	assert false
}

fn test_focus_debounce_preserves_zero_and_handles_timer_limits() {
	limit := u64(time.infinite.milliseconds())
	for delay in [u64(0), 42, limit, limit + 1, max_u64] {
		source := resolved_with_focus(content.FocusFollowsMouse{enabled: true, debounce_ms: delay})
		settings := from_settings(&source)
		focus := settings.focus_follows_mouse
		assert focus.enabled
		assert focus.debounce_ms == delay
		if delay <= limit {
			assert focus.debounce == time.Duration(delay) * time.millisecond
		} else {
			assert focus.debounce == time.infinite
		}
	}
}

fn turn_off_accessible(value bool, mut app Ui2App) {
	app.observed_values << value
	if value {
		app.settings = WorkspaceSettings{accessible_mode: false}
		app.settings_changed()
	}
}

fn test_nested_accessible_change_updates_last_value_before_callback() {
	mut app := Ui2App{}
	token := observe_accessible_mode(mut app, turn_off_accessible)
	app.settings = WorkspaceSettings{accessible_mode: true}
	app.settings_changed()
	app.settings_changed()
	assert app.observed_values == [true, false]
	assert token.observer.strong_count() == 1
}
