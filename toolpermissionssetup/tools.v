module toolpermissionssetup

import sync.arc

pub const hardcoded_rules_description = '`rm -rf` commands are always blocked when run on `\$HOME`, `~`, `.`, `..`, or `/`'
pub const settings_disclaimer = 'Note: custom tool permissions only apply to the Zed native agent and don’t extend to external agents connected through the Agent Client Protocol (ACP).'

/// Tools that support permission rules
pub const tools = [
	ToolInfo{ id: 'terminal', name: 'Terminal', description: 'Commands executed in the terminal', regex_explanation: 'Patterns are matched against each command in the input. Commands chained with &&, ||, ;, or pipes are split and checked individually.' },
	ToolInfo{ id: 'edit_file', name: 'Edit File', description: 'File editing operations', regex_explanation: 'Patterns are matched against the file path being edited.' },
	ToolInfo{ id: 'write_file', name: 'Write File', description: 'File creation and overwrite operations', regex_explanation: 'Patterns are matched against the file path being written.' },
	ToolInfo{ id: 'delete_path', name: 'Delete Path', description: 'File and directory deletion', regex_explanation: 'Patterns are matched against the path being deleted.' },
	ToolInfo{ id: 'copy_path', name: 'Copy Path', description: 'File and directory copying', regex_explanation: 'Patterns are matched independently against the source path and the destination path. Enter either path below to test.' },
	ToolInfo{ id: 'move_path', name: 'Move Path', description: 'File and directory moves/renames', regex_explanation: 'Patterns are matched independently against the source path and the destination path. Enter either path below to test.' },
	ToolInfo{ id: 'create_directory', name: 'Create Directory', description: 'Directory creation', regex_explanation: 'Patterns are matched against the directory path being created.' },
	ToolInfo{ id: 'fetch', name: 'Fetch', description: 'HTTP requests to URLs', regex_explanation: 'Patterns are matched against the URL being fetched.' },
	ToolInfo{ id: 'search_web', name: 'Web Search', description: 'Web search queries', regex_explanation: 'Patterns are matched against the search query.' },
	ToolInfo{ id: 'skill', name: 'Skill', description: 'Loading agent skill instructions', regex_explanation: "Patterns are matched against the absolute path to the skill's SKILL.md file." },
]

pub fn const_str_eq(a &string, b &string) bool {
	if a.len != b.len { return false }
	mut i := 0
	for i < a.len {
		if (*a)[i] != (*b)[i] { return false }
		i++
	}
	return true
}

/// Finds the index of a tool in `TOOLS` by its ID. Panics (compile error in
/// const context) if the ID is not found, so every macro-generated render
/// function is validated at compile time.
pub fn tool_index(id &string) int {
	for i in 0 .. tools.len { if const_str_eq(&tools[i].id, id) { return i } }
	panic('tool ID not found in TOOLS array')
}

// fallback
pub fn get_tool_render_fn(id &string) RenderToolFn {
	return match *id {
		'terminal' { render_terminal_tool_config }
		'edit_file' { render_edit_file_tool_config }
		'write_file' { render_write_file_tool_config }
		'delete_path' { render_delete_path_tool_config }
		'copy_path' { render_copy_path_tool_config }
		'move_path' { render_move_path_tool_config }
		'create_directory' { render_create_directory_tool_config }
		'fetch' { render_fetch_tool_config }
		'search_web' { render_web_search_tool_config }
		'skill' { render_skill_tool_config }
		else { render_terminal_tool_config }
	}
}

pub fn render_terminal_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[0], window, scroll, mut host)
}

pub fn render_edit_file_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[1], window, scroll, mut host)
}

pub fn render_write_file_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[2], window, scroll, mut host)
}

pub fn render_delete_path_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[3], window, scroll, mut host)
}

pub fn render_copy_path_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[4], window, scroll, mut host)
}

pub fn render_move_path_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[5], window, scroll, mut host)
}

pub fn render_create_directory_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[6], window, scroll, mut host)
}

pub fn render_fetch_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[7], window, scroll, mut host)
}

pub fn render_web_search_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[8], window, scroll, mut host)
}

pub fn render_skill_tool_config(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	return render_tool_config_page(&tools[9], window, scroll, mut host)
}
