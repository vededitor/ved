// SPDX-License-Identifier: GPL-3.0-or-later
module vscodeimport

import json2

pub fn (s &VsCodeSettings) settings_content() SettingsContent {
	mut values := Section{
		fields: {
			'base_keymap': '"VSCode"'
		}
	}
	put_string(s, mut values, 'proxy', 'http.proxy')
	put_enum(s, mut values, 'reduce_motion', 'workbench.reduceMotion', {
		'on':  '"on"'
		'off': '"off"'
	})
	mut sections := map[string]Section{}
	sections['editor'] = s.editor_settings_content()
	sections['project'] = s.project_settings_content()
	sections['theme'] = s.theme_settings_content()
	sections['workspace'] = s.workspace_settings_content()
	sections['extension'] = Section{}
	sections['remote'] = Section{}
	optional := {
		'agent':         s.agent_settings_content()
		'git':           s.git_settings_content()
		'git_panel':     s.git_panel_settings_content()
		'node':          s.node_binary_settings()
		'outline_panel': s.outline_panel_settings_content()
		'preview_tabs':  s.preview_tabs_settings_content()
		'project_panel': s.project_panel_settings_content()
		'status_bar':    s.status_bar_settings_content()
		'tab_bar':       s.tab_bar_settings_content()
		'tabs':          s.item_settings_content()
		'telemetry':     s.telemetry_settings_content()
		'terminal':      s.terminal_settings_content()
	}
	for name, section in optional { if section.fields.len > 0 { sections[name] = section.clone() } }
	if history := s.read_u64('workbench.commandPalette.history') {
		sections['command_palette'] = Section{
			fields: {
				'use_command_history': (history > 0).str()
			}
		}
	}
	rules := s.semantic_token_rules()
	if rules.fields.len > 0 {
		sections['global_lsp_settings'] = Section{
			fields: {
				'semantic_token_rules': rules.json()
			}
		}
	}
	return SettingsContent{ sections: sections, values: values }
}

pub fn translate_vscode_window_title_format(template &string) string {
	mut translated := ''
	mut start := 0
	// Workspace owns the runtime template parser, so the VS Code importer keeps
	// its own small placeholder scan here instead of depending on that crate.
	for {
		tail := (*template)[start..]
		offset := tail.index('\${') or { break }
		variable_start := start + offset
		translated += (*template)[start..variable_start]
		content_start := variable_start + 2
		remaining := (*template)[content_start..]
		end_offset := remaining.index('}') or {
			translated += (*template)[variable_start..]
			return translated
		}
		content_end := content_start + end_offset
		variable := (*template)[content_start..content_end]
		if variable in ['projectName', 'fileName', 'filePath', 'relativePath', 'fileStem', 'remoteHost',
			'appName', 'branch', 'separator'] {
			translated += (*template)[variable_start..content_end + 1]
		} else {
			// Keep VS Code alias support in the importer so native Zed settings
			// only expose the documented placeholder names.
			replacement := match variable {
				'rootName' { '\${projectName}' }
				'activeEditorShort' { '\${fileName}' }
				'activeEditorMedium' { '\${relativePath}' }
				'activeEditorLong' { '\${filePath}' }
				'activeRepositoryBranchName' { '\${branch}' }
				// VS Code's `${remoteName}` is a provider label such as `SSH`, while
				// Zed's `${remoteName}` resolves to the connection's name or host,
				// so the token is dropped rather than imported with mismatched
				// semantics.
				else { '' }
			}
			translated += replacement
		}
		start = content_end + 1
	}
	translated += (*template)[start..]
	return translated
}

// JSON encodes strings without changing their title-placeholder contents.
pub fn encode_title(template &string) string {
	return json2.encode(translate_vscode_window_title_format(template))
}
