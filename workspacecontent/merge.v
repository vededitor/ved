// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned workspace.rs by generate_types.py.
module workspacecontent

pub fn (mut value WorkspaceSettingsContent) merge_from(other &WorkspaceSettingsContent) {
	if incoming := other.active_pane_modifiers {
		if existing := value.active_pane_modifiers {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.active_pane_modifiers = combined
		} else {
			value.active_pane_modifiers = incoming.clone()
		}
	}
	if incoming := other.text_rendering_mode {
		value.text_rendering_mode = incoming
	}
	if incoming := other.use_display_p3 {
		value.use_display_p3 = incoming
	}
	if incoming := other.bottom_dock_layout {
		value.bottom_dock_layout = incoming
	}
	if incoming := other.pane_split_direction_horizontal {
		value.pane_split_direction_horizontal = incoming
	}
	if incoming := other.pane_split_direction_vertical {
		value.pane_split_direction_vertical = incoming
	}
	if incoming := other.centered_layout {
		if existing := value.centered_layout {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.centered_layout = combined
		} else {
			value.centered_layout = incoming.clone()
		}
	}
	if incoming := other.confirm_quit {
		value.confirm_quit = incoming
	}
	if incoming := other.show_call_status_icon {
		value.show_call_status_icon = incoming
	}
	if incoming := other.autosave {
		value.autosave = incoming
	}
	if incoming := other.restore_on_startup {
		value.restore_on_startup = incoming
	}
	if incoming := other.cli_default_open_behavior {
		value.cli_default_open_behavior = incoming
	}
	if incoming := other.default_open_behavior {
		value.default_open_behavior = incoming
	}
	if incoming := other.restore_on_file_reopen {
		value.restore_on_file_reopen = incoming
	}
	if incoming := other.reveal_if_open {
		value.reveal_if_open = incoming
	}
	if incoming := other.drop_target_size {
		value.drop_target_size = incoming
	}
	if incoming := other.when_closing_with_no_tabs {
		value.when_closing_with_no_tabs = incoming
	}
	if incoming := other.accessible_mode {
		value.accessible_mode = incoming
	}
	if incoming := other.use_system_path_prompts {
		value.use_system_path_prompts = incoming
	}
	if incoming := other.use_system_prompts {
		value.use_system_prompts = incoming
	}
	for key, incoming in &other.command_aliases {
		value.command_aliases[key.clone()] = incoming.clone()
	}
	if incoming := other.max_tabs {
		value.max_tabs = incoming
	}
	if incoming := other.on_new_window {
		value.on_new_window = incoming
	}
	if incoming := other.on_last_window_closed {
		value.on_last_window_closed = incoming
	}
	if incoming := other.resize_all_panels_in_dock {
		value.resize_all_panels_in_dock = incoming.clone()
	}
	if incoming := other.close_on_file_delete {
		value.close_on_file_delete = incoming
	}
	if incoming := other.use_system_window_tabs {
		value.use_system_window_tabs = incoming
	}
	if incoming := other.fullscreen_mode {
		value.fullscreen_mode = incoming
	}
	if incoming := other.zoomed_padding {
		value.zoomed_padding = incoming
	}
	if incoming := other.close_panel_on_toggle {
		value.close_panel_on_toggle = incoming
	}
	if incoming := other.window_title_format {
		value.window_title_format = incoming.clone()
	}
	if incoming := other.window_title_separator {
		value.window_title_separator = incoming.clone()
	}
	if incoming := other.window_decorations {
		value.window_decorations = incoming
	}
	if incoming := other.focus_follows_mouse {
		if existing := value.focus_follows_mouse {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.focus_follows_mouse = combined
		} else {
			value.focus_follows_mouse = incoming.clone()
		}
	}
}

pub fn (mut value ItemSettingsContent) merge_from(other &ItemSettingsContent) {
	if incoming := other.git_status {
		value.git_status = incoming
	}
	if incoming := other.close_position {
		value.close_position = incoming
	}
	if incoming := other.file_icons {
		value.file_icons = incoming
	}
	if incoming := other.activate_on_close {
		value.activate_on_close = incoming
	}
	if incoming := other.show_diagnostics {
		value.show_diagnostics = incoming
	}
	if incoming := other.show_close_button {
		value.show_close_button = incoming
	}
}

pub fn (mut value PreviewTabsSettingsContent) merge_from(other &PreviewTabsSettingsContent) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.enable_preview_from_project_panel {
		value.enable_preview_from_project_panel = incoming
	}
	if incoming := other.enable_preview_from_file_finder {
		value.enable_preview_from_file_finder = incoming
	}
	if incoming := other.enable_preview_from_multibuffer {
		value.enable_preview_from_multibuffer = incoming
	}
	if incoming := other.enable_preview_multibuffer_from_code_navigation {
		value.enable_preview_multibuffer_from_code_navigation = incoming
	}
	if incoming := other.enable_preview_file_from_code_navigation {
		value.enable_preview_file_from_code_navigation = incoming
	}
	if incoming := other.enable_keep_preview_on_code_navigation {
		value.enable_keep_preview_on_code_navigation = incoming
	}
}

