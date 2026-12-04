// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned workspace.rs by generate_types.py.
module workspacecontent

import json2

pub fn workspace_settings_content_from_json(source &string) !WorkspaceSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_workspace_settings_content(source, &path, mut context)
}

pub fn parse_workspace_settings_content(source &string) ParseResult[WorkspaceSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[WorkspaceSettingsContent]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[WorkspaceSettingsContent]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_workspace_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[WorkspaceSettingsContent]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[WorkspaceSettingsContent]{ payload: value, status: status, issues: context.issues }
}

fn decode_workspace_settings_content(source &string, path &string, mut context ParseContext) !WorkspaceSettingsContent {
	fields := ['active_pane_modifiers', 'text_rendering_mode', 'use_display_p3', 'bottom_dock_layout',
		'pane_split_direction_horizontal', 'pane_split_direction_vertical', 'centered_layout',
		'confirm_quit', 'show_call_status_icon', 'autosave', 'restore_on_startup',
		'cli_default_open_behavior', 'default_open_behavior', 'restore_on_file_reopen', 'reveal_if_open',
		'drop_target_size', 'when_closing_with_no_tabs', 'accessible_mode', 'use_system_path_prompts',
		'use_system_prompts', 'command_aliases', 'max_tabs', 'on_new_window', 'on_last_window_closed',
		'resize_all_panels_in_dock', 'close_on_file_delete', 'use_system_window_tabs', 'fullscreen_mode',
		'zoomed_padding', 'close_panel_on_toggle', 'window_title_format', 'window_title_separator',
		'window_decorations', 'focus_follows_mouse']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := WorkspaceSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'active_pane_modifiers' {
				if *raw == 'null' { continue }
				decoded := decode_active_pane_modifiers(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.active_pane_modifiers = decoded
			}
			'text_rendering_mode' {
				if *raw == 'null' { continue }
				decoded := text_rendering_mode_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.text_rendering_mode = decoded
			}
			'use_display_p3' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.use_display_p3 = decoded
			}
			'bottom_dock_layout' {
				if *raw == 'null' { continue }
				decoded := bottom_dock_layout_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.bottom_dock_layout = decoded
			}
			'pane_split_direction_horizontal' {
				if *raw == 'null' { continue }
				decoded := pane_split_direction_horizontal_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.pane_split_direction_horizontal = decoded
			}
			'pane_split_direction_vertical' {
				if *raw == 'null' { continue }
				decoded := pane_split_direction_vertical_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.pane_split_direction_vertical = decoded
			}
			'centered_layout' {
				if *raw == 'null' { continue }
				decoded := decode_centered_layout_settings(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.centered_layout = decoded
			}
			'confirm_quit' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.confirm_quit = decoded
			}
			'show_call_status_icon' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_call_status_icon = decoded
			}
			'autosave' {
				if *raw == 'null' { continue }
				decoded := autosave_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.autosave = decoded
			}
			'restore_on_startup' {
				if *raw == 'null' { continue }
				decoded := restore_on_startup_behavior_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.restore_on_startup = decoded
			}
			'cli_default_open_behavior' {
				if *raw == 'null' { continue }
				decoded := cli_default_open_behavior_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.cli_default_open_behavior = decoded
			}
			'default_open_behavior' {
				if *raw == 'null' { continue }
				decoded := default_open_behavior_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.default_open_behavior = decoded
			}
			'restore_on_file_reopen' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.restore_on_file_reopen = decoded
			}
			'reveal_if_open' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.reveal_if_open = decoded
			}
			'drop_target_size' {
				if *raw == 'null' { continue }
				decoded := float_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.drop_target_size = decoded
			}
			'when_closing_with_no_tabs' {
				if *raw == 'null' { continue }
				decoded := close_window_when_no_items_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.when_closing_with_no_tabs = decoded
			}
			'accessible_mode' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.accessible_mode = decoded
			}
			'use_system_path_prompts' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.use_system_path_prompts = decoded
			}
			'use_system_prompts' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.use_system_prompts = decoded
			}
			'command_aliases' { value.command_aliases = aliases_from_json(raw)! }
			'max_tabs' {
				if *raw == 'null' { continue }
				decoded := nonzero_usize_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.max_tabs = decoded
			}
			'on_new_window' {
				if *raw == 'null' { continue }
				decoded := on_new_window_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.on_new_window = decoded
			}
			'on_last_window_closed' {
				if *raw == 'null' { continue }
				decoded := on_last_window_closed_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.on_last_window_closed = decoded
			}
			'resize_all_panels_in_dock' {
				if *raw == 'null' { continue }
				decoded := dock_positions_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.resize_all_panels_in_dock = decoded
			}
			'close_on_file_delete' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.close_on_file_delete = decoded
			}
			'use_system_window_tabs' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.use_system_window_tabs = decoded
			}
			'fullscreen_mode' {
				if *raw == 'null' { continue }
				decoded := fullscreen_mode_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.fullscreen_mode = decoded
			}
			'zoomed_padding' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.zoomed_padding = decoded
			}
			'close_panel_on_toggle' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.close_panel_on_toggle = decoded
			}
			'window_title_format' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.window_title_format = decoded
			}
			'window_title_separator' {
				if *raw == 'null' { continue }
				decoded := json2.decode[string](*raw, strict: true) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.window_title_separator = decoded
			}
			'window_decorations' {
				if *raw == 'null' { continue }
				decoded := window_decorations_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.window_decorations = decoded
			}
			'focus_follows_mouse' {
				if *raw == 'null' { continue }
				decoded := decode_focus_follows_mouse(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.focus_follows_mouse = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &WorkspaceSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.active_pane_modifiers {
		fields << '"active_pane_modifiers":' + field_value.to_json()
	}
	if field_value := value.text_rendering_mode {
		fields << '"text_rendering_mode":' + field_value.to_json()
	}
	if field_value := value.use_display_p3 { fields << '"use_display_p3":' + field_value.str() }
	if field_value := value.bottom_dock_layout {
		fields << '"bottom_dock_layout":' + field_value.to_json()
	}
	if field_value := value.pane_split_direction_horizontal {
		fields << '"pane_split_direction_horizontal":' + field_value.to_json()
	}
	if field_value := value.pane_split_direction_vertical {
		fields << '"pane_split_direction_vertical":' + field_value.to_json()
	}
	if field_value := value.centered_layout {
		fields << '"centered_layout":' + field_value.to_json()
	}
	if field_value := value.confirm_quit { fields << '"confirm_quit":' + field_value.str() }
	if field_value := value.show_call_status_icon {
		fields << '"show_call_status_icon":' + field_value.str()
	}
	if field_value := value.autosave { fields << '"autosave":' + field_value.to_json() }
	if field_value := value.restore_on_startup {
		fields << '"restore_on_startup":' + field_value.to_json()
	}
	if field_value := value.cli_default_open_behavior {
		fields << '"cli_default_open_behavior":' + field_value.to_json()
	}
	if field_value := value.default_open_behavior {
		fields << '"default_open_behavior":' + field_value.to_json()
	}
	if field_value := value.restore_on_file_reopen {
		fields << '"restore_on_file_reopen":' + field_value.str()
	}
	if field_value := value.reveal_if_open { fields << '"reveal_if_open":' + field_value.str() }
	if field_value := value.drop_target_size {
		fields << '"drop_target_size":' + rounded_float_json(field_value)
	}
	if field_value := value.when_closing_with_no_tabs {
		fields << '"when_closing_with_no_tabs":' + field_value.to_json()
	}
	if field_value := value.accessible_mode { fields << '"accessible_mode":' + field_value.str() }
	if field_value := value.use_system_path_prompts {
		fields << '"use_system_path_prompts":' + field_value.str()
	}
	if field_value := value.use_system_prompts {
		fields << '"use_system_prompts":' + field_value.str()
	}
	fields << '"command_aliases":' + aliases_json(&value.command_aliases)
	if field_value := value.max_tabs { fields << '"max_tabs":' + field_value.get().str() }
	if field_value := value.on_new_window { fields << '"on_new_window":' + field_value.to_json() }
	if field_value := value.on_last_window_closed {
		fields << '"on_last_window_closed":' + field_value.to_json()
	}
	if field_value := value.resize_all_panels_in_dock {
		fields << '"resize_all_panels_in_dock":' + dock_positions_json(&field_value)
	}
	if field_value := value.close_on_file_delete {
		fields << '"close_on_file_delete":' + field_value.str()
	}
	if field_value := value.use_system_window_tabs {
		fields << '"use_system_window_tabs":' + field_value.str()
	}
	if field_value := value.fullscreen_mode {
		fields << '"fullscreen_mode":' + field_value.to_json()
	}
	if field_value := value.zoomed_padding { fields << '"zoomed_padding":' + field_value.str() }
	if field_value := value.close_panel_on_toggle {
		fields << '"close_panel_on_toggle":' + field_value.str()
	}
	if field_value := value.window_title_format {
		fields << '"window_title_format":' + json2.encode(field_value)
	}
	if field_value := value.window_title_separator {
		fields << '"window_title_separator":' + json2.encode(field_value)
	}
	if field_value := value.window_decorations {
		fields << '"window_decorations":' + field_value.to_json()
	}
	if field_value := value.focus_follows_mouse {
		fields << '"focus_follows_mouse":' + field_value.to_json()
	}
	return '{' + fields.join(',') + '}'
}

pub fn item_settings_content_from_json(source &string) !ItemSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_item_settings_content(source, &path, mut context)
}

