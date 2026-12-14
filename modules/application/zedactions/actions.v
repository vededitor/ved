// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned zed_actions derive expansion; see action_metadata.json.
module zedactions

import modules.gpui.gpuiactions
import json2

pub fn (action &OpenBrowser) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OpenBrowser) partial_eq(other &gpuiactions.Action) bool {
	if other is OpenBrowser { return action.url == other.url }
	return false
}

pub fn (action &OpenBrowser) name() string { return 'zed::OpenBrowser' }

pub fn (action &OpenBrowser) type_key() string { return 'zedactions.OpenBrowser' }

fn build_open_browser(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return open_browser_from_json(&text)!
}

fn schema_open_browser(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'OpenBrowser'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_open_browser() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenBrowser', type_id: 'zedactions.OpenBrowser', builder: build_open_browser, schema: schema_open_browser, aliases: []string{}, doc: ?string("Opens a URL in the system's default web browser.") }
}

pub fn (action &OpenZedUrl) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OpenZedUrl) partial_eq(other &gpuiactions.Action) bool {
	if other is OpenZedUrl { return action.url == other.url }
	return false
}

pub fn (action &OpenZedUrl) name() string { return 'zed::OpenZedUrl' }

pub fn (action &OpenZedUrl) type_key() string { return 'zedactions.OpenZedUrl' }

fn build_open_zed_url(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return open_zed_url_from_json(&text)!
}

fn schema_open_zed_url(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'OpenZedUrl'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_open_zed_url() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenZedUrl', type_id: 'zedactions.OpenZedUrl', builder: build_open_zed_url, schema: schema_open_zed_url, aliases: []string{}, doc: ?string('Opens a zed:// URL within the application.') }
}

pub fn (action &ChangeKeybinding) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ChangeKeybinding) partial_eq(other &gpuiactions.Action) bool {
	if other is ChangeKeybinding { return action.action == other.action }
	return false
}

pub fn (action &ChangeKeybinding) name() string { return 'zed::ChangeKeybinding' }

pub fn (action &ChangeKeybinding) type_key() string { return 'zedactions.ChangeKeybinding' }

fn build_change_keybinding(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return error('zed::ChangeKeybinding cannot be built from JSON')
}

fn schema_change_keybinding(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_change_keybinding() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::ChangeKeybinding', type_id: 'zedactions.ChangeKeybinding', builder: build_change_keybinding, schema: schema_change_keybinding, aliases: []string{}, doc: ?string('Opens the keymap to either add a keybinding or change an existing one') }
}

pub fn (action &Extensions) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &Extensions) partial_eq(other &gpuiactions.Action) bool {
	if other is Extensions {
		return action.category_filter == other.category_filter && action.id == other.id
	}
	return false
}

pub fn (action &Extensions) name() string { return 'zed::Extensions' }

pub fn (action &Extensions) type_key() string { return 'zedactions.Extensions' }

fn build_extensions(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return extensions_from_json(&text)!
}

fn schema_extensions(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'Extensions'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_extensions() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::Extensions', type_id: 'zedactions.Extensions', builder: build_extensions, schema: schema_extensions, aliases: []string{}, doc: ?string('Opens the extensions management interface.') }
}

pub fn (action &AcpRegistry) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AcpRegistry) partial_eq(other &gpuiactions.Action) bool {
	if other is AcpRegistry { return true }
	return false
}

pub fn (action &AcpRegistry) name() string { return 'zed::AcpRegistry' }

pub fn (action &AcpRegistry) type_key() string { return 'zedactions.AcpRegistry' }

fn build_acp_registry(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AcpRegistry{}
}

fn schema_acp_registry(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_acp_registry() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::AcpRegistry', type_id: 'zedactions.AcpRegistry', builder: build_acp_registry, schema: schema_acp_registry, aliases: []string{}, doc: ?string('Opens the ACP registry.') }
}

pub fn (action &ShowCallStats) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ShowCallStats) partial_eq(other &gpuiactions.Action) bool {
	if other is ShowCallStats { return true }
	return false
}

pub fn (action &ShowCallStats) name() string { return 'collab::ShowCallStats' }

pub fn (action &ShowCallStats) type_key() string { return 'zedactions.ShowCallStats' }

fn build_show_call_stats(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ShowCallStats{}
}

fn schema_show_call_stats(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_show_call_stats() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'collab::ShowCallStats', type_id: 'zedactions.ShowCallStats', builder: build_show_call_stats, schema: schema_show_call_stats, aliases: []string{}, doc: ?string('Show call diagnostics and connection quality statistics.') }
}

pub fn (action &DecreaseBufferFontSize) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &DecreaseBufferFontSize) partial_eq(other &gpuiactions.Action) bool {
	if other is DecreaseBufferFontSize { return action.persist == other.persist }
	return false
}

pub fn (action &DecreaseBufferFontSize) name() string { return 'zed::DecreaseBufferFontSize' }

pub fn (action &DecreaseBufferFontSize) type_key() string {
	return 'zedactions.DecreaseBufferFontSize'
}

fn build_decrease_buffer_font_size(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return decrease_buffer_font_size_from_json(&text)!
}

fn schema_decrease_buffer_font_size(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'DecreaseBufferFontSize'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_decrease_buffer_font_size() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::DecreaseBufferFontSize', type_id: 'zedactions.DecreaseBufferFontSize', builder: build_decrease_buffer_font_size, schema: schema_decrease_buffer_font_size, aliases: []string{}, doc: ?string('Decreases the font size in the editor buffer.') }
}

pub fn (action &IncreaseBufferFontSize) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &IncreaseBufferFontSize) partial_eq(other &gpuiactions.Action) bool {
	if other is IncreaseBufferFontSize { return action.persist == other.persist }
	return false
}

pub fn (action &IncreaseBufferFontSize) name() string { return 'zed::IncreaseBufferFontSize' }

pub fn (action &IncreaseBufferFontSize) type_key() string {
	return 'zedactions.IncreaseBufferFontSize'
}

fn build_increase_buffer_font_size(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return increase_buffer_font_size_from_json(&text)!
}

fn schema_increase_buffer_font_size(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'IncreaseBufferFontSize'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_increase_buffer_font_size() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::IncreaseBufferFontSize', type_id: 'zedactions.IncreaseBufferFontSize', builder: build_increase_buffer_font_size, schema: schema_increase_buffer_font_size, aliases: []string{}, doc: ?string('Increases the font size in the editor buffer.') }
}

pub fn (action &OpenSettingsAt) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OpenSettingsAt) partial_eq(other &gpuiactions.Action) bool {
	if other is OpenSettingsAt { return action.path == other.path && action.target == other.target }
	return false
}

pub fn (action &OpenSettingsAt) name() string { return 'zed::OpenSettingsAt' }

pub fn (action &OpenSettingsAt) type_key() string { return 'zedactions.OpenSettingsAt' }

fn build_open_settings_at(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return open_settings_at_from_json(&text)!
}

fn schema_open_settings_at(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'OpenSettingsAt'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_open_settings_at() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenSettingsAt', type_id: 'zedactions.OpenSettingsAt', builder: build_open_settings_at, schema: schema_open_settings_at, aliases: []string{}, doc: ?string('Opens the settings editor at a specific path.') }
}

pub fn (action &OpenSettingsPage) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OpenSettingsPage) partial_eq(other &gpuiactions.Action) bool {
	if other is OpenSettingsPage {
		return action.page == other.page && action.target == other.target
	}
	return false
}

pub fn (action &OpenSettingsPage) name() string { return 'zed::OpenSettingsPage' }

pub fn (action &OpenSettingsPage) type_key() string { return 'zedactions.OpenSettingsPage' }

fn build_open_settings_page(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return open_settings_page_from_json(&text)!
}

fn schema_open_settings_page(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'OpenSettingsPage'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_open_settings_page() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenSettingsPage', type_id: 'zedactions.OpenSettingsPage', builder: build_open_settings_page, schema: schema_open_settings_page, aliases: []string{}, doc: none }
}

pub fn (action &ResetBufferFontSize) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ResetBufferFontSize) partial_eq(other &gpuiactions.Action) bool {
	if other is ResetBufferFontSize { return action.persist == other.persist }
	return false
}

pub fn (action &ResetBufferFontSize) name() string { return 'zed::ResetBufferFontSize' }

pub fn (action &ResetBufferFontSize) type_key() string { return 'zedactions.ResetBufferFontSize' }

fn build_reset_buffer_font_size(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return reset_buffer_font_size_from_json(&text)!
}

fn schema_reset_buffer_font_size(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'ResetBufferFontSize'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_reset_buffer_font_size() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::ResetBufferFontSize', type_id: 'zedactions.ResetBufferFontSize', builder: build_reset_buffer_font_size, schema: schema_reset_buffer_font_size, aliases: []string{}, doc: ?string('Resets the buffer font size to the default value.') }
}

pub fn (action &DecreaseUiFontSize) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &DecreaseUiFontSize) partial_eq(other &gpuiactions.Action) bool {
	if other is DecreaseUiFontSize { return action.persist == other.persist }
	return false
}

pub fn (action &DecreaseUiFontSize) name() string { return 'zed::DecreaseUiFontSize' }

pub fn (action &DecreaseUiFontSize) type_key() string { return 'zedactions.DecreaseUiFontSize' }

fn build_decrease_ui_font_size(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return decrease_ui_font_size_from_json(&text)!
}

fn schema_decrease_ui_font_size(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'DecreaseUiFontSize'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_decrease_ui_font_size() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::DecreaseUiFontSize', type_id: 'zedactions.DecreaseUiFontSize', builder: build_decrease_ui_font_size, schema: schema_decrease_ui_font_size, aliases: []string{}, doc: ?string('Decreases the font size of the user interface.') }
}

pub fn (action &IncreaseUiFontSize) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &IncreaseUiFontSize) partial_eq(other &gpuiactions.Action) bool {
	if other is IncreaseUiFontSize { return action.persist == other.persist }
	return false
}

pub fn (action &IncreaseUiFontSize) name() string { return 'zed::IncreaseUiFontSize' }

pub fn (action &IncreaseUiFontSize) type_key() string { return 'zedactions.IncreaseUiFontSize' }

fn build_increase_ui_font_size(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return increase_ui_font_size_from_json(&text)!
}

fn schema_increase_ui_font_size(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'IncreaseUiFontSize'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_increase_ui_font_size() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::IncreaseUiFontSize', type_id: 'zedactions.IncreaseUiFontSize', builder: build_increase_ui_font_size, schema: schema_increase_ui_font_size, aliases: []string{}, doc: ?string('Increases the font size of the user interface.') }
}

pub fn (action &ResetUiFontSize) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ResetUiFontSize) partial_eq(other &gpuiactions.Action) bool {
	if other is ResetUiFontSize { return action.persist == other.persist }
	return false
}

pub fn (action &ResetUiFontSize) name() string { return 'zed::ResetUiFontSize' }

pub fn (action &ResetUiFontSize) type_key() string { return 'zedactions.ResetUiFontSize' }

fn build_reset_ui_font_size(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return reset_ui_font_size_from_json(&text)!
}

fn schema_reset_ui_font_size(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'ResetUiFontSize'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_reset_ui_font_size() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::ResetUiFontSize', type_id: 'zedactions.ResetUiFontSize', builder: build_reset_ui_font_size, schema: schema_reset_ui_font_size, aliases: []string{}, doc: ?string('Resets the UI font size to the default value.') }
}

pub fn (action &ResetAllZoom) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ResetAllZoom) partial_eq(other &gpuiactions.Action) bool {
	if other is ResetAllZoom { return action.persist == other.persist }
	return false
}

pub fn (action &ResetAllZoom) name() string { return 'zed::ResetAllZoom' }

pub fn (action &ResetAllZoom) type_key() string { return 'zedactions.ResetAllZoom' }

fn build_reset_all_zoom(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return reset_all_zoom_from_json(&text)!
}

fn schema_reset_all_zoom(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'ResetAllZoom'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_reset_all_zoom() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::ResetAllZoom', type_id: 'zedactions.ResetAllZoom', builder: build_reset_all_zoom, schema: schema_reset_all_zoom, aliases: []string{}, doc: ?string('Resets all zoom levels (UI and buffer font sizes, including in the agent panel) to their default values.') }
}

pub fn (action &CreateWorktree) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &CreateWorktree) partial_eq(other &gpuiactions.Action) bool {
	if other is CreateWorktree {
		return action.worktree_name == other.worktree_name && action.branch_target == other.branch_target
	}
	return false
}

pub fn (action &CreateWorktree) name() string { return 'git::CreateWorktree' }

pub fn (action &CreateWorktree) type_key() string { return 'zedactions.CreateWorktree' }

fn build_create_worktree(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return create_worktree_from_json(&text)!
}

fn schema_create_worktree(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'CreateWorktree'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_create_worktree() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::CreateWorktree', type_id: 'zedactions.CreateWorktree', builder: build_create_worktree, schema: schema_create_worktree, aliases: []string{}, doc: ?string('Creates a new git worktree and switches the workspace to it.\nDispatched by the unified worktree picker when the user selects a "Create new worktree" entry.') }
}

pub fn (action &SwitchWorktree) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &SwitchWorktree) partial_eq(other &gpuiactions.Action) bool {
	if other is SwitchWorktree {
		return action.path == other.path && action.display_name == other.display_name
	}
	return false
}

pub fn (action &SwitchWorktree) name() string { return 'git::SwitchWorktree' }

pub fn (action &SwitchWorktree) type_key() string { return 'zedactions.SwitchWorktree' }

fn build_switch_worktree(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return switch_worktree_from_json(&text)!
}

fn schema_switch_worktree(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'SwitchWorktree'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_switch_worktree() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::SwitchWorktree', type_id: 'zedactions.SwitchWorktree', builder: build_switch_worktree, schema: schema_switch_worktree, aliases: []string{}, doc: ?string('Switches the workspace to an existing linked worktree.\nDispatched by the unified worktree picker when the user selects an existing worktree.') }
}

pub fn (action &OpenWorktreeInNewWindow) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OpenWorktreeInNewWindow) partial_eq(other &gpuiactions.Action) bool {
	if other is OpenWorktreeInNewWindow { return action.path == other.path }
	return false
}

pub fn (action &OpenWorktreeInNewWindow) name() string { return 'git::OpenWorktreeInNewWindow' }

pub fn (action &OpenWorktreeInNewWindow) type_key() string {
	return 'zedactions.OpenWorktreeInNewWindow'
}

fn build_open_worktree_in_new_window(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return open_worktree_in_new_window_from_json(&text)!
}

fn schema_open_worktree_in_new_window(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'OpenWorktreeInNewWindow'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_open_worktree_in_new_window() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::OpenWorktreeInNewWindow', type_id: 'zedactions.OpenWorktreeInNewWindow', builder: build_open_worktree_in_new_window, schema: schema_open_worktree_in_new_window, aliases: []string{}, doc: ?string('Opens an existing worktree in a new window.\nDispatched by the worktree picker\'s "Open in New Window" button.') }
}

pub fn (action &ThemeSelectorToggle) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ThemeSelectorToggle) partial_eq(other &gpuiactions.Action) bool {
	if other is ThemeSelectorToggle { return action.themes_filter == other.themes_filter }
	return false
}

pub fn (action &ThemeSelectorToggle) name() string { return 'theme_selector::Toggle' }

pub fn (action &ThemeSelectorToggle) type_key() string { return 'zedactions.ThemeSelectorToggle' }

fn build_theme_selector_toggle(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return theme_selector_toggle_from_json(&text)!
}

fn schema_theme_selector_toggle(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'ThemeSelectorToggle'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_theme_selector_toggle() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'theme_selector::Toggle', type_id: 'zedactions.ThemeSelectorToggle', builder: build_theme_selector_toggle, schema: schema_theme_selector_toggle, aliases: []string{}, doc: ?string('Toggles the theme selector interface.') }
}