pub fn (mut value ActivePaneModifiers) merge_from(other &ActivePaneModifiers) {
	if incoming := other.border_size {
		value.border_size = incoming
	}
	if incoming := other.inactive_opacity {
		value.inactive_opacity = incoming
	}
}

pub fn (mut value TabBarSettingsContent) merge_from(other &TabBarSettingsContent) {
	if incoming := other.show {
		value.show = incoming
	}
	if incoming := other.show_nav_history_buttons {
		value.show_nav_history_buttons = incoming
	}
	if incoming := other.show_tab_bar_buttons {
		value.show_tab_bar_buttons = incoming
	}
	if incoming := other.show_pinned_tabs_in_separate_row {
		value.show_pinned_tabs_in_separate_row = incoming
	}
}

pub fn (mut value StatusBarSettingsContent) merge_from(other &StatusBarSettingsContent) {
	if incoming := other.show {
		value.show = incoming
	}
	if incoming := other.show_active_file {
		value.show_active_file = incoming
	}
	if incoming := other.active_language_button {
		value.active_language_button = incoming
	}
	if incoming := other.cursor_position_button {
		value.cursor_position_button = incoming
	}
	if incoming := other.line_endings_button {
		value.line_endings_button = incoming
	}
	if incoming := other.active_encoding_button {
		value.active_encoding_button = incoming
	}
	if incoming := other.pending_keystrokes_indicator {
		value.pending_keystrokes_indicator = incoming
	}
}

pub fn (mut value CenteredLayoutSettings) merge_from(other &CenteredLayoutSettings) {
	if incoming := other.left_padding {
		value.left_padding = incoming
	}
	if incoming := other.right_padding {
		value.right_padding = incoming
	}
}

pub fn (mut value ProjectPanelAutoOpenSettings) merge_from(other &ProjectPanelAutoOpenSettings) {
	if incoming := other.on_create {
		value.on_create = incoming
	}
	if incoming := other.on_paste {
		value.on_paste = incoming
	}
	if incoming := other.on_drop {
		value.on_drop = incoming
	}
}

pub fn (mut value ProjectPanelSettingsContent) merge_from(other &ProjectPanelSettingsContent) {
	if incoming := other.button {
		value.button = incoming
	}
	if incoming := other.hide_gitignore {
		value.hide_gitignore = incoming
	}
	if incoming := other.default_width {
		value.default_width = incoming
	}
	if incoming := other.dock {
		value.dock = incoming
	}
	if incoming := other.title_tooltip_delay {
		value.title_tooltip_delay = incoming
	}
	if incoming := other.entry_spacing {
		value.entry_spacing = incoming
	}
	if incoming := other.file_icons {
		value.file_icons = incoming
	}
	if incoming := other.folder_indicator {
		value.folder_indicator = incoming
	}
	if incoming := other.git_status {
		value.git_status = incoming
	}
	if incoming := other.indent_size {
		value.indent_size = incoming
	}
	if incoming := other.auto_reveal_entries {
		value.auto_reveal_entries = incoming
	}
	if incoming := other.auto_fold_dirs {
		value.auto_fold_dirs = incoming
	}
	if incoming := other.bold_folder_labels {
		value.bold_folder_labels = incoming
	}
	if incoming := other.starts_open {
		value.starts_open = incoming
	}
	if incoming := other.scrollbar {
		if existing := value.scrollbar {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.scrollbar = combined
		} else {
			value.scrollbar = incoming.clone()
		}
	}
	if incoming := other.show_diagnostics {
		value.show_diagnostics = incoming
	}
	if incoming := other.indent_guides {
		if existing := value.indent_guides {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.indent_guides = combined
		} else {
			value.indent_guides = incoming.clone()
		}
	}
	if incoming := other.hide_root {
		value.hide_root = incoming
	}
	if incoming := other.hide_hidden {
		value.hide_hidden = incoming
	}
	if incoming := other.sticky_scroll {
		value.sticky_scroll = incoming
	}
	if incoming := other.drag_and_drop {
		value.drag_and_drop = incoming
	}
	if incoming := other.auto_open {
		if existing := value.auto_open {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.auto_open = combined
		} else {
			value.auto_open = incoming.clone()
		}
	}
	if incoming := other.sort_mode {
		value.sort_mode = incoming
	}
	if incoming := other.sort_order {
		value.sort_order = incoming
	}
	if incoming := other.diagnostic_badges {
		value.diagnostic_badges = incoming
	}
	if incoming := other.git_status_indicator {
		value.git_status_indicator = incoming
	}
}

pub fn (mut value ProjectPanelScrollbarSettingsContent) merge_from(other &ProjectPanelScrollbarSettingsContent) {
	if incoming := other.show {
		value.show = incoming
	}
	if incoming := other.horizontal_scroll {
		value.horizontal_scroll = incoming
	}
}

pub fn (mut value ProjectPanelIndentGuidesSettings) merge_from(other &ProjectPanelIndentGuidesSettings) {
	if incoming := other.show {
		value.show = incoming
	}
}

pub fn (mut value FocusFollowsMouse) merge_from(other &FocusFollowsMouse) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.debounce_ms {
		value.debounce_ms = incoming
	}
}