pub fn parse_item_settings_content(source &string) ParseResult[ItemSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[ItemSettingsContent]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ItemSettingsContent]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_item_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ItemSettingsContent]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[ItemSettingsContent]{ payload: value, status: status, issues: context.issues }
}

fn decode_item_settings_content(source &string, path &string, mut context ParseContext) !ItemSettingsContent {
	fields := ['git_status', 'close_position', 'file_icons', 'activate_on_close', 'show_diagnostics',
		'show_close_button']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ItemSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'git_status' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.git_status = decoded
			}
			'close_position' {
				if *raw == 'null' { continue }
				decoded := close_position_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.close_position = decoded
			}
			'file_icons' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.file_icons = decoded
			}
			'activate_on_close' {
				if *raw == 'null' { continue }
				decoded := activate_on_close_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.activate_on_close = decoded
			}
			'show_diagnostics' {
				if *raw == 'null' { continue }
				decoded := show_diagnostics_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_diagnostics = decoded
			}
			'show_close_button' {
				if *raw == 'null' { continue }
				decoded := show_close_button_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_close_button = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ItemSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.git_status { fields << '"git_status":' + field_value.str() }
	if field_value := value.close_position { fields << '"close_position":' + field_value.to_json() }
	if field_value := value.file_icons { fields << '"file_icons":' + field_value.str() }
	if field_value := value.activate_on_close {
		fields << '"activate_on_close":' + field_value.to_json()
	}
	if field_value := value.show_diagnostics {
		fields << '"show_diagnostics":' + field_value.to_json()
	}
	if field_value := value.show_close_button {
		fields << '"show_close_button":' + field_value.to_json()
	}
	return '{' + fields.join(',') + '}'
}