pub fn (action &IconThemeSelectorToggle) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &IconThemeSelectorToggle) partial_eq(other &gpuiactions.Action) bool {
	if other is IconThemeSelectorToggle { return action.themes_filter == other.themes_filter }
	return false
}

pub fn (action &IconThemeSelectorToggle) name() string { return 'icon_theme_selector::Toggle' }

pub fn (action &IconThemeSelectorToggle) type_key() string {
	return 'zedactions.IconThemeSelectorToggle'
}

fn build_icon_theme_selector_toggle(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return icon_theme_selector_toggle_from_json(&text)!
}

fn schema_icon_theme_selector_toggle(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'IconThemeSelectorToggle'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_icon_theme_selector_toggle() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'icon_theme_selector::Toggle', type_id: 'zedactions.IconThemeSelectorToggle', builder: build_icon_theme_selector_toggle, schema: schema_icon_theme_selector_toggle, aliases: []string{}, doc: ?string('Toggles the icon theme selector interface.') }
}

pub fn (action &SearchNewSearchInDirectory) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &SearchNewSearchInDirectory) partial_eq(other &gpuiactions.Action) bool {
	if other is SearchNewSearchInDirectory { return action.directory == other.directory }
	return false
}

pub fn (action &SearchNewSearchInDirectory) name() string { return 'search::NewSearchInDirectory' }

pub fn (action &SearchNewSearchInDirectory) type_key() string {
	return 'zedactions.SearchNewSearchInDirectory'
}

fn build_search_new_search_in_directory(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return error('search::NewSearchInDirectory cannot be built from JSON')
}

fn schema_search_new_search_in_directory(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_search_new_search_in_directory() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'search::NewSearchInDirectory', type_id: 'zedactions.SearchNewSearchInDirectory', builder: build_search_new_search_in_directory, schema: schema_search_new_search_in_directory, aliases: []string{}, doc: ?string('Opens a new project search filtered down to the given directory.\n\nAn internal forwarding action: the user-facing, keybindable entry\npoint is `project_panel::NewSearchInDirectory`, which resolves the\nselected directory and dispatches this action with it.') }
}

pub fn (action &BufferSearchDeploy) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &BufferSearchDeploy) partial_eq(other &gpuiactions.Action) bool {
	if other is BufferSearchDeploy {
		return action.focus == other.focus && action.replace_enabled == other.replace_enabled && action.selection_search_enabled == other.selection_search_enabled
	}
	return false
}

pub fn (action &BufferSearchDeploy) name() string { return 'buffer_search::Deploy' }

pub fn (action &BufferSearchDeploy) type_key() string { return 'zedactions.BufferSearchDeploy' }

fn build_buffer_search_deploy(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return buffer_search_deploy_from_json(&text)!
}

fn schema_buffer_search_deploy(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'BufferSearchDeploy'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_buffer_search_deploy() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'buffer_search::Deploy', type_id: 'zedactions.BufferSearchDeploy', builder: build_buffer_search_deploy, schema: schema_buffer_search_deploy, aliases: []string{}, doc: ?string('Opens the buffer search interface with the specified configuration.') }
}

pub fn (action &SettingsProfileSelectorToggle) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &SettingsProfileSelectorToggle) partial_eq(other &gpuiactions.Action) bool {
	if other is SettingsProfileSelectorToggle { return true }
	return false
}

pub fn (action &SettingsProfileSelectorToggle) name() string {
	return 'settings_profile_selector::Toggle'
}

pub fn (action &SettingsProfileSelectorToggle) type_key() string {
	return 'zedactions.SettingsProfileSelectorToggle'
}

fn build_settings_profile_selector_toggle(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return SettingsProfileSelectorToggle{}
}

fn schema_settings_profile_selector_toggle(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_settings_profile_selector_toggle() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'settings_profile_selector::Toggle', type_id: 'zedactions.SettingsProfileSelectorToggle', builder: build_settings_profile_selector_toggle, schema: schema_settings_profile_selector_toggle, aliases: []string{}, doc: none }
}

pub fn (action &AgentSelectAgent) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentSelectAgent) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentSelectAgent { return action.agent == other.agent }
	return false
}

pub fn (action &AgentSelectAgent) name() string { return 'agent::SelectAgent' }

pub fn (action &AgentSelectAgent) type_key() string { return 'zedactions.AgentSelectAgent' }

fn build_agent_select_agent(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return agent_select_agent_from_json(&text)!
}

fn schema_agent_select_agent(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'AgentSelectAgent'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_agent_select_agent() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::SelectAgent', type_id: 'zedactions.AgentSelectAgent', builder: build_agent_select_agent, schema: schema_agent_select_agent, aliases: []string{}, doc: ?string('Selects the agent used for new threads in the agent panel, without\nopening the panel. The selected agent is launched the next time the\npanel is opened.') }
}

pub fn (action &AgentReviewBranchDiff) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentReviewBranchDiff) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentReviewBranchDiff {
		return action.diff_text == other.diff_text && action.base_ref == other.base_ref
	}
	return false
}

pub fn (action &AgentReviewBranchDiff) name() string { return 'agent::ReviewBranchDiff' }

pub fn (action &AgentReviewBranchDiff) type_key() string {
	return 'zedactions.AgentReviewBranchDiff'
}

fn build_agent_review_branch_diff(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return agent_review_branch_diff_from_json(&text)!
}

fn schema_agent_review_branch_diff(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'AgentReviewBranchDiff'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_agent_review_branch_diff() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ReviewBranchDiff', type_id: 'zedactions.AgentReviewBranchDiff', builder: build_agent_review_branch_diff, schema: schema_agent_review_branch_diff, aliases: []string{}, doc: ?string('Opens a new agent thread with the provided branch diff for review.') }
}

pub fn (action &AgentResolveConflictsWithAgent) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &AgentResolveConflictsWithAgent) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentResolveConflictsWithAgent { return action.conflicts == other.conflicts }
	return false
}

pub fn (action &AgentResolveConflictsWithAgent) name() string {
	return 'agent::ResolveConflictsWithAgent'
}

pub fn (action &AgentResolveConflictsWithAgent) type_key() string {
	return 'zedactions.AgentResolveConflictsWithAgent'
}

fn build_agent_resolve_conflicts_with_agent(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return agent_resolve_conflicts_with_agent_from_json(&text)!
}

fn schema_agent_resolve_conflicts_with_agent(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'AgentResolveConflictsWithAgent'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_agent_resolve_conflicts_with_agent() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ResolveConflictsWithAgent', type_id: 'zedactions.AgentResolveConflictsWithAgent', builder: build_agent_resolve_conflicts_with_agent, schema: schema_agent_resolve_conflicts_with_agent, aliases: []string{}, doc: ?string('Opens a new agent thread to resolve specific merge conflicts.') }
}

pub fn (action &AgentResolveConflictedFilesWithAgent) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &AgentResolveConflictedFilesWithAgent) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentResolveConflictedFilesWithAgent {
		return action.conflicted_file_paths == other.conflicted_file_paths
	}
	return false
}

pub fn (action &AgentResolveConflictedFilesWithAgent) name() string {
	return 'agent::ResolveConflictedFilesWithAgent'
}

pub fn (action &AgentResolveConflictedFilesWithAgent) type_key() string {
	return 'zedactions.AgentResolveConflictedFilesWithAgent'
}

fn build_agent_resolve_conflicted_files_with_agent(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return agent_resolve_conflicted_files_with_agent_from_json(&text)!
}

fn schema_agent_resolve_conflicted_files_with_agent(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'AgentResolveConflictedFilesWithAgent'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_agent_resolve_conflicted_files_with_agent() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ResolveConflictedFilesWithAgent', type_id: 'zedactions.AgentResolveConflictedFilesWithAgent', builder: build_agent_resolve_conflicted_files_with_agent, schema: schema_agent_resolve_conflicted_files_with_agent, aliases: []string{}, doc: ?string('Opens a new agent thread to resolve merge conflicts in the given file paths.') }
}

pub fn (action &AssistantInlineAssist) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AssistantInlineAssist) partial_eq(other &gpuiactions.Action) bool {
	if other is AssistantInlineAssist { return action.prompt == other.prompt }
	return false
}

pub fn (action &AssistantInlineAssist) name() string { return 'assistant::InlineAssist' }

pub fn (action &AssistantInlineAssist) type_key() string {
	return 'zedactions.AssistantInlineAssist'
}

fn build_assistant_inline_assist(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return assistant_inline_assist_from_json(&text)!
}

fn schema_assistant_inline_assist(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'AssistantInlineAssist'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_assistant_inline_assist() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'assistant::InlineAssist', type_id: 'zedactions.AssistantInlineAssist', builder: build_assistant_inline_assist, schema: schema_assistant_inline_assist, aliases: []string{}, doc: ?string('Deploys the assistant interface with the specified configuration.') }
}

pub fn (action &OpenRecent) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OpenRecent) partial_eq(other &gpuiactions.Action) bool {
	if other is OpenRecent { return action.create_new_window == other.create_new_window }
	return false
}

pub fn (action &OpenRecent) name() string { return 'projects::OpenRecent' }

pub fn (action &OpenRecent) type_key() string { return 'zedactions.OpenRecent' }

fn build_open_recent(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return open_recent_from_json(&text)!
}

fn schema_open_recent(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'OpenRecent'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_open_recent() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'projects::OpenRecent', type_id: 'zedactions.OpenRecent', builder: build_open_recent, schema: schema_open_recent, aliases: []string{}, doc: ?string('Opens the recent projects interface.') }
}

pub fn (action &OpenRemote) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OpenRemote) partial_eq(other &gpuiactions.Action) bool {
	if other is OpenRemote {
		return action.from_existing_connection == other.from_existing_connection && action.create_new_window == other.create_new_window
	}
	return false
}

pub fn (action &OpenRemote) name() string { return 'projects::OpenRemote' }

pub fn (action &OpenRemote) type_key() string { return 'zedactions.OpenRemote' }

fn build_open_remote(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return open_remote_from_json(&text)!
}

fn schema_open_remote(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'OpenRemote'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_open_remote() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'projects::OpenRemote', type_id: 'zedactions.OpenRemote', builder: build_open_remote, schema: schema_open_remote, aliases: []string{}, doc: ?string('Creates a project from a selected template.') }
}

pub fn (action &OpenDevContainer) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OpenDevContainer) partial_eq(other &gpuiactions.Action) bool {
	if other is OpenDevContainer { return true }
	return false
}

pub fn (action &OpenDevContainer) name() string { return 'projects::OpenDevContainer' }

pub fn (action &OpenDevContainer) type_key() string { return 'zedactions.OpenDevContainer' }

fn build_open_dev_container(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return OpenDevContainer{}
}

fn schema_open_dev_container(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_open_dev_container() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'projects::OpenDevContainer', type_id: 'zedactions.OpenDevContainer', builder: build_open_dev_container, schema: schema_open_dev_container, aliases: []string{}, doc: ?string('Opens the dev container connection modal.') }
}

pub fn (action &Rerun) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &Rerun) partial_eq(other &gpuiactions.Action) bool {
	if other is Rerun {
		return action.reevaluate_context == other.reevaluate_context && action.allow_concurrent_runs == other.allow_concurrent_runs && action.use_new_terminal == other.use_new_terminal && action.task_id == other.task_id
	}
	return false
}

pub fn (action &Rerun) name() string { return 'task::Rerun' }

pub fn (action &Rerun) type_key() string { return 'zedactions.Rerun' }

fn build_rerun(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return rerun_from_json(&text)!
}

fn schema_rerun(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'Rerun'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_rerun() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'task::Rerun', type_id: 'zedactions.Rerun', builder: build_rerun, schema: schema_rerun, aliases: []string{}, doc: ?string('Reruns the last task.') }
}

pub fn (action &WslActionsOpenFolderInWsl) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &WslActionsOpenFolderInWsl) partial_eq(other &gpuiactions.Action) bool {
	if other is WslActionsOpenFolderInWsl {
		return action.create_new_window == other.create_new_window
	}
	return false
}

pub fn (action &WslActionsOpenFolderInWsl) name() string { return 'projects::OpenFolderInWsl' }

pub fn (action &WslActionsOpenFolderInWsl) type_key() string {
	return 'zedactions.WslActionsOpenFolderInWsl'
}

fn build_wsl_actions_open_folder_in_wsl(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return wsl_actions_open_folder_in_wsl_from_json(&text)!
}

fn schema_wsl_actions_open_folder_in_wsl(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'WslActionsOpenFolderInWsl'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_wsl_actions_open_folder_in_wsl() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'projects::OpenFolderInWsl', type_id: 'zedactions.WslActionsOpenFolderInWsl', builder: build_wsl_actions_open_folder_in_wsl, schema: schema_wsl_actions_open_folder_in_wsl, aliases: []string{}, doc: ?string('Opens a folder inside Wsl.') }
}

pub fn (action &WslActionsOpenWsl) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &WslActionsOpenWsl) partial_eq(other &gpuiactions.Action) bool {
	if other is WslActionsOpenWsl { return action.create_new_window == other.create_new_window }
	return false
}

pub fn (action &WslActionsOpenWsl) name() string { return 'projects::OpenWsl' }

pub fn (action &WslActionsOpenWsl) type_key() string { return 'zedactions.WslActionsOpenWsl' }

fn build_wsl_actions_open_wsl(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return wsl_actions_open_wsl_from_json(&text)!
}

fn schema_wsl_actions_open_wsl(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'WslActionsOpenWsl'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_wsl_actions_open_wsl() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'projects::OpenWsl', type_id: 'zedactions.WslActionsOpenWsl', builder: build_wsl_actions_open_wsl, schema: schema_wsl_actions_open_wsl, aliases: []string{}, doc: ?string('Open a wsl distro.') }
}

pub fn (action &AgentsSidebarToggleThreadSwitcher) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &AgentsSidebarToggleThreadSwitcher) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentsSidebarToggleThreadSwitcher { return action.select_last == other.select_last }
	return false
}

pub fn (action &AgentsSidebarToggleThreadSwitcher) name() string {
	return 'agents_sidebar::ToggleThreadSwitcher'
}

pub fn (action &AgentsSidebarToggleThreadSwitcher) type_key() string {
	return 'zedactions.AgentsSidebarToggleThreadSwitcher'
}

fn build_agents_sidebar_toggle_thread_switcher(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return agents_sidebar_toggle_thread_switcher_from_json(&text)!
}

fn schema_agents_sidebar_toggle_thread_switcher(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'AgentsSidebarToggleThreadSwitcher'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_agents_sidebar_toggle_thread_switcher() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agents_sidebar::ToggleThreadSwitcher', type_id: 'zedactions.AgentsSidebarToggleThreadSwitcher', builder: build_agents_sidebar_toggle_thread_switcher, schema: schema_agents_sidebar_toggle_thread_switcher, aliases: []string{}, doc: ?string('Toggles the thread switcher popup when the sidebar is focused.') }
}

pub fn (action &ZedOpenSettings) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenSettings) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenSettings { return true }
	return false
}

pub fn (action &ZedOpenSettings) name() string { return 'zed::OpenSettings' }

pub fn (action &ZedOpenSettings) type_key() string { return 'zedactions.ZedOpenSettings' }

fn build_zed_open_settings(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenSettings{}
}

fn schema_zed_open_settings(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_settings() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenSettings', type_id: 'zedactions.ZedOpenSettings', builder: build_zed_open_settings, schema: schema_zed_open_settings, aliases: ['zed_actions::OpenSettingsEditor'], doc: ?string('Opens the settings editor.') }
}

pub fn (action &ZedOpenSettingsFile) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenSettingsFile) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenSettingsFile { return true }
	return false
}

pub fn (action &ZedOpenSettingsFile) name() string { return 'zed::OpenSettingsFile' }

