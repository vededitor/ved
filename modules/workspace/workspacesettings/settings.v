// SPDX-License-Identifier: GPL-3.0-or-later
module workspacesettings

import time
import sync.arc
import modules.settings.workspacecontent as content

pub struct WorkspaceSettings implements IClone {
pub:
	active_pane_modifiers ActivePanelModifiers
	bottom_dock_layout content.BottomDockLayout
	pane_split_direction_horizontal content.PaneSplitDirectionHorizontal
	pane_split_direction_vertical content.PaneSplitDirectionVertical
	centered_layout content.CenteredLayoutSettings
	confirm_quit bool
	show_call_status_icon bool
	autosave content.AutosaveSetting
	restore_on_startup content.RestoreOnStartupBehavior
	cli_default_open_behavior content.CliDefaultOpenBehavior
	default_open_behavior content.DefaultOpenBehavior
	restore_on_file_reopen bool
	reveal_if_open bool
	drop_target_size f32
	use_system_path_prompts bool
	use_system_prompts bool
	accessible_mode bool
	command_aliases map[string]content.CommandAliasTarget
	max_tabs ?content.NonZeroUsize
	when_closing_with_no_tabs content.CloseWindowWhenNoItems
	on_new_window content.OnNewWindow
	on_last_window_closed content.OnLastWindowClosed
	text_rendering_mode content.TextRenderingMode
	use_display_p3 bool
	resize_all_panels_in_dock []content.DockPosition
	close_on_file_delete bool
	close_panel_on_toggle bool
	window_title_format string
	window_title_separator string
	use_system_window_tabs bool
	fullscreen_mode content.FullscreenMode
	zoomed_padding bool
	window_decorations content.WindowDecorations
	focus_follows_mouse FocusFollowsMouse
}

pub struct FocusFollowsMouse {
pub:
	enabled bool
	// Preserve the full settings value even when the timer cannot represent it.
	debounce_ms u64
	debounce time.Duration
}

fn focus_from_settings(focus content.FocusFollowsMouse) FocusFollowsMouse {
	delay := focus.debounce_ms or { u64(250) }
	return FocusFollowsMouse{
		enabled: focus.enabled or { false }
		debounce_ms: delay
		debounce: if delay > u64(time.infinite.milliseconds()) {
			time.infinite
		} else {
			time.Duration(delay) * time.millisecond
		}
	}
}

pub struct ActivePanelModifiers {
pub:
	border_size ?f32
	inactive_opacity ?content.InactiveOpacity
}

pub struct TabBarSettings {
pub:
	show bool
	show_nav_history_buttons bool
	show_tab_bar_buttons bool
	show_pinned_tabs_in_separate_row bool
}

pub struct StatusBarSettings {
pub:
	show bool
	show_active_file bool
	active_language_button bool
	cursor_position_button bool
	line_endings_button bool
	active_encoding_button content.EncodingDisplayOptions
	pending_keystrokes_indicator bool
}

// Typed settings-store boundary. Existing workspacecontent types are reused.
pub struct SettingsContent {
pub:
	workspace content.WorkspaceSettingsContent
	tab_bar ?content.TabBarSettingsContent
	status_bar ?content.StatusBarSettingsContent
}

pub fn from_settings(settings &SettingsContent) WorkspaceSettings {
	workspace := &settings.workspace
	modifiers := workspace.active_pane_modifiers or { panic('active_pane_modifiers not resolved') }
	border := modifiers.border_size or { panic('border_size not resolved') }
	focus := workspace.focus_follows_mouse or { panic('focus_follows_mouse not resolved') }
	docks := workspace.resize_all_panels_in_dock or { panic('resize_all_panels_in_dock not resolved') }
	title := workspace.window_title_format or { panic('window_title_format not resolved') }
	separator := workspace.window_title_separator or { panic('window_title_separator not resolved') }
	return WorkspaceSettings{
		active_pane_modifiers: ActivePanelModifiers{
			border_size: border.value
			inactive_opacity: modifiers.inactive_opacity or { panic('inactive_opacity not resolved') }
		}
		bottom_dock_layout: workspace.bottom_dock_layout or { panic('bottom_dock_layout not resolved') }
		pane_split_direction_horizontal: workspace.pane_split_direction_horizontal or { panic('pane_split_direction_horizontal not resolved') }
		pane_split_direction_vertical: workspace.pane_split_direction_vertical or { panic('pane_split_direction_vertical not resolved') }
		centered_layout: workspace.centered_layout or { panic('centered_layout not resolved') }
		confirm_quit: workspace.confirm_quit or { panic('confirm_quit not resolved') }
		show_call_status_icon: workspace.show_call_status_icon or { panic('show_call_status_icon not resolved') }
		autosave: workspace.autosave or { panic('autosave not resolved') }
		restore_on_startup: workspace.restore_on_startup or { panic('restore_on_startup not resolved') }
		cli_default_open_behavior: workspace.cli_default_open_behavior or { panic('cli_default_open_behavior not resolved') }
		default_open_behavior: workspace.default_open_behavior or { panic('default_open_behavior not resolved') }
		restore_on_file_reopen: workspace.restore_on_file_reopen or { panic('restore_on_file_reopen not resolved') }
		reveal_if_open: workspace.reveal_if_open or { panic('reveal_if_open not resolved') }
		drop_target_size: workspace.drop_target_size or { panic('drop_target_size not resolved') }
		use_system_path_prompts: workspace.use_system_path_prompts or { panic('use_system_path_prompts not resolved') }
		use_system_prompts: workspace.use_system_prompts or { panic('use_system_prompts not resolved') }
		accessible_mode: workspace.accessible_mode or { panic('accessible_mode not resolved') }
		command_aliases: workspace.command_aliases.clone()
		max_tabs: workspace.max_tabs
		when_closing_with_no_tabs: workspace.when_closing_with_no_tabs or { panic('when_closing_with_no_tabs not resolved') }
		on_new_window: workspace.on_new_window or { panic('on_new_window not resolved') }
		on_last_window_closed: workspace.on_last_window_closed or { panic('on_last_window_closed not resolved') }
		text_rendering_mode: workspace.text_rendering_mode or { panic('text_rendering_mode not resolved') }
		use_display_p3: workspace.use_display_p3 or { panic('use_display_p3 not resolved') }
		resize_all_panels_in_dock: docks.clone()
		close_on_file_delete: workspace.close_on_file_delete or { panic('close_on_file_delete not resolved') }
		close_panel_on_toggle: workspace.close_panel_on_toggle or { panic('close_panel_on_toggle not resolved') }
		window_title_format: title.clone()
		window_title_separator: separator.clone()
		use_system_window_tabs: workspace.use_system_window_tabs or { panic('use_system_window_tabs not resolved') }
		fullscreen_mode: workspace.fullscreen_mode or { panic('fullscreen_mode not resolved') }
		zoomed_padding: workspace.zoomed_padding or { panic('zoomed_padding not resolved') }
		window_decorations: workspace.window_decorations or { panic('window_decorations not resolved') }
		focus_follows_mouse: focus_from_settings(focus)
	}
}