pub fn preview_tabs_settings_content_from_json(source &string) !PreviewTabsSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_preview_tabs_settings_content(source, &path, mut context)
}

pub fn parse_preview_tabs_settings_content(source &string) ParseResult[PreviewTabsSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[PreviewTabsSettingsContent]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[PreviewTabsSettingsContent]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_preview_tabs_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[PreviewTabsSettingsContent]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[PreviewTabsSettingsContent]{ payload: value, status: status, issues: context.issues }
}

fn decode_preview_tabs_settings_content(source &string, path &string, mut context ParseContext) !PreviewTabsSettingsContent {
	fields := ['enabled', 'enable_preview_from_project_panel', 'enable_preview_from_file_finder',
		'enable_preview_from_multibuffer', 'enable_preview_multibuffer_from_code_navigation',
		'enable_preview_file_from_code_navigation', 'enable_keep_preview_on_code_navigation']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := PreviewTabsSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			'enable_preview_from_project_panel' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enable_preview_from_project_panel = decoded
			}
			'enable_preview_from_file_finder' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enable_preview_from_file_finder = decoded
			}
			'enable_preview_from_multibuffer' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enable_preview_from_multibuffer = decoded
			}
			'enable_preview_multibuffer_from_code_navigation' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enable_preview_multibuffer_from_code_navigation = decoded
			}
			'enable_preview_file_from_code_navigation' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enable_preview_file_from_code_navigation = decoded
			}
			'enable_keep_preview_on_code_navigation' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enable_keep_preview_on_code_navigation = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &PreviewTabsSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	if field_value := value.enable_preview_from_project_panel {
		fields << '"enable_preview_from_project_panel":' + field_value.str()
	}
	if field_value := value.enable_preview_from_file_finder {
		fields << '"enable_preview_from_file_finder":' + field_value.str()
	}
	if field_value := value.enable_preview_from_multibuffer {
		fields << '"enable_preview_from_multibuffer":' + field_value.str()
	}
	if field_value := value.enable_preview_multibuffer_from_code_navigation {
		fields << '"enable_preview_multibuffer_from_code_navigation":' + field_value.str()
	}
	if field_value := value.enable_preview_file_from_code_navigation {
		fields << '"enable_preview_file_from_code_navigation":' + field_value.str()
	}
	if field_value := value.enable_keep_preview_on_code_navigation {
		fields << '"enable_keep_preview_on_code_navigation":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn active_pane_modifiers_from_json(source &string) !ActivePaneModifiers {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_active_pane_modifiers(source, &path, mut context)
}