pub fn (action &ZedOpenSettingsFile) type_key() string { return 'zedactions.ZedOpenSettingsFile' }

fn build_zed_open_settings_file(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenSettingsFile{}
}

fn schema_zed_open_settings_file(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_settings_file() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenSettingsFile', type_id: 'zedactions.ZedOpenSettingsFile', builder: build_zed_open_settings_file, schema: schema_zed_open_settings_file, aliases: ['zed_actions::OpenSettings'], doc: ?string('Opens the settings JSON file.') }
}

pub fn (action &ZedOpenProjectSettings) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenProjectSettings) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenProjectSettings { return true }
	return false
}

pub fn (action &ZedOpenProjectSettings) name() string { return 'zed::OpenProjectSettings' }

pub fn (action &ZedOpenProjectSettings) type_key() string {
	return 'zedactions.ZedOpenProjectSettings'
}

fn build_zed_open_project_settings(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenProjectSettings{}
}

fn schema_zed_open_project_settings(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_project_settings() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenProjectSettings', type_id: 'zedactions.ZedOpenProjectSettings', builder: build_zed_open_project_settings, schema: schema_zed_open_project_settings, aliases: ['zed_actions::OpenProjectSettings'], doc: ?string('Opens project-specific settings.') }
}

pub fn (action &ZedOpenProjectTasks) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenProjectTasks) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenProjectTasks { return true }
	return false
}

pub fn (action &ZedOpenProjectTasks) name() string { return 'zed::OpenProjectTasks' }

pub fn (action &ZedOpenProjectTasks) type_key() string { return 'zedactions.ZedOpenProjectTasks' }

fn build_zed_open_project_tasks(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenProjectTasks{}
}

fn schema_zed_open_project_tasks(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_project_tasks() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenProjectTasks', type_id: 'zedactions.ZedOpenProjectTasks', builder: build_zed_open_project_tasks, schema: schema_zed_open_project_tasks, aliases: []string{}, doc: ?string('Opens the project tasks configuration.') }
}

pub fn (action &ZedOpenWorktreeSetupTasks) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &ZedOpenWorktreeSetupTasks) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenWorktreeSetupTasks { return true }
	return false
}

pub fn (action &ZedOpenWorktreeSetupTasks) name() string { return 'zed::OpenWorktreeSetupTasks' }

pub fn (action &ZedOpenWorktreeSetupTasks) type_key() string {
	return 'zedactions.ZedOpenWorktreeSetupTasks'
}

fn build_zed_open_worktree_setup_tasks(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenWorktreeSetupTasks{}
}

fn schema_zed_open_worktree_setup_tasks(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_worktree_setup_tasks() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenWorktreeSetupTasks', type_id: 'zedactions.ZedOpenWorktreeSetupTasks', builder: build_zed_open_worktree_setup_tasks, schema: schema_zed_open_worktree_setup_tasks, aliases: []string{}, doc: ?string('Opens the project tasks configuration with worktree setup guidance.') }
}

pub fn (action &ZedOpenDefaultKeymap) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenDefaultKeymap) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenDefaultKeymap { return true }
	return false
}

pub fn (action &ZedOpenDefaultKeymap) name() string { return 'zed::OpenDefaultKeymap' }

pub fn (action &ZedOpenDefaultKeymap) type_key() string { return 'zedactions.ZedOpenDefaultKeymap' }

fn build_zed_open_default_keymap(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenDefaultKeymap{}
}

fn schema_zed_open_default_keymap(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_default_keymap() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenDefaultKeymap', type_id: 'zedactions.ZedOpenDefaultKeymap', builder: build_zed_open_default_keymap, schema: schema_zed_open_default_keymap, aliases: []string{}, doc: ?string('Opens the default keymap file.') }
}

pub fn (action &ZedOpenKeymapFile) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenKeymapFile) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenKeymapFile { return true }
	return false
}

pub fn (action &ZedOpenKeymapFile) name() string { return 'zed::OpenKeymapFile' }

pub fn (action &ZedOpenKeymapFile) type_key() string { return 'zedactions.ZedOpenKeymapFile' }

fn build_zed_open_keymap_file(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenKeymapFile{}
}

fn schema_zed_open_keymap_file(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_keymap_file() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenKeymapFile', type_id: 'zedactions.ZedOpenKeymapFile', builder: build_zed_open_keymap_file, schema: schema_zed_open_keymap_file, aliases: ['zed_actions::OpenKeymap'], doc: ?string('Opens the user keymap file.') }
}

pub fn (action &ZedOpenKeymap) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenKeymap) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenKeymap { return true }
	return false
}

pub fn (action &ZedOpenKeymap) name() string { return 'zed::OpenKeymap' }

pub fn (action &ZedOpenKeymap) type_key() string { return 'zedactions.ZedOpenKeymap' }

fn build_zed_open_keymap(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenKeymap{}
}

fn schema_zed_open_keymap(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_keymap() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenKeymap', type_id: 'zedactions.ZedOpenKeymap', builder: build_zed_open_keymap, schema: schema_zed_open_keymap, aliases: ['zed_actions::OpenKeymapEditor'], doc: ?string('Opens the keymap editor.') }
}

pub fn (action &ZedOpenAccountSettings) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenAccountSettings) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenAccountSettings { return true }
	return false
}

pub fn (action &ZedOpenAccountSettings) name() string { return 'zed::OpenAccountSettings' }

pub fn (action &ZedOpenAccountSettings) type_key() string {
	return 'zedactions.ZedOpenAccountSettings'
}

fn build_zed_open_account_settings(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenAccountSettings{}
}

fn schema_zed_open_account_settings(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_account_settings() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenAccountSettings', type_id: 'zedactions.ZedOpenAccountSettings', builder: build_zed_open_account_settings, schema: schema_zed_open_account_settings, aliases: []string{}, doc: ?string('Opens account settings.') }
}

pub fn (action &ZedOpenServerSettings) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenServerSettings) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenServerSettings { return true }
	return false
}

pub fn (action &ZedOpenServerSettings) name() string { return 'zed::OpenServerSettings' }

pub fn (action &ZedOpenServerSettings) type_key() string {
	return 'zedactions.ZedOpenServerSettings'
}

fn build_zed_open_server_settings(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenServerSettings{}
}

fn schema_zed_open_server_settings(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_server_settings() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenServerSettings', type_id: 'zedactions.ZedOpenServerSettings', builder: build_zed_open_server_settings, schema: schema_zed_open_server_settings, aliases: []string{}, doc: ?string('Opens server settings.') }
}

pub fn (action &ZedQuit) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedQuit) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedQuit { return true }
	return false
}

pub fn (action &ZedQuit) name() string { return 'zed::Quit' }

pub fn (action &ZedQuit) type_key() string { return 'zedactions.ZedQuit' }

fn build_zed_quit(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedQuit{}
}

fn schema_zed_quit(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_quit() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::Quit', type_id: 'zedactions.ZedQuit', builder: build_zed_quit, schema: schema_zed_quit, aliases: []string{}, doc: ?string('Quits the application.') }
}

pub fn (action &ZedAbout) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedAbout) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedAbout { return true }
	return false
}

pub fn (action &ZedAbout) name() string { return 'zed::About' }

pub fn (action &ZedAbout) type_key() string { return 'zedactions.ZedAbout' }

fn build_zed_about(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedAbout{}
}

fn schema_zed_about(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_about() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::About', type_id: 'zedactions.ZedAbout', builder: build_zed_about, schema: schema_zed_about, aliases: []string{}, doc: ?string('Shows information about Zed.') }
}

pub fn (action &ZedOpenDocs) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenDocs) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenDocs { return true }
	return false
}

pub fn (action &ZedOpenDocs) name() string { return 'zed::OpenDocs' }

pub fn (action &ZedOpenDocs) type_key() string { return 'zedactions.ZedOpenDocs' }

fn build_zed_open_docs(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenDocs{}
}

fn schema_zed_open_docs(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_docs() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenDocs', type_id: 'zedactions.ZedOpenDocs', builder: build_zed_open_docs, schema: schema_zed_open_docs, aliases: []string{}, doc: ?string('Opens the documentation website.') }
}

pub fn (action &ZedOpenLicenses) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenLicenses) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenLicenses { return true }
	return false
}

pub fn (action &ZedOpenLicenses) name() string { return 'zed::OpenLicenses' }

pub fn (action &ZedOpenLicenses) type_key() string { return 'zedactions.ZedOpenLicenses' }

fn build_zed_open_licenses(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenLicenses{}
}

fn schema_zed_open_licenses(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_licenses() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenLicenses', type_id: 'zedactions.ZedOpenLicenses', builder: build_zed_open_licenses, schema: schema_zed_open_licenses, aliases: []string{}, doc: ?string('Views open source licenses.') }
}

pub fn (action &ZedOpenStatusPage) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenStatusPage) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenStatusPage { return true }
	return false
}

pub fn (action &ZedOpenStatusPage) name() string { return 'zed::OpenStatusPage' }

pub fn (action &ZedOpenStatusPage) type_key() string { return 'zedactions.ZedOpenStatusPage' }

fn build_zed_open_status_page(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenStatusPage{}
}

fn schema_zed_open_status_page(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_status_page() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenStatusPage', type_id: 'zedactions.ZedOpenStatusPage', builder: build_zed_open_status_page, schema: schema_zed_open_status_page, aliases: []string{}, doc: ?string('Opens the Zed status page.') }
}

pub fn (action &ZedGetMerch) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedGetMerch) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedGetMerch { return true }
	return false
}

pub fn (action &ZedGetMerch) name() string { return 'zed::GetMerch' }

pub fn (action &ZedGetMerch) type_key() string { return 'zedactions.ZedGetMerch' }

fn build_zed_get_merch(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedGetMerch{}
}

fn schema_zed_get_merch(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_get_merch() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::GetMerch', type_id: 'zedactions.ZedGetMerch', builder: build_zed_get_merch, schema: schema_zed_get_merch, aliases: []string{}, doc: ?string('Opens the Zed merch store.') }
}

pub fn (action &ZedOpenTelemetryLog) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenTelemetryLog) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenTelemetryLog { return true }
	return false
}

pub fn (action &ZedOpenTelemetryLog) name() string { return 'zed::OpenTelemetryLog' }

pub fn (action &ZedOpenTelemetryLog) type_key() string { return 'zedactions.ZedOpenTelemetryLog' }

fn build_zed_open_telemetry_log(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenTelemetryLog{}
}

fn schema_zed_open_telemetry_log(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_telemetry_log() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenTelemetryLog', type_id: 'zedactions.ZedOpenTelemetryLog', builder: build_zed_open_telemetry_log, schema: schema_zed_open_telemetry_log, aliases: []string{}, doc: ?string('Opens the telemetry log.') }
}

pub fn (action &ZedOpenPerformanceProfiler) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &ZedOpenPerformanceProfiler) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenPerformanceProfiler { return true }
	return false
}

pub fn (action &ZedOpenPerformanceProfiler) name() string { return 'zed::OpenPerformanceProfiler' }

pub fn (action &ZedOpenPerformanceProfiler) type_key() string {
	return 'zedactions.ZedOpenPerformanceProfiler'
}

fn build_zed_open_performance_profiler(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenPerformanceProfiler{}
}

fn schema_zed_open_performance_profiler(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_performance_profiler() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenPerformanceProfiler', type_id: 'zedactions.ZedOpenPerformanceProfiler', builder: build_zed_open_performance_profiler, schema: schema_zed_open_performance_profiler, aliases: []string{}, doc: ?string('Opens the performance profiler.') }
}

pub fn (action &ZedOpenOnboarding) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ZedOpenOnboarding) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedOpenOnboarding { return true }
	return false
}

pub fn (action &ZedOpenOnboarding) name() string { return 'zed::OpenOnboarding' }

pub fn (action &ZedOpenOnboarding) type_key() string { return 'zedactions.ZedOpenOnboarding' }

fn build_zed_open_onboarding(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedOpenOnboarding{}
}

fn schema_zed_open_onboarding(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_open_onboarding() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::OpenOnboarding', type_id: 'zedactions.ZedOpenOnboarding', builder: build_zed_open_onboarding, schema: schema_zed_open_onboarding, aliases: []string{}, doc: ?string('Opens the onboarding view.') }
}

pub fn (action &ZedShowUpdateNotification) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &ZedShowUpdateNotification) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedShowUpdateNotification { return true }
	return false
}

pub fn (action &ZedShowUpdateNotification) name() string { return 'zed::ShowUpdateNotification' }

pub fn (action &ZedShowUpdateNotification) type_key() string {
	return 'zedactions.ZedShowUpdateNotification'
}

fn build_zed_show_update_notification(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedShowUpdateNotification{}
}

fn schema_zed_show_update_notification(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_show_update_notification() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed::ShowUpdateNotification', type_id: 'zedactions.ZedShowUpdateNotification', builder: build_zed_show_update_notification, schema: schema_zed_show_update_notification, aliases: []string{}, doc: ?string('Shows the auto-update notification for testing.') }
}

pub fn (action &EditorMoveUp) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &EditorMoveUp) partial_eq(other &gpuiactions.Action) bool {
	if other is EditorMoveUp { return true }
	return false
}

pub fn (action &EditorMoveUp) name() string { return 'editor::MoveUp' }

pub fn (action &EditorMoveUp) type_key() string { return 'zedactions.EditorMoveUp' }

fn build_editor_move_up(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return EditorMoveUp{}
}

fn schema_editor_move_up(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_editor_move_up() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'editor::MoveUp', type_id: 'zedactions.EditorMoveUp', builder: build_editor_move_up, schema: schema_editor_move_up, aliases: []string{}, doc: ?string('Moves cursor up.') }
}

pub fn (action &EditorMoveDown) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &EditorMoveDown) partial_eq(other &gpuiactions.Action) bool {
	if other is EditorMoveDown { return true }
	return false
}

pub fn (action &EditorMoveDown) name() string { return 'editor::MoveDown' }

pub fn (action &EditorMoveDown) type_key() string { return 'zedactions.EditorMoveDown' }

fn build_editor_move_down(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return EditorMoveDown{}
}

fn schema_editor_move_down(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_editor_move_down() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'editor::MoveDown', type_id: 'zedactions.EditorMoveDown', builder: build_editor_move_down, schema: schema_editor_move_down, aliases: []string{}, doc: ?string('Moves cursor down.') }
}

pub fn (action &EditorRevealInFileManager) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &EditorRevealInFileManager) partial_eq(other &gpuiactions.Action) bool {
	if other is EditorRevealInFileManager { return true }
	return false
}

pub fn (action &EditorRevealInFileManager) name() string { return 'editor::RevealInFileManager' }

pub fn (action &EditorRevealInFileManager) type_key() string {
	return 'zedactions.EditorRevealInFileManager'
}

fn build_editor_reveal_in_file_manager(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return EditorRevealInFileManager{}
}

fn schema_editor_reveal_in_file_manager(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_editor_reveal_in_file_manager() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'editor::RevealInFileManager', type_id: 'zedactions.EditorRevealInFileManager', builder: build_editor_reveal_in_file_manager, schema: schema_editor_reveal_in_file_manager, aliases: []string{}, doc: ?string('Reveals the current file in the system file manager.') }
}

pub fn (action &DevToggleInspector) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &DevToggleInspector) partial_eq(other &gpuiactions.Action) bool {
	if other is DevToggleInspector { return true }
	return false
}

pub fn (action &DevToggleInspector) name() string { return 'dev::ToggleInspector' }

pub fn (action &DevToggleInspector) type_key() string { return 'zedactions.DevToggleInspector' }

fn build_dev_toggle_inspector(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DevToggleInspector{}
}

fn schema_dev_toggle_inspector(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_dev_toggle_inspector() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'dev::ToggleInspector', type_id: 'zedactions.DevToggleInspector', builder: build_dev_toggle_inspector, schema: schema_dev_toggle_inspector, aliases: []string{}, doc: ?string('Toggles the developer inspector for debugging UI elements.') }
}

