// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Generated declarative data; see scripts/emit_settings_services.py.
// Nontrivial field callbacks are translated explicitly in the *_behavior.v files.

// page_data.rs:7345 — environment_section
fn terminal_environment_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Environment'),
		dynamic(DynamicItem{
			source_line:       7348
			discriminant:      services_setting_7349()
			pick_discriminant: terminal_shell_discriminant
			fields:            [
				[]SettingItem{},
				[services_setting_7431()],
				[services_setting_7462(), services_setting_7495(), services_setting_7529()],
			]
		}),
		dynamic(DynamicItem{
			source_line:       7565
			discriminant:      services_setting_7566()
			pick_discriminant: terminal_working_directory_discriminant
			fields:            [
				[]SettingItem{},
				[]SettingItem{},
				[]SettingItem{},
				[]SettingItem{},
				[services_setting_7640()],
			]
		}),
		setting(services_setting_7672()),
		setting(services_setting_7689()),
	]
}

// page_data.rs:7713 — font_section
fn terminal_font_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Font'),
		setting(services_setting_7716()),
		setting(services_setting_7736()),
		setting(services_setting_7759()),
		setting(services_setting_7785()),
		setting(services_setting_7804()),
	]
}

// page_data.rs:7833 — display_settings_section
fn terminal_display_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Display Settings'),
		setting(services_setting_7836()),
		setting(services_setting_7858()),
		setting(services_setting_7877()),
		setting(services_setting_7891()),
		setting(services_setting_7914()),
	]
}

// page_data.rs:7940 — behavior_settings_section
fn terminal_behavior_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Behavior Settings'),
		setting(services_setting_7943()),
		setting(services_setting_7962()),
		setting(services_setting_7981()),
		setting(services_setting_8004()),
		setting(services_setting_8027()),
	]
}

// page_data.rs:8044 — layout_settings_section
fn terminal_layout_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Layout Settings'),
		setting(services_setting_8047()),
		setting(services_setting_8066()),
	]
}

// page_data.rs:8088 — advanced_settings_section
fn terminal_advanced_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Advanced Settings'),
		setting(services_setting_8091()),
		setting(services_setting_8114()),
	]
}

// page_data.rs:8140 — toolbar_section
fn terminal_toolbar_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Toolbar'),
		setting(services_setting_8143()),
	]
}

// page_data.rs:8173 — scrollbar_section
fn terminal_scrollbar_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Scrollbar'),
		setting(services_setting_8176()),
	]
}

// page_data.rs:7344 — terminal_page
pub fn terminal_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << terminal_environment_section(cx)
	items << terminal_font_section(cx)
	items << terminal_display_settings_section(cx)
	items << terminal_behavior_settings_section(cx)
	items << terminal_layout_settings_section(cx)
	items << terminal_advanced_settings_section(cx)
	items << terminal_toolbar_section(cx)
	items << terminal_scrollbar_section(cx)
	return SettingsPage{
		title: 'Terminal'
		items: items
	}
}

// page_data.rs:7349
fn services_setting_7349() SettingItem {
	return SettingItem{
		source_line: 7349
		title:       'Shell'
		description: 'What shell to use when opening a terminal.'
		field:       SettingField{
			source_line: 7349
			json_path:   'terminal.shell\$'
			path:        'terminal.project.shell'
			pick_fn:     terminal_pick_shell_discriminant
			write_fn:    terminal_write_shell_discriminant
		}
		files:       user | project
	}
}

// page_data.rs:7431
fn services_setting_7431() SettingItem {
	return SettingItem{
		source_line: 7431
		title:       'Program'
		description: 'The shell program to use.'
		field:       SettingField{
			source_line: 7431
			json_path:   'terminal.shell'
			path:        'terminal.project.shell'
			pick_fn:     terminal_pick_shell_program
			write_fn:    terminal_write_shell_program
		}
		files:       user | project
	}
}