pub fn parse_active_pane_modifiers(source &string) ParseResult[ActivePaneModifiers] {
	clean := lenient_json(source) or { return ParseResult[ActivePaneModifiers]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ActivePaneModifiers]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_active_pane_modifiers(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ActivePaneModifiers]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[ActivePaneModifiers]{ payload: value, status: status, issues: context.issues }
}

fn decode_active_pane_modifiers(source &string, path &string, mut context ParseContext) !ActivePaneModifiers {
	fields := ['border_size', 'inactive_opacity']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ActivePaneModifiers{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'border_size' {
				if *raw == 'null' { continue }
				decoded := pixel_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.border_size = decoded
			}
			'inactive_opacity' {
				if *raw == 'null' { continue }
				decoded := inactive_opacity_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.inactive_opacity = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ActivePaneModifiers) to_json() string {
	mut fields := []string{}
	if field_value := value.border_size {
		fields << '"border_size":' + rounded_float_json(field_value.value)
	}
	if field_value := value.inactive_opacity {
		fields << '"inactive_opacity":' + rounded_float_json(field_value.value)
	}
	return '{' + fields.join(',') + '}'
}

pub fn tab_bar_settings_content_from_json(source &string) !TabBarSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_tab_bar_settings_content(source, &path, mut context)
}

pub fn parse_tab_bar_settings_content(source &string) ParseResult[TabBarSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[TabBarSettingsContent]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[TabBarSettingsContent]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_tab_bar_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[TabBarSettingsContent]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[TabBarSettingsContent]{ payload: value, status: status, issues: context.issues }
}

fn decode_tab_bar_settings_content(source &string, path &string, mut context ParseContext) !TabBarSettingsContent {
	fields := ['show', 'show_nav_history_buttons', 'show_tab_bar_buttons',
		'show_pinned_tabs_in_separate_row']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := TabBarSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'show' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show = decoded
			}
			'show_nav_history_buttons' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_nav_history_buttons = decoded
			}
			'show_tab_bar_buttons' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_tab_bar_buttons = decoded
			}
			'show_pinned_tabs_in_separate_row' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_pinned_tabs_in_separate_row = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &TabBarSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.show { fields << '"show":' + field_value.str() }
	if field_value := value.show_nav_history_buttons {
		fields << '"show_nav_history_buttons":' + field_value.str()
	}
	if field_value := value.show_tab_bar_buttons {
		fields << '"show_tab_bar_buttons":' + field_value.str()
	}
	if field_value := value.show_pinned_tabs_in_separate_row {
		fields << '"show_pinned_tabs_in_separate_row":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn status_bar_settings_content_from_json(source &string) !StatusBarSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_status_bar_settings_content(source, &path, mut context)
}

pub fn parse_status_bar_settings_content(source &string) ParseResult[StatusBarSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[StatusBarSettingsContent]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[StatusBarSettingsContent]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_status_bar_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[StatusBarSettingsContent]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[StatusBarSettingsContent]{ payload: value, status: status, issues: context.issues }
}