pub fn (action &DevToggleFpsOverlay) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &DevToggleFpsOverlay) partial_eq(other &gpuiactions.Action) bool {
	if other is DevToggleFpsOverlay { return true }
	return false
}

pub fn (action &DevToggleFpsOverlay) name() string { return 'dev::ToggleFpsOverlay' }

pub fn (action &DevToggleFpsOverlay) type_key() string { return 'zedactions.DevToggleFpsOverlay' }

fn build_dev_toggle_fps_overlay(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DevToggleFpsOverlay{}
}

fn schema_dev_toggle_fps_overlay(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_dev_toggle_fps_overlay() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'dev::ToggleFpsOverlay', type_id: 'zedactions.DevToggleFpsOverlay', builder: build_dev_toggle_fps_overlay, schema: schema_dev_toggle_fps_overlay, aliases: []string{}, doc: ?string('Cycles the debug frame-time overlay between hidden, current\nframe-time, and detailed frame-time statistics.') }
}

pub fn (action &DevResetFrameOverlayStats) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &DevResetFrameOverlayStats) partial_eq(other &gpuiactions.Action) bool {
	if other is DevResetFrameOverlayStats { return true }
	return false
}

pub fn (action &DevResetFrameOverlayStats) name() string { return 'dev::ResetFrameOverlayStats' }

pub fn (action &DevResetFrameOverlayStats) type_key() string {
	return 'zedactions.DevResetFrameOverlayStats'
}

fn build_dev_reset_frame_overlay_stats(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DevResetFrameOverlayStats{}
}

fn schema_dev_reset_frame_overlay_stats(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_dev_reset_frame_overlay_stats() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'dev::ResetFrameOverlayStats', type_id: 'zedactions.DevResetFrameOverlayStats', builder: build_dev_reset_frame_overlay_stats, schema: schema_dev_reset_frame_overlay_stats, aliases: []string{}, doc: ?string("Resets the debug frame-time overlay's statistics, except for the\ntotal frame count.") }
}

pub fn (action &DevOpenKeyContextView) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &DevOpenKeyContextView) partial_eq(other &gpuiactions.Action) bool {
	if other is DevOpenKeyContextView { return true }
	return false
}

pub fn (action &DevOpenKeyContextView) name() string { return 'dev::OpenKeyContextView' }

pub fn (action &DevOpenKeyContextView) type_key() string {
	return 'zedactions.DevOpenKeyContextView'
}

fn build_dev_open_key_context_view(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DevOpenKeyContextView{}
}

fn schema_dev_open_key_context_view(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_dev_open_key_context_view() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'dev::OpenKeyContextView', type_id: 'zedactions.DevOpenKeyContextView', builder: build_dev_open_key_context_view, schema: schema_dev_open_key_context_view, aliases: []string{}, doc: ?string('Opens the key context view for debugging keybindings.') }
}

pub fn (action &RemoteDebugSimulateDisconnect) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &RemoteDebugSimulateDisconnect) partial_eq(other &gpuiactions.Action) bool {
	if other is RemoteDebugSimulateDisconnect { return true }
	return false
}

pub fn (action &RemoteDebugSimulateDisconnect) name() string {
	return 'remote_debug::SimulateDisconnect'
}

pub fn (action &RemoteDebugSimulateDisconnect) type_key() string {
	return 'zedactions.RemoteDebugSimulateDisconnect'
}

fn build_remote_debug_simulate_disconnect(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return RemoteDebugSimulateDisconnect{}
}

fn schema_remote_debug_simulate_disconnect(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_remote_debug_simulate_disconnect() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'remote_debug::SimulateDisconnect', type_id: 'zedactions.RemoteDebugSimulateDisconnect', builder: build_remote_debug_simulate_disconnect, schema: schema_remote_debug_simulate_disconnect, aliases: []string{}, doc: ?string('Simulates a disconnection from the remote server for testing purposes.\nThis will trigger the reconnection logic.') }
}

pub fn (action &RemoteDebugSimulateTimeout) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &RemoteDebugSimulateTimeout) partial_eq(other &gpuiactions.Action) bool {
	if other is RemoteDebugSimulateTimeout { return true }
	return false
}

pub fn (action &RemoteDebugSimulateTimeout) name() string { return 'remote_debug::SimulateTimeout' }

pub fn (action &RemoteDebugSimulateTimeout) type_key() string {
	return 'zedactions.RemoteDebugSimulateTimeout'
}

fn build_remote_debug_simulate_timeout(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return RemoteDebugSimulateTimeout{}
}

fn schema_remote_debug_simulate_timeout(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_remote_debug_simulate_timeout() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'remote_debug::SimulateTimeout', type_id: 'zedactions.RemoteDebugSimulateTimeout', builder: build_remote_debug_simulate_timeout, schema: schema_remote_debug_simulate_timeout, aliases: []string{}, doc: ?string('Simulates a timeout/slow connection to the remote server for testing purposes.\nThis will cause heartbeat failures and trigger reconnection.') }
}

pub fn (action &RemoteDebugSimulateTimeoutExhausted) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &RemoteDebugSimulateTimeoutExhausted) partial_eq(other &gpuiactions.Action) bool {
	if other is RemoteDebugSimulateTimeoutExhausted { return true }
	return false
}

pub fn (action &RemoteDebugSimulateTimeoutExhausted) name() string {
	return 'remote_debug::SimulateTimeoutExhausted'
}

pub fn (action &RemoteDebugSimulateTimeoutExhausted) type_key() string {
	return 'zedactions.RemoteDebugSimulateTimeoutExhausted'
}

fn build_remote_debug_simulate_timeout_exhausted(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return RemoteDebugSimulateTimeoutExhausted{}
}

fn schema_remote_debug_simulate_timeout_exhausted(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_remote_debug_simulate_timeout_exhausted() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'remote_debug::SimulateTimeoutExhausted', type_id: 'zedactions.RemoteDebugSimulateTimeoutExhausted', builder: build_remote_debug_simulate_timeout_exhausted, schema: schema_remote_debug_simulate_timeout_exhausted, aliases: []string{}, doc: ?string('Simulates a timeout/slow connection to the remote server for testing purposes.\nThis will cause heartbeat failures and attempting a reconnection while having exhausted all attempts.') }
}

pub fn (action &WorkspaceCopyPath) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &WorkspaceCopyPath) partial_eq(other &gpuiactions.Action) bool {
	if other is WorkspaceCopyPath { return true }
	return false
}

pub fn (action &WorkspaceCopyPath) name() string { return 'workspace::CopyPath' }

pub fn (action &WorkspaceCopyPath) type_key() string { return 'zedactions.WorkspaceCopyPath' }

fn build_workspace_copy_path(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return WorkspaceCopyPath{}
}

fn schema_workspace_copy_path(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_workspace_copy_path() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'workspace::CopyPath', type_id: 'zedactions.WorkspaceCopyPath', builder: build_workspace_copy_path, schema: schema_workspace_copy_path, aliases: [
		'editor::CopyPath',
		'outline_panel::CopyPath',
		'project_panel::CopyPath',
	], doc: none }
}

pub fn (action &WorkspaceCopyRelativePath) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &WorkspaceCopyRelativePath) partial_eq(other &gpuiactions.Action) bool {
	if other is WorkspaceCopyRelativePath { return true }
	return false
}

pub fn (action &WorkspaceCopyRelativePath) name() string { return 'workspace::CopyRelativePath' }

pub fn (action &WorkspaceCopyRelativePath) type_key() string {
	return 'zedactions.WorkspaceCopyRelativePath'
}

fn build_workspace_copy_relative_path(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return WorkspaceCopyRelativePath{}
}

fn schema_workspace_copy_relative_path(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_workspace_copy_relative_path() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'workspace::CopyRelativePath', type_id: 'zedactions.WorkspaceCopyRelativePath', builder: build_workspace_copy_relative_path, schema: schema_workspace_copy_relative_path, aliases: [
		'editor::CopyRelativePath',
		'outline_panel::CopyRelativePath',
		'project_panel::CopyRelativePath',
	], doc: none }
}

pub fn (action &WorkspaceOpenWithSystem) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &WorkspaceOpenWithSystem) partial_eq(other &gpuiactions.Action) bool {
	if other is WorkspaceOpenWithSystem { return true }
	return false
}

pub fn (action &WorkspaceOpenWithSystem) name() string { return 'workspace::OpenWithSystem' }

pub fn (action &WorkspaceOpenWithSystem) type_key() string {
	return 'zedactions.WorkspaceOpenWithSystem'
}

fn build_workspace_open_with_system(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return WorkspaceOpenWithSystem{}
}

fn schema_workspace_open_with_system(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_workspace_open_with_system() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'workspace::OpenWithSystem', type_id: 'zedactions.WorkspaceOpenWithSystem', builder: build_workspace_open_with_system, schema: schema_workspace_open_with_system, aliases: ['project_panel::OpenWithSystem'], doc: ?string("Opens the selected file with the system's default application.") }
}

pub fn (action &GitCheckoutBranch) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitCheckoutBranch) partial_eq(other &gpuiactions.Action) bool {
	if other is GitCheckoutBranch { return true }
	return false
}

pub fn (action &GitCheckoutBranch) name() string { return 'git::CheckoutBranch' }

pub fn (action &GitCheckoutBranch) type_key() string { return 'zedactions.GitCheckoutBranch' }

fn build_git_checkout_branch(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitCheckoutBranch{}
}

fn schema_git_checkout_branch(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_checkout_branch() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::CheckoutBranch', type_id: 'zedactions.GitCheckoutBranch', builder: build_git_checkout_branch, schema: schema_git_checkout_branch, aliases: []string{}, doc: ?string('Checks out a different git branch.') }
}

pub fn (action &GitSwitch) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitSwitch) partial_eq(other &gpuiactions.Action) bool {
	if other is GitSwitch { return true }
	return false
}

pub fn (action &GitSwitch) name() string { return 'git::Switch' }

pub fn (action &GitSwitch) type_key() string { return 'zedactions.GitSwitch' }

fn build_git_switch(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitSwitch{}
}

fn schema_git_switch(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_switch() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::Switch', type_id: 'zedactions.GitSwitch', builder: build_git_switch, schema: schema_git_switch, aliases: []string{}, doc: ?string('Switches to a different git branch.') }
}

pub fn (action &GitSelectRepo) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitSelectRepo) partial_eq(other &gpuiactions.Action) bool {
	if other is GitSelectRepo { return true }
	return false
}

pub fn (action &GitSelectRepo) name() string { return 'git::SelectRepo' }

pub fn (action &GitSelectRepo) type_key() string { return 'zedactions.GitSelectRepo' }

fn build_git_select_repo(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitSelectRepo{}
}

fn schema_git_select_repo(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_select_repo() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::SelectRepo', type_id: 'zedactions.GitSelectRepo', builder: build_git_select_repo, schema: schema_git_select_repo, aliases: []string{}, doc: ?string('Selects a different repository.') }
}

pub fn (action &GitCreateRemote) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitCreateRemote) partial_eq(other &gpuiactions.Action) bool {
	if other is GitCreateRemote { return true }
	return false
}

pub fn (action &GitCreateRemote) name() string { return 'git::CreateRemote' }

pub fn (action &GitCreateRemote) type_key() string { return 'zedactions.GitCreateRemote' }

fn build_git_create_remote(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitCreateRemote{}
}

fn schema_git_create_remote(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_create_remote() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::CreateRemote', type_id: 'zedactions.GitCreateRemote', builder: build_git_create_remote, schema: schema_git_create_remote, aliases: []string{}, doc: ?string('Create a git remote.') }
}

pub fn (action &GitBranch) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitBranch) partial_eq(other &gpuiactions.Action) bool {
	if other is GitBranch { return true }
	return false
}

pub fn (action &GitBranch) name() string { return 'git::Branch' }

pub fn (action &GitBranch) type_key() string { return 'zedactions.GitBranch' }

fn build_git_branch(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitBranch{}
}

fn schema_git_branch(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_branch() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::Branch', type_id: 'zedactions.GitBranch', builder: build_git_branch, schema: schema_git_branch, aliases: ['branches::OpenRecent'], doc: ?string('Opens the git branch selector.') }
}

pub fn (action &GitViewUncommittedChanges) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &GitViewUncommittedChanges) partial_eq(other &gpuiactions.Action) bool {
	if other is GitViewUncommittedChanges { return true }
	return false
}

pub fn (action &GitViewUncommittedChanges) name() string { return 'git::ViewUncommittedChanges' }

pub fn (action &GitViewUncommittedChanges) type_key() string {
	return 'zedactions.GitViewUncommittedChanges'
}

fn build_git_view_uncommitted_changes(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitViewUncommittedChanges{}
}

fn schema_git_view_uncommitted_changes(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_view_uncommitted_changes() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::ViewUncommittedChanges', type_id: 'zedactions.GitViewUncommittedChanges', builder: build_git_view_uncommitted_changes, schema: schema_git_view_uncommitted_changes, aliases: []string{}, doc: ?string('Shows uncommitted changes across the project.') }
}

pub fn (action &GitViewUnstagedChanges) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitViewUnstagedChanges) partial_eq(other &gpuiactions.Action) bool {
	if other is GitViewUnstagedChanges { return true }
	return false
}

pub fn (action &GitViewUnstagedChanges) name() string { return 'git::ViewUnstagedChanges' }

pub fn (action &GitViewUnstagedChanges) type_key() string {
	return 'zedactions.GitViewUnstagedChanges'
}

fn build_git_view_unstaged_changes(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitViewUnstagedChanges{}
}

fn schema_git_view_unstaged_changes(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_view_unstaged_changes() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::ViewUnstagedChanges', type_id: 'zedactions.GitViewUnstagedChanges', builder: build_git_view_unstaged_changes, schema: schema_git_view_unstaged_changes, aliases: []string{}, doc: ?string('Shows unstaged changes across the project.') }
}

pub fn (action &GitViewStagedChanges) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitViewStagedChanges) partial_eq(other &gpuiactions.Action) bool {
	if other is GitViewStagedChanges { return true }
	return false
}

pub fn (action &GitViewStagedChanges) name() string { return 'git::ViewStagedChanges' }

pub fn (action &GitViewStagedChanges) type_key() string { return 'zedactions.GitViewStagedChanges' }

fn build_git_view_staged_changes(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitViewStagedChanges{}
}

fn schema_git_view_staged_changes(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_view_staged_changes() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::ViewStagedChanges', type_id: 'zedactions.GitViewStagedChanges', builder: build_git_view_staged_changes, schema: schema_git_view_staged_changes, aliases: []string{}, doc: ?string('Shows staged changes across the project.') }
}

pub fn (action &GitViewStash) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitViewStash) partial_eq(other &gpuiactions.Action) bool {
	if other is GitViewStash { return true }
	return false
}

pub fn (action &GitViewStash) name() string { return 'git::ViewStash' }

pub fn (action &GitViewStash) type_key() string { return 'zedactions.GitViewStash' }

fn build_git_view_stash(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitViewStash{}
}

fn schema_git_view_stash(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_view_stash() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::ViewStash', type_id: 'zedactions.GitViewStash', builder: build_git_view_stash, schema: schema_git_view_stash, aliases: []string{}, doc: ?string('Opens the git stash selector.') }
}

pub fn (action &GitWorktree) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitWorktree) partial_eq(other &gpuiactions.Action) bool {
	if other is GitWorktree { return true }
	return false
}

pub fn (action &GitWorktree) name() string { return 'git::Worktree' }

pub fn (action &GitWorktree) type_key() string { return 'zedactions.GitWorktree' }

fn build_git_worktree(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitWorktree{}
}