pub fn tab_bar_from_settings(settings &SettingsContent) TabBarSettings {
	tab_bar := settings.tab_bar or { panic('tab_bar not resolved') }
	return TabBarSettings{
		show: tab_bar.show or { panic('tab_bar.show not resolved') }
		show_nav_history_buttons: tab_bar.show_nav_history_buttons or { panic('show_nav_history_buttons not resolved') }
		show_tab_bar_buttons: tab_bar.show_tab_bar_buttons or { panic('show_tab_bar_buttons not resolved') }
		show_pinned_tabs_in_separate_row: tab_bar.show_pinned_tabs_in_separate_row or { panic('show_pinned_tabs_in_separate_row not resolved') }
	}
}

pub fn status_bar_from_settings(settings &SettingsContent) StatusBarSettings {
	status_bar := settings.status_bar or { panic('status_bar not resolved') }
	return StatusBarSettings{
		show: status_bar.show or { panic('status_bar.show not resolved') }
		show_active_file: status_bar.show_active_file or { panic('show_active_file not resolved') }
		active_language_button: status_bar.active_language_button or { panic('active_language_button not resolved') }
		cursor_position_button: status_bar.cursor_position_button or { panic('cursor_position_button not resolved') }
		line_endings_button: status_bar.line_endings_button or { panic('line_endings_button not resolved') }
		active_encoding_button: status_bar.active_encoding_button or { panic('active_encoding_button not resolved') }
		pending_keystrokes_indicator: status_bar.pending_keystrokes_indicator or { panic('pending_keystrokes_indicator not resolved') }
	}
}

// UI2 settings-store host: deliver settings_changed after replacing settings.
// Subscriptions hold the only strong owner of their callback; dropped tokens
// stop callbacks and the next notification removes expired weak observers.
pub struct Ui2App {
pub mut:
	settings WorkspaceSettings
	observed_values []bool
mut:
	observers []arc.Weak[AccessibleObserver]
}

pub interface AccessibleMode {
	accessible_mode() bool
}

pub fn (app &Ui2App) accessible_mode() bool { return app.settings.accessible_mode }

pub fn closing_last_window_quits_app(app &Ui2App) bool {
	$if macos { return app.settings.on_last_window_closed.is_quit_app() }
	return true
}

pub fn closing_last_window_quits_app_on_platform(app &Ui2App, is_macos bool) bool {
	return if is_macos { app.settings.on_last_window_closed.is_quit_app() } else { true }
}

pub type AccessibleCallback = fn (bool, mut Ui2App)

struct AccessibleObserver {
	last arc.Atomic[bool]
	callback AccessibleCallback = unsafe { nil }
}

pub struct Subscription {
	observer arc.Arc[AccessibleObserver]
}

pub fn observe_accessible_mode(mut app Ui2App, callback AccessibleCallback) Subscription {
	observer := arc.new(AccessibleObserver{
		last: arc.new_atomic(app.accessible_mode())
		callback: callback
	})
	app.observers << observer.downgrade()
	return Subscription{observer: observer}
}

pub fn (mut app Ui2App) settings_changed() {
 // Clone a weak token before calling user code, releasing the borrow of the
 // application's observer array. Each upgrade lives only through its callback.
 // New subscriptions created by a callback are first observed on the next event.
 count := app.observers.len
 mut index := 0
 for _ in 0 .. count {
  if index >= app.observers.len { break }
  mut weak := app.observers[index].clone()
  defer { weak.drop() }
  mut observer := weak.upgrade() or {
   app.observers.delete(index)
   continue
  }
  {
   current := app.accessible_mode()
   state := observer.get()
   if state.last.swap(current) != current { state.callback(current, mut app) }
  }
  // Release the temporary strong reference after the callback. drop is
  // idempotent, so the owned handle also remains safe at its lexical cleanup.
  observer.drop()
  index++
 }
}
