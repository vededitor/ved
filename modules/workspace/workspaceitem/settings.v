// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

import modules.settings.settingscontent

// These sibling enum values are only copied here. Typed discriminant wrappers
// retain every native variant without guessing the sibling's enum definitions.
pub struct ClosePosition implements Copy {
pub:
	value u32
}

pub struct ActivateOnClose implements Copy {
pub:
	value u32
}

pub struct ShowDiagnostics implements Copy {
pub:
	value u32
}

pub struct ShowCloseButton implements Copy {
pub:
	value u32
}

pub struct ItemSettings implements Copy {
pub:
	git_status        bool
	close_position    ClosePosition
	activate_on_close ActivateOnClose
	file_icons        bool
	show_diagnostics  ShowDiagnostics
	show_close_button ShowCloseButton
}

pub struct PreviewTabsSettings implements Copy {
pub:
	enabled                                         bool
	enable_preview_from_project_panel               bool
	enable_preview_from_file_finder                 bool
	enable_preview_from_multibuffer                 bool
	enable_preview_multibuffer_from_code_navigation bool
	enable_preview_file_from_code_navigation        bool
	enable_keep_preview_on_code_navigation          bool
}

pub struct ItemSettingsFields implements Copy {
pub:
	git_status        ?bool
	close_position    ?ClosePosition
	activate_on_close ?ActivateOnClose
	file_icons        ?bool
	show_diagnostics  ?ShowDiagnostics
	show_close_button ?ShowCloseButton
}

pub struct GitFields implements Copy {
pub:
	git_status_enabled ?bool
}

pub struct PreviewFields implements Copy {
pub:
	enabled                                         ?bool
	enable_preview_from_project_panel               ?bool
	enable_preview_from_file_finder                 ?bool
	enable_preview_from_multibuffer                 ?bool
	enable_preview_multibuffer_from_code_navigation ?bool
	enable_preview_file_from_code_navigation        ?bool
	enable_keep_preview_on_code_navigation          ?bool
}

// settingscontent preserves these sibling records as typed ExternalValue
// owners. This required adapter exposes their resolved fields, including
// GitEnabled::is_git_status_enabled, without inventing unset defaults.
pub interface SettingsFields {
	tabs(value &settingscontent.ItemSettingsContent) ItemSettingsFields
	git(value &settingscontent.GitSettings) GitFields
	preview(value &settingscontent.PreviewTabsSettingsContent) PreviewFields
}

pub fn item_settings_from_settings(content &settingscontent.SettingsContent, fields &SettingsFields) ItemSettings {
	tabs := content.tabs or { panic('missing resolved tabs settings') }
	values := fields.tabs(&tabs)
	show_git := values.git_status or { panic('missing tabs.git_status') }
	mut enabled := false
	if show_git {
		git := content.git or { panic('missing resolved git settings') }
		enabled = fields.git(&git).git_status_enabled or { panic('missing git.enabled') }
	}
	return ItemSettings{
		git_status:        enabled
		close_position:    values.close_position or { panic('missing tabs.close_position') }
		activate_on_close: values.activate_on_close or { panic('missing tabs.activate_on_close') }
		file_icons:        values.file_icons or { panic('missing tabs.file_icons') }
		show_diagnostics:  values.show_diagnostics or { panic('missing tabs.show_diagnostics') }
		show_close_button: values.show_close_button or { panic('missing tabs.show_close_button') }
	}
}

pub fn preview_settings_from_settings(content &settingscontent.SettingsContent, fields &SettingsFields) PreviewTabsSettings {
	preview := content.preview_tabs or { panic('missing resolved preview_tabs settings') }
	values := fields.preview(&preview)
	return PreviewTabsSettings{
		enabled:                                         values.enabled or { panic('missing preview_tabs.enabled') }
		enable_preview_from_project_panel:               values.enable_preview_from_project_panel or { panic('missing preview from project panel') }
		enable_preview_from_file_finder:                 values.enable_preview_from_file_finder or { panic('missing preview from file finder') }
		enable_preview_from_multibuffer:                 values.enable_preview_from_multibuffer or { panic('missing preview from multibuffer') }
		enable_preview_multibuffer_from_code_navigation: values.enable_preview_multibuffer_from_code_navigation or { panic('missing preview multibuffer from navigation') }
		enable_preview_file_from_code_navigation:        values.enable_preview_file_from_code_navigation or { panic('missing preview file from navigation') }
		enable_keep_preview_on_code_navigation:          values.enable_keep_preview_on_code_navigation or { panic('missing keep preview on navigation') }
	}
}