fn schema_git_worktree(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_worktree() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::Worktree', type_id: 'zedactions.GitWorktree', builder: build_git_worktree, schema: schema_git_worktree, aliases: []string{}, doc: ?string('Opens the git worktree selector.') }
}

pub fn (action &GitCreatePullRequest) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitCreatePullRequest) partial_eq(other &gpuiactions.Action) bool {
	if other is GitCreatePullRequest { return true }
	return false
}

pub fn (action &GitCreatePullRequest) name() string { return 'git::CreatePullRequest' }

pub fn (action &GitCreatePullRequest) type_key() string { return 'zedactions.GitCreatePullRequest' }

fn build_git_create_pull_request(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitCreatePullRequest{}
}

fn schema_git_create_pull_request(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_create_pull_request() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git::CreatePullRequest', type_id: 'zedactions.GitCreatePullRequest', builder: build_git_create_pull_request, schema: schema_git_create_pull_request, aliases: []string{}, doc: ?string('Creates a pull request for the current branch.') }
}

pub fn (action &ToastRunAction) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ToastRunAction) partial_eq(other &gpuiactions.Action) bool {
	if other is ToastRunAction { return true }
	return false
}

pub fn (action &ToastRunAction) name() string { return 'toast::RunAction' }

pub fn (action &ToastRunAction) type_key() string { return 'zedactions.ToastRunAction' }

fn build_toast_run_action(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ToastRunAction{}
}

fn schema_toast_run_action(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_toast_run_action() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'toast::RunAction', type_id: 'zedactions.ToastRunAction', builder: build_toast_run_action, schema: schema_toast_run_action, aliases: []string{}, doc: ?string('Runs the action associated with a toast notification.') }
}

pub fn (action &CommandPaletteToggle) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &CommandPaletteToggle) partial_eq(other &gpuiactions.Action) bool {
	if other is CommandPaletteToggle { return true }
	return false
}

pub fn (action &CommandPaletteToggle) name() string { return 'command_palette::Toggle' }

pub fn (action &CommandPaletteToggle) type_key() string { return 'zedactions.CommandPaletteToggle' }

fn build_command_palette_toggle(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return CommandPaletteToggle{}
}

fn schema_command_palette_toggle(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_command_palette_toggle() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'command_palette::Toggle', type_id: 'zedactions.CommandPaletteToggle', builder: build_command_palette_toggle, schema: schema_command_palette_toggle, aliases: []string{}, doc: ?string('Toggles the command palette.') }
}

pub fn (action &TextFinderToggle) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &TextFinderToggle) partial_eq(other &gpuiactions.Action) bool {
	if other is TextFinderToggle { return true }
	return false
}

pub fn (action &TextFinderToggle) name() string { return 'text_finder::Toggle' }

pub fn (action &TextFinderToggle) type_key() string { return 'zedactions.TextFinderToggle' }

fn build_text_finder_toggle(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return TextFinderToggle{}
}

fn schema_text_finder_toggle(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_text_finder_toggle() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'text_finder::Toggle', type_id: 'zedactions.TextFinderToggle', builder: build_text_finder_toggle, schema: schema_text_finder_toggle, aliases: []string{}, doc: ?string('Opens the Project Search Picker.') }
}

pub fn (action &ProjectPanelToggle) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ProjectPanelToggle) partial_eq(other &gpuiactions.Action) bool {
	if other is ProjectPanelToggle { return true }
	return false
}

pub fn (action &ProjectPanelToggle) name() string { return 'project_panel::Toggle' }

pub fn (action &ProjectPanelToggle) type_key() string { return 'zedactions.ProjectPanelToggle' }

fn build_project_panel_toggle(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ProjectPanelToggle{}
}

fn schema_project_panel_toggle(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_project_panel_toggle() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'project_panel::Toggle', type_id: 'zedactions.ProjectPanelToggle', builder: build_project_panel_toggle, schema: schema_project_panel_toggle, aliases: []string{}, doc: ?string('Toggles the project panel.') }
}

pub fn (action &ProjectPanelToggleFocus) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ProjectPanelToggleFocus) partial_eq(other &gpuiactions.Action) bool {
	if other is ProjectPanelToggleFocus { return true }
	return false
}

pub fn (action &ProjectPanelToggleFocus) name() string { return 'project_panel::ToggleFocus' }

pub fn (action &ProjectPanelToggleFocus) type_key() string {
	return 'zedactions.ProjectPanelToggleFocus'
}

fn build_project_panel_toggle_focus(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ProjectPanelToggleFocus{}
}

fn schema_project_panel_toggle_focus(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_project_panel_toggle_focus() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'project_panel::ToggleFocus', type_id: 'zedactions.ProjectPanelToggleFocus', builder: build_project_panel_toggle_focus, schema: schema_project_panel_toggle_focus, aliases: []string{}, doc: ?string('Toggles focus on the project panel.') }
}

pub fn (action &FeedbackEmailZed) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &FeedbackEmailZed) partial_eq(other &gpuiactions.Action) bool {
	if other is FeedbackEmailZed { return true }
	return false
}

pub fn (action &FeedbackEmailZed) name() string { return 'feedback::EmailZed' }

pub fn (action &FeedbackEmailZed) type_key() string { return 'zedactions.FeedbackEmailZed' }

fn build_feedback_email_zed(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return FeedbackEmailZed{}
}

fn schema_feedback_email_zed(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_feedback_email_zed() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'feedback::EmailZed', type_id: 'zedactions.FeedbackEmailZed', builder: build_feedback_email_zed, schema: schema_feedback_email_zed, aliases: []string{}, doc: ?string('Opens email client to send feedback to Zed support.') }
}

pub fn (action &FeedbackFileBugReport) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &FeedbackFileBugReport) partial_eq(other &gpuiactions.Action) bool {
	if other is FeedbackFileBugReport { return true }
	return false
}

pub fn (action &FeedbackFileBugReport) name() string { return 'feedback::FileBugReport' }

pub fn (action &FeedbackFileBugReport) type_key() string {
	return 'zedactions.FeedbackFileBugReport'
}

fn build_feedback_file_bug_report(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return FeedbackFileBugReport{}
}

fn schema_feedback_file_bug_report(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_feedback_file_bug_report() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'feedback::FileBugReport', type_id: 'zedactions.FeedbackFileBugReport', builder: build_feedback_file_bug_report, schema: schema_feedback_file_bug_report, aliases: []string{}, doc: ?string('Opens the bug report form.') }
}

pub fn (action &FeedbackRequestFeature) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &FeedbackRequestFeature) partial_eq(other &gpuiactions.Action) bool {
	if other is FeedbackRequestFeature { return true }
	return false
}

pub fn (action &FeedbackRequestFeature) name() string { return 'feedback::RequestFeature' }

pub fn (action &FeedbackRequestFeature) type_key() string {
	return 'zedactions.FeedbackRequestFeature'
}

fn build_feedback_request_feature(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return FeedbackRequestFeature{}
}

fn schema_feedback_request_feature(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_feedback_request_feature() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'feedback::RequestFeature', type_id: 'zedactions.FeedbackRequestFeature', builder: build_feedback_request_feature, schema: schema_feedback_request_feature, aliases: []string{}, doc: ?string('Opens the feature request form.') }
}

pub fn (action &ThemeToggleMode) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &ThemeToggleMode) partial_eq(other &gpuiactions.Action) bool {
	if other is ThemeToggleMode { return true }
	return false
}

pub fn (action &ThemeToggleMode) name() string { return 'theme::ToggleMode' }

pub fn (action &ThemeToggleMode) type_key() string { return 'zedactions.ThemeToggleMode' }

fn build_theme_toggle_mode(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ThemeToggleMode{}
}

fn schema_theme_toggle_mode(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_theme_toggle_mode() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'theme::ToggleMode', type_id: 'zedactions.ThemeToggleMode', builder: build_theme_toggle_mode, schema: schema_theme_toggle_mode, aliases: []string{}, doc: none }
}

pub fn (action &SearchFocusSearch) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &SearchFocusSearch) partial_eq(other &gpuiactions.Action) bool {
	if other is SearchFocusSearch { return true }
	return false
}

pub fn (action &SearchFocusSearch) name() string { return 'search::FocusSearch' }

pub fn (action &SearchFocusSearch) type_key() string { return 'zedactions.SearchFocusSearch' }

fn build_search_focus_search(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return SearchFocusSearch{}
}

fn schema_search_focus_search(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_search_focus_search() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'search::FocusSearch', type_id: 'zedactions.SearchFocusSearch', builder: build_search_focus_search, schema: schema_search_focus_search, aliases: []string{}, doc: ?string('Focuses on the search input field.') }
}

pub fn (action &SearchSelectNextMatch) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &SearchSelectNextMatch) partial_eq(other &gpuiactions.Action) bool {
	if other is SearchSelectNextMatch { return true }
	return false
}

pub fn (action &SearchSelectNextMatch) name() string { return 'search::SelectNextMatch' }

pub fn (action &SearchSelectNextMatch) type_key() string {
	return 'zedactions.SearchSelectNextMatch'
}

fn build_search_select_next_match(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return SearchSelectNextMatch{}
}

fn schema_search_select_next_match(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_search_select_next_match() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'search::SelectNextMatch', type_id: 'zedactions.SearchSelectNextMatch', builder: build_search_select_next_match, schema: schema_search_select_next_match, aliases: []string{}, doc: ?string('Selects the next search match.') }
}

pub fn (action &SearchSelectPreviousMatch) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &SearchSelectPreviousMatch) partial_eq(other &gpuiactions.Action) bool {
	if other is SearchSelectPreviousMatch { return true }
	return false
}

pub fn (action &SearchSelectPreviousMatch) name() string { return 'search::SelectPreviousMatch' }

pub fn (action &SearchSelectPreviousMatch) type_key() string {
	return 'zedactions.SearchSelectPreviousMatch'
}

fn build_search_select_previous_match(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return SearchSelectPreviousMatch{}
}

fn schema_search_select_previous_match(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_search_select_previous_match() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'search::SelectPreviousMatch', type_id: 'zedactions.SearchSelectPreviousMatch', builder: build_search_select_previous_match, schema: schema_search_select_previous_match, aliases: []string{}, doc: ?string('Selects the previous search match.') }
}

pub fn (action &SearchToggleCaseSensitive) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &SearchToggleCaseSensitive) partial_eq(other &gpuiactions.Action) bool {
	if other is SearchToggleCaseSensitive { return true }
	return false
}

pub fn (action &SearchToggleCaseSensitive) name() string { return 'search::ToggleCaseSensitive' }

pub fn (action &SearchToggleCaseSensitive) type_key() string {
	return 'zedactions.SearchToggleCaseSensitive'
}

fn build_search_toggle_case_sensitive(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return SearchToggleCaseSensitive{}
}

fn schema_search_toggle_case_sensitive(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_search_toggle_case_sensitive() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'search::ToggleCaseSensitive', type_id: 'zedactions.SearchToggleCaseSensitive', builder: build_search_toggle_case_sensitive, schema: schema_search_toggle_case_sensitive, aliases: []string{}, doc: ?string('Toggles case-sensitive search.') }
}

pub fn (action &SearchToggleIncludeIgnored) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &SearchToggleIncludeIgnored) partial_eq(other &gpuiactions.Action) bool {
	if other is SearchToggleIncludeIgnored { return true }
	return false
}

pub fn (action &SearchToggleIncludeIgnored) name() string { return 'search::ToggleIncludeIgnored' }

pub fn (action &SearchToggleIncludeIgnored) type_key() string {
	return 'zedactions.SearchToggleIncludeIgnored'
}

fn build_search_toggle_include_ignored(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return SearchToggleIncludeIgnored{}
}

fn schema_search_toggle_include_ignored(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_search_toggle_include_ignored() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'search::ToggleIncludeIgnored', type_id: 'zedactions.SearchToggleIncludeIgnored', builder: build_search_toggle_include_ignored, schema: schema_search_toggle_include_ignored, aliases: []string{}, doc: ?string('Toggles searching in ignored files.') }
}

pub fn (action &BufferSearchDeployReplace) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &BufferSearchDeployReplace) partial_eq(other &gpuiactions.Action) bool {
	if other is BufferSearchDeployReplace { return true }
	return false
}

pub fn (action &BufferSearchDeployReplace) name() string { return 'buffer_search::DeployReplace' }

pub fn (action &BufferSearchDeployReplace) type_key() string {
	return 'zedactions.BufferSearchDeployReplace'
}

fn build_buffer_search_deploy_replace(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return BufferSearchDeployReplace{}
}

fn schema_buffer_search_deploy_replace(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_buffer_search_deploy_replace() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'buffer_search::DeployReplace', type_id: 'zedactions.BufferSearchDeployReplace', builder: build_buffer_search_deploy_replace, schema: schema_buffer_search_deploy_replace, aliases: []string{}, doc: ?string('Deploys the search and replace interface.') }
}

pub fn (action &BufferSearchDismiss) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &BufferSearchDismiss) partial_eq(other &gpuiactions.Action) bool {
	if other is BufferSearchDismiss { return true }
	return false
}

pub fn (action &BufferSearchDismiss) name() string { return 'buffer_search::Dismiss' }

pub fn (action &BufferSearchDismiss) type_key() string { return 'zedactions.BufferSearchDismiss' }

fn build_buffer_search_dismiss(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return BufferSearchDismiss{}
}

fn schema_buffer_search_dismiss(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_buffer_search_dismiss() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'buffer_search::Dismiss', type_id: 'zedactions.BufferSearchDismiss', builder: build_buffer_search_dismiss, schema: schema_buffer_search_dismiss, aliases: []string{}, doc: ?string('Dismisses the search bar.') }
}

pub fn (action &BufferSearchFocusEditor) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &BufferSearchFocusEditor) partial_eq(other &gpuiactions.Action) bool {
	if other is BufferSearchFocusEditor { return true }
	return false
}

pub fn (action &BufferSearchFocusEditor) name() string { return 'buffer_search::FocusEditor' }

pub fn (action &BufferSearchFocusEditor) type_key() string {
	return 'zedactions.BufferSearchFocusEditor'
}

fn build_buffer_search_focus_editor(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return BufferSearchFocusEditor{}
}

fn schema_buffer_search_focus_editor(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_buffer_search_focus_editor() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'buffer_search::FocusEditor', type_id: 'zedactions.BufferSearchFocusEditor', builder: build_buffer_search_focus_editor, schema: schema_buffer_search_focus_editor, aliases: []string{}, doc: ?string('Focuses back on the editor.') }
}

pub fn (action &BufferSearchUseSelectionForFind) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &BufferSearchUseSelectionForFind) partial_eq(other &gpuiactions.Action) bool {
	if other is BufferSearchUseSelectionForFind { return true }
	return false
}

pub fn (action &BufferSearchUseSelectionForFind) name() string {
	return 'buffer_search::UseSelectionForFind'
}

pub fn (action &BufferSearchUseSelectionForFind) type_key() string {
	return 'zedactions.BufferSearchUseSelectionForFind'
}

fn build_buffer_search_use_selection_for_find(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return BufferSearchUseSelectionForFind{}
}

fn schema_buffer_search_use_selection_for_find(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_buffer_search_use_selection_for_find() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'buffer_search::UseSelectionForFind', type_id: 'zedactions.BufferSearchUseSelectionForFind', builder: build_buffer_search_use_selection_for_find, schema: schema_buffer_search_use_selection_for_find, aliases: []string{}, doc: ?string('Sets the search query from the selection or word under cursor.') }
}

pub fn (action &AgentOpenSettings) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentOpenSettings) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentOpenSettings { return true }
	return false
}

pub fn (action &AgentOpenSettings) name() string { return 'agent::OpenSettings' }

pub fn (action &AgentOpenSettings) type_key() string { return 'zedactions.AgentOpenSettings' }

fn build_agent_open_settings(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentOpenSettings{}
}