fn decode_status_bar_settings_content(source &string, path &string, mut context ParseContext) !StatusBarSettingsContent {
	fields := ['experimental.show', 'show_active_file', 'active_language_button',
		'cursor_position_button', 'line_endings_button', 'active_encoding_button',
		'pending_keystrokes_indicator']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := StatusBarSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'experimental.show' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show = decoded
			}
			'show_active_file' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_active_file = decoded
			}
			'active_language_button' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.active_language_button = decoded
			}
			'cursor_position_button' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.cursor_position_button = decoded
			}
			'line_endings_button' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.line_endings_button = decoded
			}
			'active_encoding_button' {
				if *raw == 'null' { continue }
				decoded := encoding_display_options_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.active_encoding_button = decoded
			}
			'pending_keystrokes_indicator' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.pending_keystrokes_indicator = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &StatusBarSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.show { fields << '"experimental.show":' + field_value.str() }
	if field_value := value.show_active_file { fields << '"show_active_file":' + field_value.str() }
	if field_value := value.active_language_button {
		fields << '"active_language_button":' + field_value.str()
	}
	if field_value := value.cursor_position_button {
		fields << '"cursor_position_button":' + field_value.str()
	}
	if field_value := value.line_endings_button {
		fields << '"line_endings_button":' + field_value.str()
	}
	if field_value := value.active_encoding_button {
		fields << '"active_encoding_button":' + field_value.to_json()
	}
	if field_value := value.pending_keystrokes_indicator {
		fields << '"pending_keystrokes_indicator":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn centered_layout_settings_from_json(source &string) !CenteredLayoutSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_centered_layout_settings(source, &path, mut context)
}

