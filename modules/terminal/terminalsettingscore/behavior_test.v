module terminalsettingscore

import modules.settings.terminalsettings

fn defaults() terminalsettings.TerminalSettingsContent {
	return terminalsettings.TerminalSettingsContent{
		project: terminalsettings.ProjectTerminalSettingsContent{
			shell: terminalsettings.Shell{kind: .system}
			working_directory: terminalsettings.WorkingDirectory{kind: .current_project_directory}
			env: {'USER_ONLY': 'base', 'OVERRIDE': 'user'}
			detect_venv: terminalsettings.VenvSettings{enabled: true, directories: ['.venv'], has_directories: true}
			path_hyperlink_regexes: terminalsettings.PathHyperlinkRegexes{entries: [terminalsettings.single_line('default')]}
			path_hyperlink_timeout_ms: u64(500)
		}
		font_size: f32(14) font_family: 'Mono' font_fallbacks: ['Fallback']
		font_features: {'liga': terminalsettings.FontFeature(false), 'cv01': terminalsettings.FontFeature(u32(2))}
		font_weight: f32(500) line_height: terminalsettings.TerminalLineHeight{kind: .standard}
		cursor_shape: .bar blinking: .terminal_controlled alternate_scroll: .on option_as_meta: false
		copy_on_select: true keep_selection_on_copy: false open_links_in_mouse_mode: true button: true
		dock: .bottom starts_open: false flexible: true default_width: f32(640) default_height: f32(320)
		max_scroll_history_lines: u64(10000) scroll_multiplier: f32(1.5)
		toolbar: terminalsettings.TerminalToolbarContent{breadcrumbs: true}
		scrollbar: terminalsettings.ScrollbarSettingsContent{}
		minimum_contrast: f32(4.5) show_count_badge: true bell: .off
	}
}

fn test_every_resolved_field_and_owned_font_conversions() {
	content := SettingsContent{terminal: defaults()}
	settings := from_settings(&content)
	assert settings.shell.kind == .system
	assert settings.working_directory.kind == .current_project_directory
	assert (settings.font_size or { panic('font') }).value == 14
	assert settings.font_family or { panic('font') } == 'Mono'
	fallbacks := settings.font_fallbacks or { panic('fallbacks') }
	assert fallbacks.families == ['Fallback']
	features := settings.font_features or { panic('features') }
	assert features.values['liga'] == 0 && features.values['cv01'] == 2
	assert (settings.font_weight or { panic('weight') }).value == 500
	assert settings.line_height.kind == .standard
	assert settings.cursor_shape == .bar && settings.blinking == .terminal_controlled
	assert settings.alternate_scroll == .on && !settings.option_as_meta
	assert settings.copy_on_select && !settings.keep_selection_on_copy
	assert settings.open_links_in_mouse_mode && settings.button
	assert settings.dock == .bottom && !settings.starts_open && settings.flexible
	assert settings.default_width.value == 640 && settings.default_height.value == 320
	assert settings.detect_venv.enabled && settings.detect_venv.directories == ['.venv']
	assert settings.max_scroll_history_lines or { panic('history') } == 10000
	assert settings.scroll_multiplier == 1.5 && settings.toolbar.breadcrumbs
	assert settings.scrollbar.show == none && settings.minimum_contrast == 4.5
	assert settings.path_hyperlink_regexes == ['default'] && settings.path_hyperlink_timeout_ms == 500
	assert settings.show_count_badge && settings.bell == .off
	second := from_settings(&content)
	assert second.env['USER_ONLY'] == 'base'
}

fn test_project_subset_merges_nested_values_and_regex_inheritance() {
	local := terminalsettings.ProjectTerminalSettingsContent{
		shell: terminalsettings.Shell{kind: .with_arguments, program: 'fish', args: ['-l'], title_override: 'local'}
		env: {'OVERRIDE': 'project', 'NEW': 'added'}
		path_hyperlink_regexes: terminalsettings.PathHyperlinkRegexes{entries: [terminalsettings.multi_line(['(?x)', '# comment', 'local']), terminalsettings.single_line('...'), terminalsettings.multi_line(['...'])]}
		path_hyperlink_timeout_ms: u64(17)
	}
	content := SettingsContent{terminal: defaults(), project: ProjectSettingsContent{terminal: local}}
	settings := from_settings(&content)
	assert settings.shell.program == 'fish' && settings.shell.args == ['-l']
	assert settings.shell.title_override or { panic('title') } == 'local'
	assert settings.env['USER_ONLY'] == 'base' && settings.env['OVERRIDE'] == 'project' && settings.env['NEW'] == 'added'
	assert settings.path_hyperlink_regexes == ['(?x)\n# comment\nlocal', 'default', '...']
	assert settings.path_hyperlink_timeout_ms == 17
	assert settings.font_family or { panic('family') } == 'Mono'
	user := (content.terminal or { panic('content') }).clone()
	env := (user.project.env or { panic('env') }).clone()
	assert env['OVERRIDE'] == 'user'
}

fn test_optional_fonts_and_clear_regex_list_remain_optional_and_empty() {
	mut user := defaults()
	user.font_size = none
	user.font_family = none
	user.font_fallbacks = none
	user.font_features = none
	user.font_weight = none
	user.max_scroll_history_lines = none
	content := SettingsContent{terminal: user, project: ProjectSettingsContent{terminal: terminalsettings.ProjectTerminalSettingsContent{path_hyperlink_regexes: terminalsettings.PathHyperlinkRegexes{}}}}
	settings := from_settings(&content)
	assert settings.font_size == none && settings.font_family == none && settings.font_fallbacks == none
	assert settings.font_features == none && settings.font_weight == none
	assert settings.max_scroll_history_lines == none && settings.path_hyperlink_regexes.len == 0
}

fn test_all_shell_and_cursor_variants() {
	program := settings_shell_to_task_shell(terminalsettings.Shell{kind: .program, program: 'bash'})
	assert program.kind == .program && program.program == 'bash'
	assert cursor_shape_from(.block) == .block
	assert cursor_shape_from(.underline) == .underline
	assert cursor_shape_from(.bar) == .bar
	assert cursor_shape_from(.hollow) == .hollow
}

fn test_resolved_settings_outlive_inputs() {
	settings := detached_settings()
	assert settings.env['USER_ONLY'] == 'base'
	assert settings.path_hyperlink_regexes == ['default']
	assert settings.font_family or { panic('font') } == 'Mono'
}

fn detached_settings() TerminalSettings {
	content := SettingsContent{terminal: defaults()}
	return from_settings(&content)
}