fn schema_agent_open_settings(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_open_settings() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::OpenSettings', type_id: 'zedactions.AgentOpenSettings', builder: build_agent_open_settings, schema: schema_agent_open_settings, aliases: ['agent::OpenConfiguration'], doc: ?string('Opens the agent settings UI.') }
}

pub fn (action &AgentOpenOnboardingModal) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentOpenOnboardingModal) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentOpenOnboardingModal { return true }
	return false
}

pub fn (action &AgentOpenOnboardingModal) name() string { return 'agent::OpenOnboardingModal' }

pub fn (action &AgentOpenOnboardingModal) type_key() string {
	return 'zedactions.AgentOpenOnboardingModal'
}

fn build_agent_open_onboarding_modal(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentOpenOnboardingModal{}
}

fn schema_agent_open_onboarding_modal(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_open_onboarding_modal() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::OpenOnboardingModal', type_id: 'zedactions.AgentOpenOnboardingModal', builder: build_agent_open_onboarding_modal, schema: schema_agent_open_onboarding_modal, aliases: []string{}, doc: ?string('Opens the agent onboarding modal.') }
}

pub fn (action &AgentResetOnboarding) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentResetOnboarding) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentResetOnboarding { return true }
	return false
}

pub fn (action &AgentResetOnboarding) name() string { return 'agent::ResetOnboarding' }

pub fn (action &AgentResetOnboarding) type_key() string { return 'zedactions.AgentResetOnboarding' }

fn build_agent_reset_onboarding(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentResetOnboarding{}
}

fn schema_agent_reset_onboarding(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_reset_onboarding() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ResetOnboarding', type_id: 'zedactions.AgentResetOnboarding', builder: build_agent_reset_onboarding, schema: schema_agent_reset_onboarding, aliases: []string{}, doc: ?string('Resets the agent onboarding state.') }
}

pub fn (action &AgentChat) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentChat) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentChat { return true }
	return false
}

pub fn (action &AgentChat) name() string { return 'agent::Chat' }

pub fn (action &AgentChat) type_key() string { return 'zedactions.AgentChat' }

fn build_agent_chat(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentChat{}
}

fn schema_agent_chat(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_chat() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::Chat', type_id: 'zedactions.AgentChat', builder: build_agent_chat, schema: schema_agent_chat, aliases: []string{}, doc: ?string('Starts a chat conversation with the agent.') }
}

pub fn (action &AgentToggleModelSelector) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentToggleModelSelector) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentToggleModelSelector { return true }
	return false
}

pub fn (action &AgentToggleModelSelector) name() string { return 'agent::ToggleModelSelector' }

pub fn (action &AgentToggleModelSelector) type_key() string {
	return 'zedactions.AgentToggleModelSelector'
}

fn build_agent_toggle_model_selector(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentToggleModelSelector{}
}

fn schema_agent_toggle_model_selector(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_toggle_model_selector() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ToggleModelSelector', type_id: 'zedactions.AgentToggleModelSelector', builder: build_agent_toggle_model_selector, schema: schema_agent_toggle_model_selector, aliases: [
		'assistant::ToggleModelSelector',
		'assistant2::ToggleModelSelector',
	], doc: ?string('Toggles the language model selector dropdown.') }
}

pub fn (action &AgentCycleFavoriteModels) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentCycleFavoriteModels) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentCycleFavoriteModels { return true }
	return false
}

pub fn (action &AgentCycleFavoriteModels) name() string { return 'agent::CycleFavoriteModels' }

pub fn (action &AgentCycleFavoriteModels) type_key() string {
	return 'zedactions.AgentCycleFavoriteModels'
}

fn build_agent_cycle_favorite_models(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentCycleFavoriteModels{}
}

fn schema_agent_cycle_favorite_models(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_cycle_favorite_models() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::CycleFavoriteModels', type_id: 'zedactions.AgentCycleFavoriteModels', builder: build_agent_cycle_favorite_models, schema: schema_agent_cycle_favorite_models, aliases: []string{}, doc: ?string('Cycles through favorited models in the ACP model selector.') }
}

pub fn (action &AgentReauthenticateAgent) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentReauthenticateAgent) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentReauthenticateAgent { return true }
	return false
}

pub fn (action &AgentReauthenticateAgent) name() string { return 'agent::ReauthenticateAgent' }

pub fn (action &AgentReauthenticateAgent) type_key() string {
	return 'zedactions.AgentReauthenticateAgent'
}

fn build_agent_reauthenticate_agent(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentReauthenticateAgent{}
}

fn schema_agent_reauthenticate_agent(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_reauthenticate_agent() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ReauthenticateAgent', type_id: 'zedactions.AgentReauthenticateAgent', builder: build_agent_reauthenticate_agent, schema: schema_agent_reauthenticate_agent, aliases: []string{}, doc: ?string('Triggers re-authentication on Gemini') }
}

pub fn (action &AgentLogoutAgent) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentLogoutAgent) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentLogoutAgent { return true }
	return false
}

pub fn (action &AgentLogoutAgent) name() string { return 'agent::LogoutAgent' }

pub fn (action &AgentLogoutAgent) type_key() string { return 'zedactions.AgentLogoutAgent' }

fn build_agent_logout_agent(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentLogoutAgent{}
}

fn schema_agent_logout_agent(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_logout_agent() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::LogoutAgent', type_id: 'zedactions.AgentLogoutAgent', builder: build_agent_logout_agent, schema: schema_agent_logout_agent, aliases: []string{}, doc: ?string('Logs out of the current external agent') }
}

pub fn (action &AgentAddSelectionToThread) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &AgentAddSelectionToThread) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentAddSelectionToThread { return true }
	return false
}

pub fn (action &AgentAddSelectionToThread) name() string { return 'agent::AddSelectionToThread' }

pub fn (action &AgentAddSelectionToThread) type_key() string {
	return 'zedactions.AgentAddSelectionToThread'
}

fn build_agent_add_selection_to_thread(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentAddSelectionToThread{}
}

fn schema_agent_add_selection_to_thread(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_add_selection_to_thread() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::AddSelectionToThread', type_id: 'zedactions.AgentAddSelectionToThread', builder: build_agent_add_selection_to_thread, schema: schema_agent_add_selection_to_thread, aliases: [
		'assistant::QuoteSelection',
		'agent::QuoteSelection',
	], doc: ?string('Add the current selection as context for threads in the agent panel.') }
}

pub fn (action &AgentResetAgentZoom) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentResetAgentZoom) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentResetAgentZoom { return true }
	return false
}

pub fn (action &AgentResetAgentZoom) name() string { return 'agent::ResetAgentZoom' }

pub fn (action &AgentResetAgentZoom) type_key() string { return 'zedactions.AgentResetAgentZoom' }

fn build_agent_reset_agent_zoom(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentResetAgentZoom{}
}

fn schema_agent_reset_agent_zoom(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_reset_agent_zoom() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ResetAgentZoom', type_id: 'zedactions.AgentResetAgentZoom', builder: build_agent_reset_agent_zoom, schema: schema_agent_reset_agent_zoom, aliases: []string{}, doc: ?string('Resets the agent panel zoom levels (agent UI and buffer font sizes).') }
}

pub fn (action &AgentPasteRaw) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentPasteRaw) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentPasteRaw { return true }
	return false
}

pub fn (action &AgentPasteRaw) name() string { return 'agent::PasteRaw' }

pub fn (action &AgentPasteRaw) type_key() string { return 'zedactions.AgentPasteRaw' }

fn build_agent_paste_raw(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentPasteRaw{}
}

fn schema_agent_paste_raw(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_paste_raw() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::PasteRaw', type_id: 'zedactions.AgentPasteRaw', builder: build_agent_paste_raw, schema: schema_agent_paste_raw, aliases: []string{}, doc: ?string('Pastes clipboard content without any formatting.') }
}

pub fn (action &AgentToggle) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentToggle) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentToggle { return true }
	return false
}

pub fn (action &AgentToggle) name() string { return 'agent::Toggle' }

pub fn (action &AgentToggle) type_key() string { return 'zedactions.AgentToggle' }

fn build_agent_toggle(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentToggle{}
}

fn schema_agent_toggle(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_toggle() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::Toggle', type_id: 'zedactions.AgentToggle', builder: build_agent_toggle, schema: schema_agent_toggle, aliases: []string{}, doc: ?string('Toggles the agent panel.') }
}

pub fn (action &AgentToggleFocus) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentToggleFocus) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentToggleFocus { return true }
	return false
}

pub fn (action &AgentToggleFocus) name() string { return 'agent::ToggleFocus' }

pub fn (action &AgentToggleFocus) type_key() string { return 'zedactions.AgentToggleFocus' }

fn build_agent_toggle_focus(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentToggleFocus{}
}

fn schema_agent_toggle_focus(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_toggle_focus() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ToggleFocus', type_id: 'zedactions.AgentToggleFocus', builder: build_agent_toggle_focus, schema: schema_agent_toggle_focus, aliases: ['assistant::ToggleFocus'], doc: none }
}

pub fn (action &AgentFocusAgent) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentFocusAgent) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentFocusAgent { return true }
	return false
}

pub fn (action &AgentFocusAgent) name() string { return 'agent::FocusAgent' }

pub fn (action &AgentFocusAgent) type_key() string { return 'zedactions.AgentFocusAgent' }

fn build_agent_focus_agent(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentFocusAgent{}
}

fn schema_agent_focus_agent(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_focus_agent() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::FocusAgent', type_id: 'zedactions.AgentFocusAgent', builder: build_agent_focus_agent, schema: schema_agent_focus_agent, aliases: []string{}, doc: none }
}

pub fn (action &AgentOpenSkillCreator) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentOpenSkillCreator) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentOpenSkillCreator { return true }
	return false
}

pub fn (action &AgentOpenSkillCreator) name() string { return 'agent::OpenSkillCreator' }

pub fn (action &AgentOpenSkillCreator) type_key() string {
	return 'zedactions.AgentOpenSkillCreator'
}

fn build_agent_open_skill_creator(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentOpenSkillCreator{}
}

fn schema_agent_open_skill_creator(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_open_skill_creator() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::OpenSkillCreator', type_id: 'zedactions.AgentOpenSkillCreator', builder: build_agent_open_skill_creator, schema: schema_agent_open_skill_creator, aliases: []string{}, doc: ?string('Opens the skill creator window for creating a new skill.') }
}

pub fn (action &AgentCreateSkillFromUrl) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentCreateSkillFromUrl) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentCreateSkillFromUrl { return true }
	return false
}

pub fn (action &AgentCreateSkillFromUrl) name() string { return 'agent::CreateSkillFromUrl' }

pub fn (action &AgentCreateSkillFromUrl) type_key() string {
	return 'zedactions.AgentCreateSkillFromUrl'
}

fn build_agent_create_skill_from_url(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentCreateSkillFromUrl{}
}

fn schema_agent_create_skill_from_url(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_create_skill_from_url() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::CreateSkillFromUrl', type_id: 'zedactions.AgentCreateSkillFromUrl', builder: build_agent_create_skill_from_url, schema: schema_agent_create_skill_from_url, aliases: []string{}, doc: ?string('Opens the skill creator window to import a skill from a GitHub URL.') }
}

pub fn (action &AgentOpenGlobalAgentsMdRules) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &AgentOpenGlobalAgentsMdRules) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentOpenGlobalAgentsMdRules { return true }
	return false
}

pub fn (action &AgentOpenGlobalAgentsMdRules) name() string {
	return 'agent::OpenGlobalAGENTS.mdRules'
}

pub fn (action &AgentOpenGlobalAgentsMdRules) type_key() string {
	return 'zedactions.AgentOpenGlobalAgentsMdRules'
}

fn build_agent_open_global_agents_md_rules(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentOpenGlobalAgentsMdRules{}
}

fn schema_agent_open_global_agents_md_rules(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_open_global_agents_md_rules() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::OpenGlobalAGENTS.mdRules', type_id: 'zedactions.AgentOpenGlobalAgentsMdRules', builder: build_agent_open_global_agents_md_rules, schema: schema_agent_open_global_agents_md_rules, aliases: []string{}, doc: ?string('Opens the user-global AGENTS.md rules file.') }
}

pub fn (action &AgentOpenProjectAgentsMdRules) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &AgentOpenProjectAgentsMdRules) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentOpenProjectAgentsMdRules { return true }
	return false
}

pub fn (action &AgentOpenProjectAgentsMdRules) name() string {
	return 'agent::OpenProjectAGENTS.mdRules'
}

pub fn (action &AgentOpenProjectAgentsMdRules) type_key() string {
	return 'zedactions.AgentOpenProjectAgentsMdRules'
}

fn build_agent_open_project_agents_md_rules(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentOpenProjectAgentsMdRules{}
}

fn schema_agent_open_project_agents_md_rules(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_open_project_agents_md_rules() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::OpenProjectAGENTS.mdRules', type_id: 'zedactions.AgentOpenProjectAgentsMdRules', builder: build_agent_open_project_agents_md_rules, schema: schema_agent_open_project_agents_md_rules, aliases: []string{}, doc: ?string('Opens the project AGENTS.md rules file.') }
}

pub fn (action &AgentManageSkills) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &AgentManageSkills) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentManageSkills { return true }
	return false
}

pub fn (action &AgentManageSkills) name() string { return 'agent::ManageSkills' }

pub fn (action &AgentManageSkills) type_key() string { return 'zedactions.AgentManageSkills' }

fn build_agent_manage_skills(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentManageSkills{}
}

fn schema_agent_manage_skills(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agent_manage_skills() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agent::ManageSkills', type_id: 'zedactions.AgentManageSkills', builder: build_agent_manage_skills, schema: schema_agent_manage_skills, aliases: [
		'agent::OpenRulesLibrary',
		'assistant::OpenRulesLibrary',
		'assistant::DeployPromptLibrary',
	], doc: ?string('Opens the skills manager in the settings window.') }
}

pub fn (action &OutlineToggleOutline) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &OutlineToggleOutline) partial_eq(other &gpuiactions.Action) bool {
	if other is OutlineToggleOutline { return true }
	return false
}

pub fn (action &OutlineToggleOutline) name() string { return 'outline::Toggle' }

pub fn (action &OutlineToggleOutline) type_key() string { return 'zedactions.OutlineToggleOutline' }

fn build_outline_toggle_outline(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return OutlineToggleOutline{}
}

fn schema_outline_toggle_outline(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_outline_toggle_outline() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'outline::Toggle', type_id: 'zedactions.OutlineToggleOutline', builder: build_outline_toggle_outline, schema: schema_outline_toggle_outline, aliases: []string{}, doc: none }
}

pub fn (action &ZedPredictOnboardingOpenZedPredictOnboarding) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &ZedPredictOnboardingOpenZedPredictOnboarding) partial_eq(other &gpuiactions.Action) bool {
	if other is ZedPredictOnboardingOpenZedPredictOnboarding { return true }
	return false
}

pub fn (action &ZedPredictOnboardingOpenZedPredictOnboarding) name() string {
	return 'zed_predict_onboarding::OpenZedPredictOnboarding'
}

pub fn (action &ZedPredictOnboardingOpenZedPredictOnboarding) type_key() string {
	return 'zedactions.ZedPredictOnboardingOpenZedPredictOnboarding'
}

fn build_zed_predict_onboarding_open_zed_predict_onboarding(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return ZedPredictOnboardingOpenZedPredictOnboarding{}
}

fn schema_zed_predict_onboarding_open_zed_predict_onboarding(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_zed_predict_onboarding_open_zed_predict_onboarding() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'zed_predict_onboarding::OpenZedPredictOnboarding', type_id: 'zedactions.ZedPredictOnboardingOpenZedPredictOnboarding', builder: build_zed_predict_onboarding_open_zed_predict_onboarding, schema: schema_zed_predict_onboarding_open_zed_predict_onboarding, aliases: []string{}, doc: ?string('Opens the Zed Predict onboarding modal.') }
}

