// vtest vflags: -ownership
module vscodeimport

import json2

fn settings(raw string) VsCodeSettings {
	return parse_settings(&raw, .vscode, '/settings.json', .linux) or { panic(err) }
}

fn fixture(_ &string, request &Request) !Reply {
	match request.op {
		.candidate_paths { return Reply{ paths: ['/first.json', '/last.json'] } }
		.is_file { return Reply{ present: true } }
		.load {
			assert request.path == '/last.json'
			return Reply{ text: '{"editor.fontSize":14}' }
		}
	}
}

fn test_load_and_owned_read_results() {
	host := new_host('fixture', fixture)
	loaded := load_user_settings(.cursor, &host, .linux) or { panic(err) }
	assert *loaded.path.get() == '/last.json'
	assert loaded.source.str() == 'Cursor'
	assert loaded.read_f32('editor.fontSize') or { panic('font') } == 14
	copy := loaded.clone()
	assert loaded.path.strong_count() == 2
	assert copy.read_f32('editor.fontSize') or { panic('copy') } == 14
	raw := '{"maximum":18446744073709551615,"negative":-1,"too_large":4294967296,"decimal":12.5}'
	s := settings(raw)
	assert s.read_u64('maximum') or { panic('u64') } == u64(18446744073709551615)
	assert s.read_u32('too_large') == none
	assert s.read_u64('negative') == none
	assert s.read_u64('decimal') == none
}

fn test_fonts_titles_and_lenient_json() {
	font_name := '"A, B", \'C D\', monospace, '
	font_json := json2.encode(font_name)
	s := settings('{/* comment */ "editor.fontFamily":${font_json},"window.title":"\${rootName} | \${activeEditorShort} \${remoteName}",}')
	fonts := s.read_fonts('editor.fontFamily')
	assert fonts.primary or { panic('font') } == 'A, B'
	assert fonts.fallbacks == ['C D', 'monospace']
	assert s.read_window_title_format() or { panic('title') } == '\${projectName} | \${fileName} '
	unfinished := 'left \${unknown'
	assert translate_vscode_window_title_format(&unfinished) == unfinished
	empty := settings('{"window.title":" \${remoteName} "}')
	assert empty.read_window_title_format() == none
}

fn test_editor_language_gates() {
	s := settings('{"editor.cursorBlinking":"solid","editor.cursorStyle":"line-thin","editor.hover.delay":250,"editor.minimap.enabled":false,"editor.formatOnSave":false,"editor.formatOnSaveMode":"modifications","editor.insertSpaces":false,"editor.tabSize":0,"editor.renderWhitespace":"unknown","editor.guides.indentation":false,"editor.rulers":[80,-1,"100",120],"editor.suggest.showWords":true}')
	editor := s.editor_settings_content()
	assert editor.fields['cursor_blink'] == 'false'
	assert editor.fields['cursor_shape'] == '"bar"'
	assert editor.fields['hover_popover_delay'] == '250'
	assert editor.fields['minimap'].contains('"show":"never"')
	language := s.default_language_settings_content()
	assert language.fields['format_on_save'] == '"off"'
	assert language.fields['hard_tabs'] == 'true'
	assert 'tab_size' !in language.fields
	assert language.fields['show_whitespaces'] == '"none"'
	assert language.fields['wrap_guides'] == '[80,120]'
	assert language.fields['completions'] == '{"words":"enabled"}'
}

fn test_patterns_associations_and_mcp() {
	s := settings('{"files.associations":{"*.foo":"Rust","*.bar":"Rust","bad":10},"files.exclude":{"":true,"...":true,"z":true,"a":true,"disabled":false,"conditional":{"when":"yes"}},"files.readonlyInclude":{"secret":true},"files.readonlyExclude":{"allowed":true},"cursor.general.globalCursorIgnoreList":["","...","build/**",3],"mcp":{"valid":{"command":"server","args":["arg"],"env":{"X":"Y"}},"invalid":{"command":"server","args":[1]}}}')
	associations := s.file_types()
	assert associations.fields.len == 1
	assert associations.fields['Rust'].contains('*.foo')
	worktree := s.worktree_settings_content()
	assert worktree.fields['file_scan_exclusions'] == '["a","z","..."]'
	assert 'read_only_files' !in worktree.fields
	assert s.edit_predictions_settings_content().fields['disabled_globs'] == '["build/**","..."]'
	servers := s.context_servers()
	assert servers.fields.len == 1
	assert 'valid' in servers.fields
}

fn test_semantic_styles_and_terminal() {
	s := settings('{"editor.semanticTokenColorCustomizations":{"rules":{"type":{"bold":false,"italic":false,"fontStyle":"bold italic","underline":true,"foreground":"#abc","background":"oops"},"ignored":"red"}},"terminal.integrated.env.linux":{"PLAIN":"hello","SUB":"$HOME","COUNT":3},"terminal.integrated.linuxExec":"bash","terminal.integrated.enableBell":"both","terminal.integrated.cursorBlinking":false,"terminal.integrated.lineHeight":1.2}')
	rules := s.semantic_token_rules().fields['rules']
	assert rules.contains('"font_weight":"bold"')
	assert rules.contains('"font_style":"italic"')
	assert rules.contains('"foreground_color"')
	assert !rules.contains('background_color')
	terminal := s.terminal_settings_content()
	assert terminal.fields['blinking'] == '"off"'
	assert terminal.fields['bell'] == '"system"'
	project := s.project_terminal_settings_content()
	assert !project.fields['env'].contains('SUB')
	assert project.fields['env'].contains('\\"hello\\"')
	assert project.fields['shell'] == '{"program":"bash"}'
	invalid := '"abc"'
	assert color(&invalid) == none
}

fn test_workspace_and_panel_precedence() {
	s := settings('{"files.autoSave":"afterDelay","window.confirmBeforeClose":"keyboardOnly","workbench.editor.limit.enabled":true,"workbench.editor.limit.value":5,"files.simpleDialog.enable":true,"window.nativeFullScreen":false,"accessibility.dimUnfocused.enabled":true,"accessibility.dimUnfocused.opacity":0.5,"explorer.decorations.badges":false,"explorer.decorations.colors":false,"git.decorations.enabled":true,"telemetry.telemetryLevel":"error","workbench.commandPalette.history":0}')
	workspace := s.workspace_settings_content()
	assert workspace.fields['autosave'] == '{"after_delay":{"milliseconds":1000}}'
	assert workspace.fields['confirm_quit'] == 'true'
	assert workspace.fields['max_tabs'] == '5'
	assert workspace.fields['use_system_path_prompts'] == 'false'
	panel := s.project_panel_settings_content()
	assert panel.fields['git_status'] == 'false'
	assert panel.fields['show_diagnostics'] == '"off"'
	telemetry := s.telemetry_settings_content()
	assert telemetry.fields == {
		'metrics':     'false'
		'diagnostics': 'true'
	}
	all := s.settings_content()
	assert all.values.fields['base_keymap'] == '"VSCode"'
	assert all.sections['command_palette'].fields['use_command_history'] == 'false'
	assert all.sections['editor'].fields['minimap'].contains('"show":"always"')
}