// page_data.rs:7462
fn services_setting_7462() SettingItem {
	return SettingItem{
		source_line: 7462
		title:       'Program'
		description: 'The shell program to run.'
		field:       SettingField{
			source_line: 7462
			json_path:   'terminal.shell.program'
			path:        'terminal.project.shell'
			pick_fn:     terminal_pick_shell_with_arguments_program
			write_fn:    terminal_write_shell_with_arguments_program
		}
		files:       user | project
	}
}

// page_data.rs:7495
fn services_setting_7495() SettingItem {
	return SettingItem{
		source_line: 7495
		title:       'Arguments'
		description: 'The arguments to pass to the shell program.'
		field:       SettingField{
			source_line:   7495
			json_path:     'terminal.shell.args'
			path:          'terminal.project.shell'
			pick_fn:       terminal_pick_shell_arguments
			write_fn:      terminal_write_shell_arguments
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:7529
fn services_setting_7529() SettingItem {
	return SettingItem{
		source_line: 7529
		title:       'Title Override'
		description: 'An optional string to override the title of the terminal tab.'
		field:       SettingField{
			source_line: 7529
			json_path:   'terminal.shell.title_override'
			path:        'terminal.project.shell'
			pick_fn:     terminal_pick_shell_title
			write_fn:    terminal_write_shell_title
		}
		files:       user | project
	}
}

// page_data.rs:7566
fn services_setting_7566() SettingItem {
	return SettingItem{
		source_line: 7566
		title:       'Working Directory'
		description: 'What working directory to use when launching the terminal.'
		field:       SettingField{
			source_line: 7566
			json_path:   'terminal.working_directory\$'
			path:        'terminal.project.working_directory'
			pick_fn:     terminal_pick_working_directory_discriminant
			write_fn:    terminal_write_working_directory_discriminant
		}
		files:       user | project
	}
}

// page_data.rs:7640
fn services_setting_7640() SettingItem {
	return SettingItem{
		source_line: 7640
		title:       'Directory'
		description: 'The directory path to use (will be shell expanded).'
		field:       SettingField{
			source_line: 7640
			json_path:   'terminal.working_directory.always'
			path:        'terminal.project.working_directory'
			pick_fn:     terminal_pick_always_directory
			write_fn:    terminal_write_always_directory
		}
		files:       user | project
	}
}

// page_data.rs:7672
fn services_setting_7672() SettingItem {
	return SettingItem{
		source_line: 7672
		title:       'Environment Variables'
		description: "Key-value pairs to add to the terminal's environment."
		field:       SettingField{
			source_line:   7672
			json_path:     'terminal.env'
			path:          'terminal.project.env'
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:7689
fn services_setting_7689() SettingItem {
	return SettingItem{
		source_line: 7689
		title:       'Detect Virtual Environment'
		description: "Activates the Python virtual environment, if one is found, in the terminal's working directory."
		field:       SettingField{
			source_line:   7689
			json_path:     'terminal.detect_venv'
			path:          'terminal.project.detect_venv'
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:7716
fn services_setting_7716() SettingItem {
	return SettingItem{
		source_line: 7716
		title:       'Font Size'
		description: 'Font size for terminal text. If not set, defaults to buffer font size.'
		field:       SettingField{
			source_line:    7716
			json_path:      'terminal.font_size'
			path:           'terminal.font_size'
			fallback_paths: ['theme.buffer_font_size']
		}
		files:       user
	}
}

// page_data.rs:7736
fn services_setting_7736() SettingItem {
	return SettingItem{
		source_line: 7736
		title:       'Font Family'
		description: 'Font family for terminal text. If not set, defaults to buffer font family.'
		field:       SettingField{
			source_line:    7736
			json_path:      'terminal.font_family'
			path:           'terminal.font_family'
			fallback_paths: ['theme.buffer_font_family']
		}
		files:       user
	}
}

// page_data.rs:7759
fn services_setting_7759() SettingItem {
	return SettingItem{
		source_line: 7759
		title:       'Font Fallbacks'
		description: 'Font fallbacks for terminal text. If not set, defaults to buffer font fallbacks.'
		field:       SettingField{
			source_line:    7759
			json_path:      'terminal.font_fallbacks'
			path:           'terminal.font_fallbacks'
			fallback_paths: ['theme.buffer_font_fallbacks']
			unimplemented:  true
		}
		files:       user
	}
}

// page_data.rs:7785
fn services_setting_7785() SettingItem {
	return SettingItem{
		source_line: 7785
		title:       'Font Weight'
		description: 'Font weight for terminal text in CSS weight units (100-900).'
		field:       SettingField{
			source_line: 7785
			json_path:   'terminal.font_weight'
			path:        'terminal.font_weight'
		}
		files:       user
	}
}

// page_data.rs:7804
fn services_setting_7804() SettingItem {
	return SettingItem{
		source_line: 7804
		title:       'Font Features'
		description: 'Font features for terminal text.'
		field:       SettingField{
			source_line:    7804
			json_path:      'terminal.font_features'
			path:           'terminal.font_features'
			fallback_paths: ['theme.buffer_font_features']
			unimplemented:  true
		}
		files:       user
	}
}

// page_data.rs:7836
fn services_setting_7836() SettingItem {
	return SettingItem{
		source_line: 7836
		title:       'Line Height'
		description: 'Line height for terminal text.'
		field:       SettingField{
			source_line:   7836
			json_path:     'terminal.line_height'
			path:          'terminal.line_height'
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:7858
fn services_setting_7858() SettingItem {
	return SettingItem{
		source_line: 7858
		title:       'Cursor Shape'
		description: 'Default cursor shape for the terminal (bar, block, underline, or hollow).'
		field:       SettingField{
			source_line: 7858
			json_path:   'terminal.cursor_shape'
			path:        'terminal.cursor_shape'
		}
		files:       user
	}
}

// page_data.rs:7877
fn services_setting_7877() SettingItem {
	return SettingItem{
		source_line: 7877
		title:       'Cursor Blinking'
		description: 'Sets the cursor blinking behavior in the terminal.'
		field:       SettingField{
			source_line: 7877
			json_path:   'terminal.blinking'
			path:        'terminal.blinking'
		}
		files:       user
	}
}

// page_data.rs:7891
fn services_setting_7891() SettingItem {
	return SettingItem{
		source_line: 7891
		title:       'Alternate Scroll'
		description: 'Whether alternate scroll mode is active by default (converts mouse scroll to arrow keys in apps like Vim).'
		field:       SettingField{
			source_line: 7891
			json_path:   'terminal.alternate_scroll'
			path:        'terminal.alternate_scroll'
		}
		files:       user
	}
}

// page_data.rs:7914
fn services_setting_7914() SettingItem {
	return SettingItem{
		source_line: 7914
		title:       'Minimum Contrast'
		description: 'The minimum APCA perceptual contrast between foreground and background colors (0-106).'
		field:       SettingField{
			source_line: 7914
			json_path:   'terminal.minimum_contrast'
			path:        'terminal.minimum_contrast'
		}
		files:       user
	}
}

// page_data.rs:7943
fn services_setting_7943() SettingItem {
	return SettingItem{
		source_line: 7943
		title:       'Option As Meta'
		description: 'Whether the option key behaves as the meta key.'
		field:       SettingField{
			source_line: 7943
			json_path:   'terminal.option_as_meta'
			path:        'terminal.option_as_meta'
		}
		files:       user
	}
}

// page_data.rs:7962
fn services_setting_7962() SettingItem {
	return SettingItem{
		source_line: 7962
		title:       'Copy On Select'
		description: 'Whether selecting text in the terminal automatically copies to the system clipboard.'
		field:       SettingField{
			source_line: 7962
			json_path:   'terminal.copy_on_select'
			path:        'terminal.copy_on_select'
		}
		files:       user
	}
}

// page_data.rs:7981
fn services_setting_7981() SettingItem {
	return SettingItem{
		source_line: 7981
		title:       'Keep Selection On Copy'
		description: 'Whether to keep the text selection after copying it to the clipboard.'
		field:       SettingField{
			source_line: 7981
			json_path:   'terminal.keep_selection_on_copy'
			path:        'terminal.keep_selection_on_copy'
		}
		files:       user
	}
}

// page_data.rs:8004
fn services_setting_8004() SettingItem {
	return SettingItem{
		source_line: 8004
		title:       'Open Links In Mouse Mode'
		description: 'Whether cmd-click (ctrl-click on Linux and Windows) opens hyperlinks even when the terminal application has enabled mouse reporting. When disabled, these clicks are forwarded to the application; links can still be opened with shift-cmd-click.'
		field:       SettingField{
			source_line: 8004
			json_path:   'terminal.open_links_in_mouse_mode'
			path:        'terminal.open_links_in_mouse_mode'
		}
		files:       user
	}
}

// page_data.rs:8027
fn services_setting_8027() SettingItem {
	return SettingItem{
		source_line: 8027
		title:       'Audible Bell'
		description: 'Whether to play a sound when the BEL character (`\\a`, `0x07`) is printed'
		field:       SettingField{
			source_line: 8027
			json_path:   'terminal.bell'
			path:        'terminal.bell'
		}
		files:       user
	}
}

// page_data.rs:8047
fn services_setting_8047() SettingItem {
	return SettingItem{
		source_line: 8047
		title:       'Default Width'
		description: 'Default width when the terminal is docked to the left or right (in pixels).'
		field:       SettingField{
			source_line: 8047
			json_path:   'terminal.default_width'
			path:        'terminal.default_width'
		}
		files:       user
	}
}

// page_data.rs:8066
fn services_setting_8066() SettingItem {
	return SettingItem{
		source_line: 8066
		title:       'Default Height'
		description: 'Default height when the terminal is docked to the bottom (in pixels).'
		field:       SettingField{
			source_line: 8066
			json_path:   'terminal.default_height'
			path:        'terminal.default_height'
		}
		files:       user
	}
}

// page_data.rs:8091
fn services_setting_8091() SettingItem {
	return SettingItem{
		source_line: 8091
		title:       'Max Scroll History Lines'
		description: 'Maximum number of lines to keep in scrollback history (max: 100,000; 0 disables scrolling).'
		field:       SettingField{
			source_line: 8091
			json_path:   'terminal.max_scroll_history_lines'
			path:        'terminal.max_scroll_history_lines'
		}
		files:       user
	}
}

// page_data.rs:8114
fn services_setting_8114() SettingItem {
	return SettingItem{
		source_line: 8114
		title:       'Scroll Multiplier'
		description: 'The multiplier for scrolling in the terminal with the mouse wheel'
		field:       SettingField{
			source_line: 8114
			json_path:   'terminal.scroll_multiplier'
			path:        'terminal.scroll_multiplier'
		}
		files:       user
	}
}

// page_data.rs:8143
fn services_setting_8143() SettingItem {
	return SettingItem{
		source_line: 8143
		title:       'Breadcrumbs'
		description: 'Display the terminal title in breadcrumbs inside the terminal pane.'
		field:       SettingField{
			source_line: 8143
			json_path:   'terminal.toolbar.breadcrumbs'
			path:        'terminal.toolbar.breadcrumbs'
		}
		files:       user
	}
}

// page_data.rs:8176
fn services_setting_8176() SettingItem {
	return SettingItem{
		source_line: 8176
		title:       'Show Scrollbar'
		description: 'When to show the scrollbar in the terminal.'
		field:       SettingField{
			source_line: 8176
			json_path:   'terminal.scrollbar.show'
			path:        'terminal.scrollbar.show'
			pick_fn:     terminal_pick_show_scrollbar
		}
		files:       user
	}
}