pub fn (action &CallHierarchyShowIncomingCalls) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &CallHierarchyShowIncomingCalls) partial_eq(other &gpuiactions.Action) bool {
	if other is CallHierarchyShowIncomingCalls { return true }
	return false
}

pub fn (action &CallHierarchyShowIncomingCalls) name() string {
	return 'call_hierarchy::ShowIncomingCalls'
}

pub fn (action &CallHierarchyShowIncomingCalls) type_key() string {
	return 'zedactions.CallHierarchyShowIncomingCalls'
}

fn build_call_hierarchy_show_incoming_calls(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return CallHierarchyShowIncomingCalls{}
}

fn schema_call_hierarchy_show_incoming_calls(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_call_hierarchy_show_incoming_calls() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'call_hierarchy::ShowIncomingCalls', type_id: 'zedactions.CallHierarchyShowIncomingCalls', builder: build_call_hierarchy_show_incoming_calls, schema: schema_call_hierarchy_show_incoming_calls, aliases: []string{}, doc: none }
}

pub fn (action &CallHierarchyShowOutgoingCalls) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &CallHierarchyShowOutgoingCalls) partial_eq(other &gpuiactions.Action) bool {
	if other is CallHierarchyShowOutgoingCalls { return true }
	return false
}

pub fn (action &CallHierarchyShowOutgoingCalls) name() string {
	return 'call_hierarchy::ShowOutgoingCalls'
}

pub fn (action &CallHierarchyShowOutgoingCalls) type_key() string {
	return 'zedactions.CallHierarchyShowOutgoingCalls'
}

fn build_call_hierarchy_show_outgoing_calls(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return CallHierarchyShowOutgoingCalls{}
}

fn schema_call_hierarchy_show_outgoing_calls(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_call_hierarchy_show_outgoing_calls() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'call_hierarchy::ShowOutgoingCalls', type_id: 'zedactions.CallHierarchyShowOutgoingCalls', builder: build_call_hierarchy_show_outgoing_calls, schema: schema_call_hierarchy_show_outgoing_calls, aliases: []string{}, doc: none }
}

pub fn (action &CallHierarchyToggleDirection) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &CallHierarchyToggleDirection) partial_eq(other &gpuiactions.Action) bool {
	if other is CallHierarchyToggleDirection { return true }
	return false
}

pub fn (action &CallHierarchyToggleDirection) name() string {
	return 'call_hierarchy::ToggleDirection'
}

pub fn (action &CallHierarchyToggleDirection) type_key() string {
	return 'zedactions.CallHierarchyToggleDirection'
}

fn build_call_hierarchy_toggle_direction(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return CallHierarchyToggleDirection{}
}

fn schema_call_hierarchy_toggle_direction(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_call_hierarchy_toggle_direction() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'call_hierarchy::ToggleDirection', type_id: 'zedactions.CallHierarchyToggleDirection', builder: build_call_hierarchy_toggle_direction, schema: schema_call_hierarchy_toggle_direction, aliases: []string{}, doc: none }
}

pub fn (action &DebugPanelToggle) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &DebugPanelToggle) partial_eq(other &gpuiactions.Action) bool {
	if other is DebugPanelToggle { return true }
	return false
}

pub fn (action &DebugPanelToggle) name() string { return 'debug_panel::Toggle' }

pub fn (action &DebugPanelToggle) type_key() string { return 'zedactions.DebugPanelToggle' }

fn build_debug_panel_toggle(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DebugPanelToggle{}
}

fn schema_debug_panel_toggle(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_debug_panel_toggle() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'debug_panel::Toggle', type_id: 'zedactions.DebugPanelToggle', builder: build_debug_panel_toggle, schema: schema_debug_panel_toggle, aliases: []string{}, doc: ?string('Toggles the debug panel.') }
}

pub fn (action &DebugPanelToggleFocus) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &DebugPanelToggleFocus) partial_eq(other &gpuiactions.Action) bool {
	if other is DebugPanelToggleFocus { return true }
	return false
}

pub fn (action &DebugPanelToggleFocus) name() string { return 'debug_panel::ToggleFocus' }

pub fn (action &DebugPanelToggleFocus) type_key() string {
	return 'zedactions.DebugPanelToggleFocus'
}

fn build_debug_panel_toggle_focus(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DebugPanelToggleFocus{}
}

fn schema_debug_panel_toggle_focus(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_debug_panel_toggle_focus() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'debug_panel::ToggleFocus', type_id: 'zedactions.DebugPanelToggleFocus', builder: build_debug_panel_toggle_focus, schema: schema_debug_panel_toggle_focus, aliases: []string{}, doc: ?string('Toggles focus on the debug panel.') }
}

pub fn (action &DebuggerToggleEnableBreakpoint) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &DebuggerToggleEnableBreakpoint) partial_eq(other &gpuiactions.Action) bool {
	if other is DebuggerToggleEnableBreakpoint { return true }
	return false
}

pub fn (action &DebuggerToggleEnableBreakpoint) name() string {
	return 'debugger::ToggleEnableBreakpoint'
}

pub fn (action &DebuggerToggleEnableBreakpoint) type_key() string {
	return 'zedactions.DebuggerToggleEnableBreakpoint'
}

fn build_debugger_toggle_enable_breakpoint(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DebuggerToggleEnableBreakpoint{}
}

fn schema_debugger_toggle_enable_breakpoint(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_debugger_toggle_enable_breakpoint() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'debugger::ToggleEnableBreakpoint', type_id: 'zedactions.DebuggerToggleEnableBreakpoint', builder: build_debugger_toggle_enable_breakpoint, schema: schema_debugger_toggle_enable_breakpoint, aliases: []string{}, doc: ?string('Toggles the enabled state of a breakpoint.') }
}

pub fn (action &DebuggerUnsetBreakpoint) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &DebuggerUnsetBreakpoint) partial_eq(other &gpuiactions.Action) bool {
	if other is DebuggerUnsetBreakpoint { return true }
	return false
}

pub fn (action &DebuggerUnsetBreakpoint) name() string { return 'debugger::UnsetBreakpoint' }

pub fn (action &DebuggerUnsetBreakpoint) type_key() string {
	return 'zedactions.DebuggerUnsetBreakpoint'
}

fn build_debugger_unset_breakpoint(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DebuggerUnsetBreakpoint{}
}

fn schema_debugger_unset_breakpoint(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_debugger_unset_breakpoint() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'debugger::UnsetBreakpoint', type_id: 'zedactions.DebuggerUnsetBreakpoint', builder: build_debugger_unset_breakpoint, schema: schema_debugger_unset_breakpoint, aliases: []string{}, doc: ?string('Removes a breakpoint.') }
}

pub fn (action &DebuggerOpenProjectDebugTasks) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &DebuggerOpenProjectDebugTasks) partial_eq(other &gpuiactions.Action) bool {
	if other is DebuggerOpenProjectDebugTasks { return true }
	return false
}

pub fn (action &DebuggerOpenProjectDebugTasks) name() string {
	return 'debugger::OpenProjectDebugTasks'
}

pub fn (action &DebuggerOpenProjectDebugTasks) type_key() string {
	return 'zedactions.DebuggerOpenProjectDebugTasks'
}

fn build_debugger_open_project_debug_tasks(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return DebuggerOpenProjectDebugTasks{}
}

fn schema_debugger_open_project_debug_tasks(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_debugger_open_project_debug_tasks() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'debugger::OpenProjectDebugTasks', type_id: 'zedactions.DebuggerOpenProjectDebugTasks', builder: build_debugger_open_project_debug_tasks, schema: schema_debugger_open_project_debug_tasks, aliases: []string{}, doc: ?string('Opens the project debug tasks configuration.') }
}

pub fn (action &VimOpenDefaultKeymap) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &VimOpenDefaultKeymap) partial_eq(other &gpuiactions.Action) bool {
	if other is VimOpenDefaultKeymap { return true }
	return false
}

pub fn (action &VimOpenDefaultKeymap) name() string { return 'vim::OpenDefaultKeymap' }

pub fn (action &VimOpenDefaultKeymap) type_key() string { return 'zedactions.VimOpenDefaultKeymap' }

fn build_vim_open_default_keymap(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return VimOpenDefaultKeymap{}
}

fn schema_vim_open_default_keymap(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_vim_open_default_keymap() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'vim::OpenDefaultKeymap', type_id: 'zedactions.VimOpenDefaultKeymap', builder: build_vim_open_default_keymap, schema: schema_vim_open_default_keymap, aliases: []string{}, doc: ?string('Opens the default keymap file.') }
}

pub fn (action &MarkdownOpenPreview) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &MarkdownOpenPreview) partial_eq(other &gpuiactions.Action) bool {
	if other is MarkdownOpenPreview { return true }
	return false
}

pub fn (action &MarkdownOpenPreview) name() string { return 'markdown::OpenPreview' }

pub fn (action &MarkdownOpenPreview) type_key() string { return 'zedactions.MarkdownOpenPreview' }

fn build_markdown_open_preview(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return MarkdownOpenPreview{}
}

fn schema_markdown_open_preview(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_markdown_open_preview() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'markdown::OpenPreview', type_id: 'zedactions.MarkdownOpenPreview', builder: build_markdown_open_preview, schema: schema_markdown_open_preview, aliases: []string{}, doc: ?string('Opens a markdown preview for the current file.') }
}

pub fn (action &MarkdownOpenPreviewToTheSide) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &MarkdownOpenPreviewToTheSide) partial_eq(other &gpuiactions.Action) bool {
	if other is MarkdownOpenPreviewToTheSide { return true }
	return false
}

pub fn (action &MarkdownOpenPreviewToTheSide) name() string {
	return 'markdown::OpenPreviewToTheSide'
}

pub fn (action &MarkdownOpenPreviewToTheSide) type_key() string {
	return 'zedactions.MarkdownOpenPreviewToTheSide'
}

fn build_markdown_open_preview_to_the_side(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return MarkdownOpenPreviewToTheSide{}
}

fn schema_markdown_open_preview_to_the_side(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_markdown_open_preview_to_the_side() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'markdown::OpenPreviewToTheSide', type_id: 'zedactions.MarkdownOpenPreviewToTheSide', builder: build_markdown_open_preview_to_the_side, schema: schema_markdown_open_preview_to_the_side, aliases: []string{}, doc: ?string('Opens a markdown preview in a split pane.') }
}

pub fn (action &SvgOpenPreview) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &SvgOpenPreview) partial_eq(other &gpuiactions.Action) bool {
	if other is SvgOpenPreview { return true }
	return false
}

pub fn (action &SvgOpenPreview) name() string { return 'svg::OpenPreview' }

pub fn (action &SvgOpenPreview) type_key() string { return 'zedactions.SvgOpenPreview' }

fn build_svg_open_preview(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return SvgOpenPreview{}
}

fn schema_svg_open_preview(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_svg_open_preview() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'svg::OpenPreview', type_id: 'zedactions.SvgOpenPreview', builder: build_svg_open_preview, schema: schema_svg_open_preview, aliases: []string{}, doc: ?string('Opens an SVG preview for the current file.') }
}

pub fn (action &SvgOpenPreviewToTheSide) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &SvgOpenPreviewToTheSide) partial_eq(other &gpuiactions.Action) bool {
	if other is SvgOpenPreviewToTheSide { return true }
	return false
}

pub fn (action &SvgOpenPreviewToTheSide) name() string { return 'svg::OpenPreviewToTheSide' }

pub fn (action &SvgOpenPreviewToTheSide) type_key() string {
	return 'zedactions.SvgOpenPreviewToTheSide'
}

fn build_svg_open_preview_to_the_side(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return SvgOpenPreviewToTheSide{}
}

fn schema_svg_open_preview_to_the_side(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_svg_open_preview_to_the_side() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'svg::OpenPreviewToTheSide', type_id: 'zedactions.SvgOpenPreviewToTheSide', builder: build_svg_open_preview_to_the_side, schema: schema_svg_open_preview_to_the_side, aliases: []string{}, doc: ?string('Opens an SVG preview in a split pane.') }
}

pub fn (action &AgentsSidebarFocusSidebarFilter) boxed_clone() gpuiactions.Action {
	return action.clone()
}

pub fn (action &AgentsSidebarFocusSidebarFilter) partial_eq(other &gpuiactions.Action) bool {
	if other is AgentsSidebarFocusSidebarFilter { return true }
	return false
}

pub fn (action &AgentsSidebarFocusSidebarFilter) name() string {
	return 'agents_sidebar::FocusSidebarFilter'
}

pub fn (action &AgentsSidebarFocusSidebarFilter) type_key() string {
	return 'zedactions.AgentsSidebarFocusSidebarFilter'
}

fn build_agents_sidebar_focus_sidebar_filter(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return AgentsSidebarFocusSidebarFilter{}
}

fn schema_agents_sidebar_focus_sidebar_filter(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_agents_sidebar_focus_sidebar_filter() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'agents_sidebar::FocusSidebarFilter', type_id: 'zedactions.AgentsSidebarFocusSidebarFilter', builder: build_agents_sidebar_focus_sidebar_filter, schema: schema_agents_sidebar_focus_sidebar_filter, aliases: []string{}, doc: ?string("Moves focus to the sidebar's search/filter editor.") }
}

pub fn (action &NotebookOpenNotebook) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookOpenNotebook) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookOpenNotebook { return true }
	return false
}

pub fn (action &NotebookOpenNotebook) name() string { return 'notebook::OpenNotebook' }

pub fn (action &NotebookOpenNotebook) type_key() string { return 'zedactions.NotebookOpenNotebook' }

fn build_notebook_open_notebook(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookOpenNotebook{}
}

fn schema_notebook_open_notebook(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_open_notebook() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::OpenNotebook', type_id: 'zedactions.NotebookOpenNotebook', builder: build_notebook_open_notebook, schema: schema_notebook_open_notebook, aliases: []string{}, doc: ?string('Opens a Jupyter notebook file.') }
}

pub fn (action &NotebookRunAll) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookRunAll) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookRunAll { return true }
	return false
}

pub fn (action &NotebookRunAll) name() string { return 'notebook::RunAll' }

pub fn (action &NotebookRunAll) type_key() string { return 'zedactions.NotebookRunAll' }

fn build_notebook_run_all(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookRunAll{}
}

fn schema_notebook_run_all(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_run_all() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::RunAll', type_id: 'zedactions.NotebookRunAll', builder: build_notebook_run_all, schema: schema_notebook_run_all, aliases: []string{}, doc: ?string('Runs all cells in the notebook.') }
}

pub fn (action &NotebookRun) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookRun) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookRun { return true }
	return false
}

pub fn (action &NotebookRun) name() string { return 'notebook::Run' }

pub fn (action &NotebookRun) type_key() string { return 'zedactions.NotebookRun' }

fn build_notebook_run(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookRun{}
}

fn schema_notebook_run(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_run() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::Run', type_id: 'zedactions.NotebookRun', builder: build_notebook_run, schema: schema_notebook_run, aliases: []string{}, doc: ?string('Runs the current cell and stays on it.') }
}

pub fn (action &NotebookRunAndAdvance) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookRunAndAdvance) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookRunAndAdvance { return true }
	return false
}

pub fn (action &NotebookRunAndAdvance) name() string { return 'notebook::RunAndAdvance' }

pub fn (action &NotebookRunAndAdvance) type_key() string {
	return 'zedactions.NotebookRunAndAdvance'
}

fn build_notebook_run_and_advance(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookRunAndAdvance{}
}

fn schema_notebook_run_and_advance(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_run_and_advance() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::RunAndAdvance', type_id: 'zedactions.NotebookRunAndAdvance', builder: build_notebook_run_and_advance, schema: schema_notebook_run_and_advance, aliases: []string{}, doc: ?string('Runs the current cell and advances to the next cell.') }
}