pub fn parse_centered_layout_settings(source &string) ParseResult[CenteredLayoutSettings] {
	clean := lenient_json(source) or { return ParseResult[CenteredLayoutSettings]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[CenteredLayoutSettings]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_centered_layout_settings(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[CenteredLayoutSettings]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[CenteredLayoutSettings]{ payload: value, status: status, issues: context.issues }
}

fn decode_centered_layout_settings(source &string, path &string, mut context ParseContext) !CenteredLayoutSettings {
	fields := ['left_padding', 'right_padding']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := CenteredLayoutSettings{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'left_padding' {
				if *raw == 'null' { continue }
				decoded := centered_padding_settings_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.left_padding = decoded
			}
			'right_padding' {
				if *raw == 'null' { continue }
				decoded := centered_padding_settings_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.right_padding = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &CenteredLayoutSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.left_padding {
		fields << '"left_padding":' + rounded_float_json(field_value.value)
	}
	if field_value := value.right_padding {
		fields << '"right_padding":' + rounded_float_json(field_value.value)
	}
	return '{' + fields.join(',') + '}'
}

pub fn project_panel_auto_open_settings_from_json(source &string) !ProjectPanelAutoOpenSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_project_panel_auto_open_settings(source, &path, mut context)
}

pub fn parse_project_panel_auto_open_settings(source &string) ParseResult[ProjectPanelAutoOpenSettings] {
	clean := lenient_json(source) or { return ParseResult[ProjectPanelAutoOpenSettings]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ProjectPanelAutoOpenSettings]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_project_panel_auto_open_settings(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ProjectPanelAutoOpenSettings]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[ProjectPanelAutoOpenSettings]{ payload: value, status: status, issues: context.issues }
}

fn decode_project_panel_auto_open_settings(source &string, path &string, mut context ParseContext) !ProjectPanelAutoOpenSettings {
	fields := ['on_create', 'on_paste', 'on_drop']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ProjectPanelAutoOpenSettings{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'on_create' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.on_create = decoded
			}
			'on_paste' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.on_paste = decoded
			}
			'on_drop' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.on_drop = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ProjectPanelAutoOpenSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.on_create { fields << '"on_create":' + field_value.str() }
	if field_value := value.on_paste { fields << '"on_paste":' + field_value.str() }
	if field_value := value.on_drop { fields << '"on_drop":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn project_panel_settings_content_from_json(source &string) !ProjectPanelSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_project_panel_settings_content(source, &path, mut context)
}

pub fn parse_project_panel_settings_content(source &string) ParseResult[ProjectPanelSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[ProjectPanelSettingsContent]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ProjectPanelSettingsContent]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_project_panel_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ProjectPanelSettingsContent]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[ProjectPanelSettingsContent]{ payload: value, status: status, issues: context.issues }
}

fn decode_project_panel_settings_content(source &string, path &string, mut context ParseContext) !ProjectPanelSettingsContent {
	fields := ['button', 'hide_gitignore', 'default_width', 'dock', 'title_tooltip_delay',
		'entry_spacing', 'file_icons', 'folder_indicator', 'git_status', 'indent_size',
		'auto_reveal_entries', 'auto_fold_dirs', 'bold_folder_labels', 'starts_open', 'scrollbar',
		'show_diagnostics', 'indent_guides', 'hide_root', 'hide_hidden', 'sticky_scroll',
		'drag_and_drop', 'auto_open', 'sort_mode', 'sort_order', 'diagnostic_badges',
		'git_status_indicator']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ProjectPanelSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'button' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.button = decoded
			}
			'hide_gitignore' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.hide_gitignore = decoded
			}
			'default_width' {
				if *raw == 'null' { continue }
				decoded := pixel_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.default_width = decoded
			}
			'dock' {
				if *raw == 'null' { continue }
				decoded := dock_side_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.dock = decoded
			}
			'title_tooltip_delay' {
				if *raw == 'null' { continue }
				decoded := project_panel_title_tooltip_delay_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.title_tooltip_delay = decoded
			}
			'entry_spacing' {
				if *raw == 'null' { continue }
				decoded := project_panel_entry_spacing_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.entry_spacing = decoded
			}
			'file_icons' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.file_icons = decoded
			}
			'folder_indicator' {
				if *raw == 'null' { continue }
				decoded := folder_indicator_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.folder_indicator = decoded
			}
			'git_status' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.git_status = decoded
			}
			'indent_size' {
				if *raw == 'null' { continue }
				decoded := pixel_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.indent_size = decoded
			}
			'auto_reveal_entries' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.auto_reveal_entries = decoded
			}
			'auto_fold_dirs' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.auto_fold_dirs = decoded
			}
			'bold_folder_labels' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.bold_folder_labels = decoded
			}
			'starts_open' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.starts_open = decoded
			}
			'scrollbar' {
				if *raw == 'null' { continue }
				decoded := decode_project_panel_scrollbar_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.scrollbar = decoded
			}
			'show_diagnostics' {
				if *raw == 'null' { continue }
				decoded := show_diagnostics_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_diagnostics = decoded
			}
			'indent_guides' {
				if *raw == 'null' { continue }
				decoded := decode_project_panel_indent_guides_settings(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.indent_guides = decoded
			}
			'hide_root' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.hide_root = decoded
			}
			'hide_hidden' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.hide_hidden = decoded
			}
			'sticky_scroll' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.sticky_scroll = decoded
			}
			'drag_and_drop' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.drag_and_drop = decoded
			}
			'auto_open' {
				if *raw == 'null' { continue }
				decoded := decode_project_panel_auto_open_settings(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.auto_open = decoded
			}
			'sort_mode' {
				if *raw == 'null' { continue }
				decoded := project_panel_sort_mode_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.sort_mode = decoded
			}
			'sort_order' {
				if *raw == 'null' { continue }
				decoded := project_panel_sort_order_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.sort_order = decoded
			}
			'diagnostic_badges' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.diagnostic_badges = decoded
			}
			'git_status_indicator' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.git_status_indicator = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ProjectPanelSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.button { fields << '"button":' + field_value.str() }
	if field_value := value.hide_gitignore { fields << '"hide_gitignore":' + field_value.str() }
	if field_value := value.default_width {
		fields << '"default_width":' + rounded_float_json(field_value.value)
	}
	if field_value := value.dock { fields << '"dock":' + field_value.to_json() }
	if field_value := value.title_tooltip_delay {
		fields << '"title_tooltip_delay":' + field_value.to_json()
	}
	if field_value := value.entry_spacing { fields << '"entry_spacing":' + field_value.to_json() }
	if field_value := value.file_icons { fields << '"file_icons":' + field_value.str() }
	if field_value := value.folder_indicator {
		fields << '"folder_indicator":' + field_value.to_json()
	}
	if field_value := value.git_status { fields << '"git_status":' + field_value.str() }
	if field_value := value.indent_size {
		fields << '"indent_size":' + rounded_float_json(field_value.value)
	}
	if field_value := value.auto_reveal_entries {
		fields << '"auto_reveal_entries":' + field_value.str()
	}
	if field_value := value.auto_fold_dirs { fields << '"auto_fold_dirs":' + field_value.str() }
	if field_value := value.bold_folder_labels {
		fields << '"bold_folder_labels":' + field_value.str()
	}
	if field_value := value.starts_open { fields << '"starts_open":' + field_value.str() }
	if field_value := value.scrollbar { fields << '"scrollbar":' + field_value.to_json() }
	if field_value := value.show_diagnostics {
		fields << '"show_diagnostics":' + field_value.to_json()
	}
	if field_value := value.indent_guides { fields << '"indent_guides":' + field_value.to_json() }
	if field_value := value.hide_root { fields << '"hide_root":' + field_value.str() }
	if field_value := value.hide_hidden { fields << '"hide_hidden":' + field_value.str() }
	if field_value := value.sticky_scroll { fields << '"sticky_scroll":' + field_value.str() }
	if field_value := value.drag_and_drop { fields << '"drag_and_drop":' + field_value.str() }
	if field_value := value.auto_open { fields << '"auto_open":' + field_value.to_json() }
	if field_value := value.sort_mode { fields << '"sort_mode":' + field_value.to_json() }
	if field_value := value.sort_order { fields << '"sort_order":' + field_value.to_json() }
	if field_value := value.diagnostic_badges {
		fields << '"diagnostic_badges":' + field_value.str()
	}
	if field_value := value.git_status_indicator {
		fields << '"git_status_indicator":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn project_panel_scrollbar_settings_content_from_json(source &string) !ProjectPanelScrollbarSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_project_panel_scrollbar_settings_content(source, &path, mut context)
}

