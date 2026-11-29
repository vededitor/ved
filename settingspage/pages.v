// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:65. Preserve the complete catalogue and its source order.
pub fn settings_data(cx &PageContext) []SettingsPage {
	$if !ownership ? {
		$compile_error('Build the settings-page translation with V -ownership')
	}
	return [
		general_page(cx),
		appearance_page(cx),
		keymap_page(cx),
		editor_page(cx),
		languages_and_tools_page(cx),
		search_and_files_page(cx),
		window_and_layout_page(cx),
		panels_page(cx),
		debugger_page(cx),
		terminal_page(cx),
		version_control_page(cx),
		collaboration_page(cx),
		ai_page(cx),
		network_page(cx),
		developer_page(cx),
	]
}

// The discriminant types are external settings-module types. These are the
// nine concrete instantiations used by this file, in Rust declaration order.
pub enum DynamicValueType {
	theme_selection
	icon_theme_selection
	buffer_line_height
	autosave_setting
	git_gutter_width
	window_button_layout
	project_panel_title_tooltip_delay
	shell
	working_directory
}

// page_data.rs:11814. Owned V discriminants replace references into Rust's
// static VariantArray while retaining exact tags and ordering.
pub fn dynamic_variants(kind DynamicValueType) []Value {
	names := match kind {
		.theme_selection, .icon_theme_selection { ['Static', 'Dynamic'] }
		.buffer_line_height { ['Comfortable', 'Standard', 'Custom'] }
		.autosave_setting { ['Off', 'AfterDelay', 'OnFocusChange', 'OnWindowChange'] }
		.git_gutter_width { ['Default', 'Custom'] }
		.window_button_layout { ['PlatformDefault', 'Standard', 'Custom'] }
		.project_panel_title_tooltip_delay { ['Default', 'Custom', 'Disabled'] }
		.shell { ['System', 'Program', 'WithArguments'] }
		.working_directory {
			['CurrentFileDirectory', 'CurrentProjectDirectory', 'FirstProjectDirectory', 'AlwaysHome',
				'Always']
		}
	}
	mut variants := []Value{cap: names.len}
	for name in names {
		variants << sv_variant(name.clone(), {})
	}
	return variants
}