pub fn (action &NotebookClearOutputs) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookClearOutputs) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookClearOutputs { return true }
	return false
}

pub fn (action &NotebookClearOutputs) name() string { return 'notebook::ClearOutputs' }

pub fn (action &NotebookClearOutputs) type_key() string { return 'zedactions.NotebookClearOutputs' }

fn build_notebook_clear_outputs(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookClearOutputs{}
}

fn schema_notebook_clear_outputs(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_clear_outputs() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::ClearOutputs', type_id: 'zedactions.NotebookClearOutputs', builder: build_notebook_clear_outputs, schema: schema_notebook_clear_outputs, aliases: []string{}, doc: ?string('Clears all cell outputs.') }
}

pub fn (action &NotebookMoveCellUp) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookMoveCellUp) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookMoveCellUp { return true }
	return false
}

pub fn (action &NotebookMoveCellUp) name() string { return 'notebook::MoveCellUp' }

pub fn (action &NotebookMoveCellUp) type_key() string { return 'zedactions.NotebookMoveCellUp' }

fn build_notebook_move_cell_up(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookMoveCellUp{}
}

fn schema_notebook_move_cell_up(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_move_cell_up() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::MoveCellUp', type_id: 'zedactions.NotebookMoveCellUp', builder: build_notebook_move_cell_up, schema: schema_notebook_move_cell_up, aliases: []string{}, doc: ?string('Moves the current cell up.') }
}

pub fn (action &NotebookMoveCellDown) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookMoveCellDown) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookMoveCellDown { return true }
	return false
}

pub fn (action &NotebookMoveCellDown) name() string { return 'notebook::MoveCellDown' }

pub fn (action &NotebookMoveCellDown) type_key() string { return 'zedactions.NotebookMoveCellDown' }

fn build_notebook_move_cell_down(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookMoveCellDown{}
}

fn schema_notebook_move_cell_down(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_move_cell_down() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::MoveCellDown', type_id: 'zedactions.NotebookMoveCellDown', builder: build_notebook_move_cell_down, schema: schema_notebook_move_cell_down, aliases: []string{}, doc: ?string('Moves the current cell down.') }
}

pub fn (action &NotebookAddMarkdownBlock) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookAddMarkdownBlock) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookAddMarkdownBlock { return true }
	return false
}

pub fn (action &NotebookAddMarkdownBlock) name() string { return 'notebook::AddMarkdownBlock' }

pub fn (action &NotebookAddMarkdownBlock) type_key() string {
	return 'zedactions.NotebookAddMarkdownBlock'
}

fn build_notebook_add_markdown_block(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookAddMarkdownBlock{}
}

fn schema_notebook_add_markdown_block(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_add_markdown_block() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::AddMarkdownBlock', type_id: 'zedactions.NotebookAddMarkdownBlock', builder: build_notebook_add_markdown_block, schema: schema_notebook_add_markdown_block, aliases: []string{}, doc: ?string('Adds a new markdown cell.') }
}

pub fn (action &NotebookAddCodeBlock) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookAddCodeBlock) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookAddCodeBlock { return true }
	return false
}

pub fn (action &NotebookAddCodeBlock) name() string { return 'notebook::AddCodeBlock' }

pub fn (action &NotebookAddCodeBlock) type_key() string { return 'zedactions.NotebookAddCodeBlock' }

fn build_notebook_add_code_block(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookAddCodeBlock{}
}

fn schema_notebook_add_code_block(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_add_code_block() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::AddCodeBlock', type_id: 'zedactions.NotebookAddCodeBlock', builder: build_notebook_add_code_block, schema: schema_notebook_add_code_block, aliases: []string{}, doc: ?string('Adds a new code cell.') }
}

pub fn (action &NotebookDeleteCell) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookDeleteCell) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookDeleteCell { return true }
	return false
}

pub fn (action &NotebookDeleteCell) name() string { return 'notebook::DeleteCell' }

pub fn (action &NotebookDeleteCell) type_key() string { return 'zedactions.NotebookDeleteCell' }

fn build_notebook_delete_cell(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookDeleteCell{}
}

fn schema_notebook_delete_cell(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_delete_cell() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::DeleteCell', type_id: 'zedactions.NotebookDeleteCell', builder: build_notebook_delete_cell, schema: schema_notebook_delete_cell, aliases: []string{}, doc: ?string('Deletes the current cell.') }
}

pub fn (action &NotebookRestartKernel) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookRestartKernel) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookRestartKernel { return true }
	return false
}

pub fn (action &NotebookRestartKernel) name() string { return 'notebook::RestartKernel' }

pub fn (action &NotebookRestartKernel) type_key() string {
	return 'zedactions.NotebookRestartKernel'
}

fn build_notebook_restart_kernel(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookRestartKernel{}
}

fn schema_notebook_restart_kernel(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_restart_kernel() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::RestartKernel', type_id: 'zedactions.NotebookRestartKernel', builder: build_notebook_restart_kernel, schema: schema_notebook_restart_kernel, aliases: []string{}, doc: ?string('Restarts the kernel.') }
}

pub fn (action &NotebookInterruptKernel) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookInterruptKernel) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookInterruptKernel { return true }
	return false
}

pub fn (action &NotebookInterruptKernel) name() string { return 'notebook::InterruptKernel' }

pub fn (action &NotebookInterruptKernel) type_key() string {
	return 'zedactions.NotebookInterruptKernel'
}

fn build_notebook_interrupt_kernel(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookInterruptKernel{}
}

fn schema_notebook_interrupt_kernel(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_interrupt_kernel() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::InterruptKernel', type_id: 'zedactions.NotebookInterruptKernel', builder: build_notebook_interrupt_kernel, schema: schema_notebook_interrupt_kernel, aliases: []string{}, doc: ?string('Interrupts the current execution.') }
}

pub fn (action &NotebookNotebookMoveDown) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookNotebookMoveDown) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookNotebookMoveDown { return true }
	return false
}

pub fn (action &NotebookNotebookMoveDown) name() string { return 'notebook::NotebookMoveDown' }

pub fn (action &NotebookNotebookMoveDown) type_key() string {
	return 'zedactions.NotebookNotebookMoveDown'
}

fn build_notebook_notebook_move_down(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookNotebookMoveDown{}
}

fn schema_notebook_notebook_move_down(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_notebook_move_down() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::NotebookMoveDown', type_id: 'zedactions.NotebookNotebookMoveDown', builder: build_notebook_notebook_move_down, schema: schema_notebook_notebook_move_down, aliases: []string{}, doc: ?string('Move down in cells.') }
}

pub fn (action &NotebookNotebookMoveUp) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookNotebookMoveUp) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookNotebookMoveUp { return true }
	return false
}

pub fn (action &NotebookNotebookMoveUp) name() string { return 'notebook::NotebookMoveUp' }

pub fn (action &NotebookNotebookMoveUp) type_key() string {
	return 'zedactions.NotebookNotebookMoveUp'
}

fn build_notebook_notebook_move_up(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookNotebookMoveUp{}
}

fn schema_notebook_notebook_move_up(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_notebook_move_up() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::NotebookMoveUp', type_id: 'zedactions.NotebookNotebookMoveUp', builder: build_notebook_notebook_move_up, schema: schema_notebook_notebook_move_up, aliases: []string{}, doc: ?string('Move up in cells.') }
}

pub fn (action &NotebookEnterEditMode) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookEnterEditMode) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookEnterEditMode { return true }
	return false
}

pub fn (action &NotebookEnterEditMode) name() string { return 'notebook::EnterEditMode' }

pub fn (action &NotebookEnterEditMode) type_key() string {
	return 'zedactions.NotebookEnterEditMode'
}

fn build_notebook_enter_edit_mode(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookEnterEditMode{}
}

fn schema_notebook_enter_edit_mode(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_enter_edit_mode() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::EnterEditMode', type_id: 'zedactions.NotebookEnterEditMode', builder: build_notebook_enter_edit_mode, schema: schema_notebook_enter_edit_mode, aliases: []string{}, doc: ?string("Enters the current cell's editor (edit mode).") }
}

pub fn (action &NotebookEnterCommandMode) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &NotebookEnterCommandMode) partial_eq(other &gpuiactions.Action) bool {
	if other is NotebookEnterCommandMode { return true }
	return false
}

pub fn (action &NotebookEnterCommandMode) name() string { return 'notebook::EnterCommandMode' }

pub fn (action &NotebookEnterCommandMode) type_key() string {
	return 'zedactions.NotebookEnterCommandMode'
}

fn build_notebook_enter_command_mode(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return NotebookEnterCommandMode{}
}

fn schema_notebook_enter_command_mode(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_notebook_enter_command_mode() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'notebook::EnterCommandMode', type_id: 'zedactions.NotebookEnterCommandMode', builder: build_notebook_enter_command_mode, schema: schema_notebook_enter_command_mode, aliases: []string{}, doc: ?string('Exits the cell editor and returns to cell command mode.') }
}

pub fn (action &GitPanelToggleFocus) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &GitPanelToggleFocus) partial_eq(other &gpuiactions.Action) bool {
	if other is GitPanelToggleFocus { return true }
	return false
}

pub fn (action &GitPanelToggleFocus) name() string { return 'git_panel::ToggleFocus' }

pub fn (action &GitPanelToggleFocus) type_key() string { return 'zedactions.GitPanelToggleFocus' }

fn build_git_panel_toggle_focus(value json2.Any) !gpuiactions.Action {
	drop_owned(value)
	return GitPanelToggleFocus{}
}

fn schema_git_panel_toggle_focus(mut _ gpuiactions.SchemaGenerator) ?string {
	return none
}

fn metadata_git_panel_toggle_focus() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'git_panel::ToggleFocus', type_id: 'zedactions.GitPanelToggleFocus', builder: build_git_panel_toggle_focus, schema: schema_git_panel_toggle_focus, aliases: []string{}, doc: ?string('Toggles focus on the git panel.') }
}

pub fn (action &Spawn) boxed_clone() gpuiactions.Action { return action.clone() }

pub fn (action &Spawn) partial_eq(other &gpuiactions.Action) bool {
	if other is Spawn {
		return action.kind == other.kind && action.reveal_target == other.reveal_target && match action.kind {
			.by_name { action.task_name == other.task_name }
			.by_tag { action.task_tag == other.task_tag }
			.via_modal { true }
		}
	}
	return false
}

pub fn (action &Spawn) name() string { return 'task::Spawn' }

pub fn (action &Spawn) type_key() string { return 'zedactions.Spawn' }

fn build_spawn(value json2.Any) !gpuiactions.Action {
	text := json2.encode(value)
	return spawn_from_json(&text)!
}

fn schema_spawn(mut _ gpuiactions.SchemaGenerator) ?string {
	type_name := 'Spawn'
	return schema_for_type(&type_name) or { panic(err) }
}

fn metadata_spawn() gpuiactions.MacroActionData {
	return gpuiactions.MacroActionData{ name: 'task::Spawn', type_id: 'zedactions.Spawn', builder: build_spawn, schema: schema_spawn, aliases: []string{}, doc: ?string('Spawns a task with name or opens tasks modal.') }
}

pub fn action_builders(options BuildOptions) []gpuiactions.MacroActionBuilder {
	mut result := []gpuiactions.MacroActionBuilder{}
	result << gpuiactions.MacroActionBuilder{ factory: metadata_open_browser }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_open_zed_url }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_extensions }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_acp_registry }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_show_call_stats }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_decrease_buffer_font_size }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_increase_buffer_font_size }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_open_settings_at }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_open_settings_page }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_reset_buffer_font_size }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_decrease_ui_font_size }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_increase_ui_font_size }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_reset_ui_font_size }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_reset_all_zoom }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_create_worktree }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_switch_worktree }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_open_worktree_in_new_window }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_theme_selector_toggle }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_icon_theme_selector_toggle }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_buffer_search_deploy }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_settings_profile_selector_toggle }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_select_agent }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_review_branch_diff }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_resolve_conflicts_with_agent }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_resolve_conflicted_files_with_agent }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_assistant_inline_assist }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_open_recent }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_open_remote }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_open_dev_container }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_rerun }
	if options.debug_assertions || options.target_windows {
		result << gpuiactions.MacroActionBuilder{ factory: metadata_wsl_actions_open_folder_in_wsl }
	}
	if options.debug_assertions || options.target_windows {
		result << gpuiactions.MacroActionBuilder{ factory: metadata_wsl_actions_open_wsl }
	}
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agents_sidebar_toggle_thread_switcher }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_settings }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_settings_file }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_project_settings }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_project_tasks }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_worktree_setup_tasks }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_default_keymap }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_keymap_file }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_keymap }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_account_settings }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_server_settings }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_quit }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_about }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_docs }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_licenses }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_status_page }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_get_merch }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_telemetry_log }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_performance_profiler }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_open_onboarding }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_show_update_notification }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_editor_move_up }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_editor_move_down }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_editor_reveal_in_file_manager }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_dev_toggle_inspector }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_dev_toggle_fps_overlay }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_dev_reset_frame_overlay_stats }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_dev_open_key_context_view }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_remote_debug_simulate_disconnect }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_remote_debug_simulate_timeout }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_remote_debug_simulate_timeout_exhausted }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_workspace_copy_path }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_workspace_copy_relative_path }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_workspace_open_with_system }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_checkout_branch }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_switch }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_select_repo }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_create_remote }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_branch }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_view_uncommitted_changes }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_view_unstaged_changes }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_view_staged_changes }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_view_stash }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_worktree }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_create_pull_request }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_toast_run_action }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_command_palette_toggle }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_text_finder_toggle }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_project_panel_toggle }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_project_panel_toggle_focus }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_feedback_email_zed }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_feedback_file_bug_report }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_feedback_request_feature }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_theme_toggle_mode }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_search_focus_search }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_search_select_next_match }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_search_select_previous_match }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_search_toggle_case_sensitive }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_search_toggle_include_ignored }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_buffer_search_deploy_replace }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_buffer_search_dismiss }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_buffer_search_focus_editor }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_buffer_search_use_selection_for_find }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_open_settings }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_open_onboarding_modal }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_reset_onboarding }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_chat }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_toggle_model_selector }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_cycle_favorite_models }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_reauthenticate_agent }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_logout_agent }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_add_selection_to_thread }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_reset_agent_zoom }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_paste_raw }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_toggle }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_toggle_focus }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_focus_agent }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_open_skill_creator }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_create_skill_from_url }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_open_global_agents_md_rules }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_open_project_agents_md_rules }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agent_manage_skills }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_outline_toggle_outline }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_zed_predict_onboarding_open_zed_predict_onboarding }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_call_hierarchy_show_incoming_calls }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_call_hierarchy_show_outgoing_calls }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_call_hierarchy_toggle_direction }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_debug_panel_toggle }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_debug_panel_toggle_focus }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_debugger_toggle_enable_breakpoint }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_debugger_unset_breakpoint }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_debugger_open_project_debug_tasks }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_vim_open_default_keymap }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_markdown_open_preview }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_markdown_open_preview_to_the_side }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_svg_open_preview }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_svg_open_preview_to_the_side }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_agents_sidebar_focus_sidebar_filter }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_open_notebook }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_run_all }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_run }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_run_and_advance }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_clear_outputs }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_move_cell_up }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_move_cell_down }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_add_markdown_block }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_add_code_block }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_delete_cell }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_restart_kernel }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_interrupt_kernel }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_notebook_move_down }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_notebook_move_up }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_enter_edit_mode }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_notebook_enter_command_mode }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_git_panel_toggle_focus }
	result << gpuiactions.MacroActionBuilder{ factory: metadata_spawn }
	return result
}

pub fn register_actions(mut registry gpuiactions.ActionRegistry, options BuildOptions) {
	builders := action_builders(options)
	registry.load_actions(&builders)
}