pub fn parse_project_panel_scrollbar_settings_content(source &string) ParseResult[ProjectPanelScrollbarSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[ProjectPanelScrollbarSettingsContent]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ProjectPanelScrollbarSettingsContent]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_project_panel_scrollbar_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ProjectPanelScrollbarSettingsContent]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[ProjectPanelScrollbarSettingsContent]{ payload: value, status: status, issues: context.issues }
}

fn decode_project_panel_scrollbar_settings_content(source &string, path &string, mut context ParseContext) !ProjectPanelScrollbarSettingsContent {
	fields := ['show', 'horizontal_scroll']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ProjectPanelScrollbarSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'show' {
				if *raw == 'null' { continue }
				decoded := show_scrollbar_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show = decoded
			}
			'horizontal_scroll' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.horizontal_scroll = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ProjectPanelScrollbarSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.show { fields << '"show":' + field_value.to_json() }
	if field_value := value.horizontal_scroll {
		fields << '"horizontal_scroll":' + field_value.str()
	}
	return '{' + fields.join(',') + '}'
}

pub fn project_panel_indent_guides_settings_from_json(source &string) !ProjectPanelIndentGuidesSettings {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_project_panel_indent_guides_settings(source, &path, mut context)
}

pub fn parse_project_panel_indent_guides_settings(source &string) ParseResult[ProjectPanelIndentGuidesSettings] {
	clean := lenient_json(source) or { return ParseResult[ProjectPanelIndentGuidesSettings]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ProjectPanelIndentGuidesSettings]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_project_panel_indent_guides_settings(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ProjectPanelIndentGuidesSettings]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[ProjectPanelIndentGuidesSettings]{ payload: value, status: status, issues: context.issues }
}

fn decode_project_panel_indent_guides_settings(source &string, path &string, mut context ParseContext) !ProjectPanelIndentGuidesSettings {
	fields := ['show']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ProjectPanelIndentGuidesSettings{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'show' {
				if *raw == 'null' { continue }
				decoded := show_indent_guides_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ProjectPanelIndentGuidesSettings) to_json() string {
	mut fields := []string{}
	if field_value := value.show { fields << '"show":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn focus_follows_mouse_from_json(source &string) !FocusFollowsMouse {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_focus_follows_mouse(source, &path, mut context)
}

pub fn parse_focus_follows_mouse(source &string) ParseResult[FocusFollowsMouse] {
	clean := lenient_json(source) or { return ParseResult[FocusFollowsMouse]{ status: .failed, issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[FocusFollowsMouse]{ status: .failed, issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_focus_follows_mouse(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[FocusFollowsMouse]{ status: .failed, issues: context.issues }
	}
	status := if context.issues.len == 0 { ParseStatus.success } else { ParseStatus.failed }
	return ParseResult[FocusFollowsMouse]{ payload: value, status: status, issues: context.issues }
}

fn decode_focus_follows_mouse(source &string, path &string, mut context ParseContext) !FocusFollowsMouse {
	fields := ['enabled', 'debounce_ms']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := FocusFollowsMouse{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			'debounce_ms' {
				if *raw == 'null' { continue }
				decoded := unsigned_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.debounce_ms = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &FocusFollowsMouse) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	if field_value := value.debounce_ms { fields << '"debounce_ms":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}
