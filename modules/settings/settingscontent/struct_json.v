// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned settings_content.rs; see generate_types.py.
module settingscontent

import modules.settings.themecontent
import modules.settings.languagecontent
import json2

pub fn settings_content_from_json(source &string, host &SiblingCodecs) !SettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_settings_content(source, host, mut context)
}

fn decode_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !SettingsContent {
	known := ['command_palette', 'file_finder', 'call_hierarchy', 'git_panel', 'git_graph', 'tabs',
		'tab_bar', 'tab_switcher', 'status_bar', 'preview_tabs', 'agent', 'agent_servers', 'audio',
		'auto_update', 'base_keymap', 'collaboration_panel', 'debugger', 'diagnostics', 'git',
		'global_lsp_settings', 'image_viewer', 'markdown_preview', 'repl', 'helix_mode', 'hide_mouse',
		'journal', 'log', 'line_indicator_format', 'language_models', 'copilot', 'outline_panel',
		'project_panel', 'node', 'proxy', 'reduce_motion', 'server_url', 'credentials_url', 'session',
		'telemetry', 'terminal', 'title_bar', 'vim_mode', 'calls', 'which_key', 'vim', 'modeline_lines',
		'feature_flags', 'instrumentation']
	source := normalize_json(input)!
	members := json_members(&source, json_root_span(&source)!)!
	fields := raw_fields(&members)
	mut result := SettingsContent{}
	if span := fields['command_palette'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_command_palette_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'command_palette: ' + err.msg()
				accepted = false
				CommandPaletteSettingsContent{}
			}
			if accepted { result.command_palette = parsed }
		}
	}
	if span := fields['file_finder'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_file_finder_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'file_finder: ' + err.msg()
				accepted = false
				FileFinderSettingsContent{}
			}
			if accepted { result.file_finder = parsed }
		}
	}
	if span := fields['call_hierarchy'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_call_hierarchy_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'call_hierarchy: ' + err.msg()
				accepted = false
				CallHierarchySettingsContent{}
			}
			if accepted { result.call_hierarchy = parsed }
		}
	}
	if span := fields['git_panel'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_git_panel_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'git_panel: ' + err.msg()
				accepted = false
				GitPanelSettingsContent{}
			}
			if accepted { result.git_panel = parsed }
		}
	}
	if span := fields['git_graph'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_git_graph_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'git_graph: ' + err.msg()
				accepted = false
				GitGraphSettingsContent{}
			}
			if accepted { result.git_graph = parsed }
		}
	}
	if span := fields['tabs'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_item_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'tabs: ' + err.msg()
				accepted = false
				ItemSettingsContent{}
			}
			if accepted { result.tabs = parsed }
		}
	}
	if span := fields['tab_bar'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_tab_bar_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'tab_bar: ' + err.msg()
				accepted = false
				TabBarSettingsContent{}
			}
			if accepted { result.tab_bar = parsed }
		}
	}
	if span := fields['tab_switcher'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_tab_switcher_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'tab_switcher: ' + err.msg()
				accepted = false
				TabSwitcherSettingsContent{}
			}
			if accepted { result.tab_switcher = parsed }
		}
	}
	if span := fields['status_bar'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_status_bar_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'status_bar: ' + err.msg()
				accepted = false
				StatusBarSettingsContent{}
			}
			if accepted { result.status_bar = parsed }
		}
	}
	if span := fields['preview_tabs'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_preview_tabs_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'preview_tabs: ' + err.msg()
				accepted = false
				PreviewTabsSettingsContent{}
			}
			if accepted { result.preview_tabs = parsed }
		}
	}
	if span := fields['agent'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_agent_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'agent: ' + err.msg()
				accepted = false
				AgentSettingsContent{}
			}
			if accepted { result.agent = parsed }
		}
	}
	if span := fields['agent_servers'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_all_agent_servers_settings(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'agent_servers: ' + err.msg()
				accepted = false
				AllAgentServersSettings{}
			}
			if accepted { result.agent_servers = parsed }
		}
	}
	if span := fields['audio'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_audio_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'audio: ' + err.msg()
				accepted = false
				AudioSettingsContent{}
			}
			if accepted { result.audio = parsed }
		}
	}
	if span := fields['auto_update'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'auto_update: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.auto_update = parsed }
		}
	}
	if span := fields['base_keymap'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := base_keymap_content_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'base_keymap: ' + err.msg()
				accepted = false
				BaseKeymapContent.zed
			}
			if accepted { result.base_keymap = parsed }
		}
	}
	if span := fields['collaboration_panel'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_panel_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'collaboration_panel: ' + err.msg()
				accepted = false
				PanelSettingsContent{}
			}
			if accepted { result.collaboration_panel = parsed }
		}
	}
	if span := fields['debugger'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_debugger_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'debugger: ' + err.msg()
				accepted = false
				DebuggerSettingsContent{}
			}
			if accepted { result.debugger = parsed }
		}
	}
	if span := fields['diagnostics'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_diagnostics_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'diagnostics: ' + err.msg()
				accepted = false
				DiagnosticsSettingsContent{}
			}
			if accepted { result.diagnostics = parsed }
		}
	}
	if span := fields['git'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_git_settings(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'git: ' + err.msg()
				accepted = false
				GitSettings{}
			}
			if accepted { result.git = parsed }
		}
	}
	if span := fields['global_lsp_settings'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_global_lsp_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'global_lsp_settings: ' + err.msg()
				accepted = false
				GlobalLspSettingsContent{}
			}
			if accepted { result.global_lsp_settings = parsed }
		}
	}
	if span := fields['image_viewer'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_image_viewer_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'image_viewer: ' + err.msg()
				accepted = false
				ImageViewerSettingsContent{}
			}
			if accepted { result.image_viewer = parsed }
		}
	}
	if span := fields['markdown_preview'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_markdown_preview_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'markdown_preview: ' + err.msg()
				accepted = false
				MarkdownPreviewSettingsContent{}
			}
			if accepted { result.markdown_preview = parsed }
		}
	}
	if span := fields['repl'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_repl_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'repl: ' + err.msg()
				accepted = false
				ReplSettingsContent{}
			}
			if accepted { result.repl = parsed }
		}
	}
	if span := fields['helix_mode'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'helix_mode: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.helix_mode = parsed }
		}
	}
	if span := fields['hide_mouse'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := hide_mouse_mode_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'hide_mouse: ' + err.msg()
				accepted = false
				HideMouseMode.on_typing_and_action
			}
			if accepted { result.hide_mouse = parsed }
		}
	}
	if span := fields['journal'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_journal_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'journal: ' + err.msg()
				accepted = false
				JournalSettingsContent{}
			}
			if accepted { result.journal = parsed }
		}
	}
	if span := fields['log'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_map_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'log: ' + err.msg()
				accepted = false
				map[string]string{}
			}
			if accepted { result.log = parsed }
		}
	}
	if span := fields['line_indicator_format'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := line_indicator_format_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'line_indicator_format: ' + err.msg()
				accepted = false
				LineIndicatorFormat.long
			}
			if accepted { result.line_indicator_format = parsed }
		}
	}
	if span := fields['language_models'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_all_language_model_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'language_models: ' + err.msg()
				accepted = false
				AllLanguageModelSettingsContent{}
			}
			if accepted { result.language_models = parsed }
		}
	}
	if span := fields['copilot'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_copilot_settings_content(&raw, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'copilot: ' + err.msg()
				accepted = false
				languagecontent.CopilotSettingsContent{}
			}
			if accepted { result.copilot = parsed }
		}
	}
	if span := fields['outline_panel'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_outline_panel_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'outline_panel: ' + err.msg()
				accepted = false
				OutlinePanelSettingsContent{}
			}
			if accepted { result.outline_panel = parsed }
		}
	}
	if span := fields['project_panel'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_project_panel_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'project_panel: ' + err.msg()
				accepted = false
				ProjectPanelSettingsContent{}
			}
			if accepted { result.project_panel = parsed }
		}
	}
	if span := fields['node'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_node_binary_settings(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'node: ' + err.msg()
				accepted = false
				NodeBinarySettings{}
			}
			if accepted { result.node = parsed }
		}
	}
	if span := fields['proxy'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'proxy: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.proxy = parsed }
		}
	}
	if span := fields['reduce_motion'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := reduce_motion_mode_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'reduce_motion: ' + err.msg()
				accepted = false
				ReduceMotionMode.off
			}
			if accepted { result.reduce_motion = parsed }
		}
	}
	if span := fields['server_url'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'server_url: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.server_url = parsed }
		}
	}
	if span := fields['credentials_url'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'credentials_url: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.credentials_url = parsed }
		}
	}
	if span := fields['session'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_session_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'session: ' + err.msg()
				accepted = false
				SessionSettingsContent{}
			}
			if accepted { result.session = parsed }
		}
	}
	if span := fields['telemetry'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_telemetry_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'telemetry: ' + err.msg()
				accepted = false
				TelemetrySettingsContent{}
			}
			if accepted { result.telemetry = parsed }
		}
	}
	if span := fields['terminal'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_terminal_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal: ' + err.msg()
				accepted = false
				TerminalSettingsContent{}
			}
			if accepted { result.terminal = parsed }
		}
	}
	if span := fields['title_bar'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_title_bar_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'title_bar: ' + err.msg()
				accepted = false
				TitleBarSettingsContent{}
			}
			if accepted { result.title_bar = parsed }
		}
	}
	if span := fields['vim_mode'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim_mode: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.vim_mode = parsed }
		}
	}
	if span := fields['calls'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_call_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'calls: ' + err.msg()
				accepted = false
				CallSettingsContent{}
			}
			if accepted { result.calls = parsed }
		}
	}
	if span := fields['which_key'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_which_key_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'which_key: ' + err.msg()
				accepted = false
				WhichKeySettingsContent{}
			}
			if accepted { result.which_key = parsed }
		}
	}
	if span := fields['vim'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_vim_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim: ' + err.msg()
				accepted = false
				VimSettingsContent{}
			}
			if accepted { result.vim = parsed }
		}
	}
	if span := fields['modeline_lines'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'modeline_lines: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.modeline_lines = parsed }
		}
	}
	if span := fields['feature_flags'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := feature_flags_map_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'feature_flags: ' + err.msg()
				accepted = false
				FeatureFlagsMap{}
			}
			if accepted { result.feature_flags = parsed }
		}
	}
	if span := fields['instrumentation'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_instrumentation_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'instrumentation: ' + err.msg()
				accepted = false
				InstrumentationSettingsContent{}
			}
			if accepted { result.instrumentation = parsed }
		}
	}
	rest := object_without(&source, &members, &known)
	result.project = decode_project_settings_content(&rest, host, mut context)!
	result.theme = decode_box_theme_settings_content(&rest, host, mut context)!
	result.extension = decode_extension_settings_content(&rest, host, mut context)!
	result.workspace = decode_workspace_settings_content(&rest, host, mut context)!
	result.editor = decode_editor_settings_content(&rest, host, mut context)!
	result.remote = decode_remote_settings_content(&rest, host, mut context)!
	return result
}

pub fn (value &SettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	project_text := value.project.to_json(host)
	if project_text.len > 2 { fields << project_text[1..project_text.len - 1] }
	theme_text := value.theme.as_ref().to_json()
	if theme_text.len > 2 { fields << theme_text[1..theme_text.len - 1] }
	extension_text := value.extension.to_json(host)
	if extension_text.len > 2 { fields << extension_text[1..extension_text.len - 1] }
	workspace_text := value.workspace.to_json(host)
	if workspace_text.len > 2 { fields << workspace_text[1..workspace_text.len - 1] }
	editor_text := value.editor.to_json(host)
	if editor_text.len > 2 { fields << editor_text[1..editor_text.len - 1] }
	remote_text := value.remote.to_json(host)
	if remote_text.len > 2 { fields << remote_text[1..remote_text.len - 1] }
	if item := value.command_palette { fields << '"command_palette":' + item.to_json(host) }
	if item := value.file_finder { fields << '"file_finder":' + item.to_json(host) }
	if item := value.call_hierarchy { fields << '"call_hierarchy":' + item.to_json(host) }
	if item := value.git_panel { fields << '"git_panel":' + item.to_json(host) }
	if item := value.git_graph { fields << '"git_graph":' + item.to_json(host) }
	if item := value.tabs { fields << '"tabs":' + item.to_json(host) }
	if item := value.tab_bar { fields << '"tab_bar":' + item.to_json(host) }
	if item := value.tab_switcher { fields << '"tab_switcher":' + item.to_json(host) }
	if item := value.status_bar { fields << '"status_bar":' + item.to_json(host) }
	if item := value.preview_tabs { fields << '"preview_tabs":' + item.to_json(host) }
	if item := value.agent { fields << '"agent":' + item.to_json(host) }
	if item := value.agent_servers { fields << '"agent_servers":' + item.to_json(host) }
	if item := value.audio { fields << '"audio":' + item.to_json(host) }
	if item := value.auto_update { fields << '"auto_update":' + json2.encode(item) }
	if item := value.base_keymap { fields << '"base_keymap":' + item.to_json() }
	if item := value.collaboration_panel { fields << '"collaboration_panel":' + item.to_json(host) }
	if item := value.debugger { fields << '"debugger":' + item.to_json(host) }
	if item := value.diagnostics { fields << '"diagnostics":' + item.to_json(host) }
	if item := value.git { fields << '"git":' + item.to_json(host) }
	if item := value.global_lsp_settings { fields << '"global_lsp_settings":' + item.to_json(host) }
	if item := value.image_viewer { fields << '"image_viewer":' + item.to_json(host) }
	if item := value.markdown_preview { fields << '"markdown_preview":' + item.to_json(host) }
	if item := value.repl { fields << '"repl":' + item.to_json(host) }
	if item := value.helix_mode { fields << '"helix_mode":' + json2.encode(item) }
	if item := value.hide_mouse { fields << '"hide_mouse":' + item.to_json() }
	if item := value.journal { fields << '"journal":' + item.to_json(host) }
	if item := value.log { fields << '"log":' + string_map_to_json(&item, false) }
	if item := value.line_indicator_format { fields << '"line_indicator_format":' + item.to_json() }
	if item := value.language_models { fields << '"language_models":' + item.to_json(host) }
	if item := value.copilot { fields << '"copilot":' + item.to_json() }
	if item := value.outline_panel { fields << '"outline_panel":' + item.to_json(host) }
	if item := value.project_panel { fields << '"project_panel":' + item.to_json(host) }
	if item := value.node { fields << '"node":' + item.to_json(host) }
	if item := value.proxy { fields << '"proxy":' + json2.encode(item) }
	if item := value.reduce_motion { fields << '"reduce_motion":' + item.to_json() }
	if item := value.server_url { fields << '"server_url":' + json2.encode(item) }
	if item := value.credentials_url { fields << '"credentials_url":' + json2.encode(item) }
	if item := value.session { fields << '"session":' + item.to_json(host) }
	if item := value.telemetry { fields << '"telemetry":' + item.to_json(host) }
	if item := value.terminal { fields << '"terminal":' + item.to_json(host) }
	if item := value.title_bar { fields << '"title_bar":' + item.to_json(host) }
	if item := value.vim_mode { fields << '"vim_mode":' + json2.encode(item) }
	if item := value.calls { fields << '"calls":' + item.to_json(host) }
	if item := value.which_key { fields << '"which_key":' + item.to_json(host) }
	if item := value.vim { fields << '"vim":' + item.to_json(host) }
	if item := value.modeline_lines { fields << '"modeline_lines":' + json2.encode(item) }
	if item := value.feature_flags { fields << '"feature_flags":' + item.to_json() }
	if item := value.instrumentation { fields << '"instrumentation":' + item.to_json(host) }
	return '{' + fields.join(',') + '}'
}

pub fn instrumentation_settings_content_from_json(source &string, host &SiblingCodecs) !InstrumentationSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_instrumentation_settings_content(source, host, mut context)
}

fn decode_instrumentation_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !InstrumentationSettingsContent {
	known := ['performance_profiler']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := InstrumentationSettingsContent{}
	if span := fields['performance_profiler'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_performance_profiler_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'performance_profiler: ' + err.msg()
				accepted = false
				PerformanceProfilerSettingsContent{}
			}
			if accepted { result.performance_profiler = parsed }
		}
	}
	return result
}

pub fn (value &InstrumentationSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.performance_profiler {
		fields << '"performance_profiler":' + item.to_json(host)
	}
	return '{' + fields.join(',') + '}'
}

pub fn performance_profiler_settings_content_from_json(source &string, host &SiblingCodecs) !PerformanceProfilerSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_performance_profiler_settings_content(source, host, mut context)
}

fn decode_performance_profiler_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !PerformanceProfilerSettingsContent {
	known := ['enabled']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := PerformanceProfilerSettingsContent{}
	if span := fields['enabled'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'enabled: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.enabled = parsed }
		}
	}
	return result
}

pub fn (value &PerformanceProfilerSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.enabled { fields << '"enabled":' + json2.encode(item) }
	return '{' + fields.join(',') + '}'
}

pub fn settings_profile_from_json(source &string, host &SiblingCodecs) !SettingsProfile {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_settings_profile(source, host, mut context)
}

fn decode_settings_profile(input &string, host &SiblingCodecs, mut context DecodeContext) !SettingsProfile {
	known := ['base', 'settings']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := SettingsProfile{}
	if span := fields['base'] {
		raw := source[span.start..span.end]
		result.base = profile_base_from_json(&raw)!
	}
	if span := fields['settings'] {
		raw := source[span.start..span.end]
		result.settings = decode_box_settings_content(&raw, host, mut context)!
	}
	return result
}

pub fn (value &SettingsProfile) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	fields << '"base":' + value.base.to_json()
	fields << '"settings":' + value.settings.as_ref().to_json(host)
	return '{' + fields.join(',') + '}'
}

pub fn user_settings_content_from_json(source &string, host &SiblingCodecs) !UserSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_user_settings_content(source, host, mut context)
}

fn decode_user_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !UserSettingsContent {
	known := ['profiles']
	source := normalize_json(input)!
	members := json_members(&source, json_root_span(&source)!)!
	fields := raw_fields(&members)
	mut result := UserSettingsContent{}
	if span := fields['profiles'] {
		raw := source[span.start..span.end]
		result.profiles = decode_profiles(&raw, host, mut context)!
	}
	rest := object_without(&source, &members, &known)
	result.content = decode_box_settings_content(&rest, host, mut context)!
	result.release_channel_overrides = decode_release_channel_overrides(&rest, host, mut context)!
	result.platform_overrides = decode_platform_overrides(&rest, host, mut context)!
	return result
}

pub fn (value &UserSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	content_text := value.content.as_ref().to_json(host)
	if content_text.len > 2 { fields << content_text[1..content_text.len - 1] }
	release_channel_overrides_text := value.release_channel_overrides.to_json(host)
	if release_channel_overrides_text.len > 2 {
		fields << release_channel_overrides_text[1..release_channel_overrides_text.len - 1]
	}
	platform_overrides_text := value.platform_overrides.to_json(host)
	if platform_overrides_text.len > 2 {
		fields << platform_overrides_text[1..platform_overrides_text.len - 1]
	}
	fields << '"profiles":' + value.profiles.to_json(host)
	return '{' + fields.join(',') + '}'
}

pub fn extensions_settings_content_from_json(source &string, host &SiblingCodecs) !ExtensionsSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_extensions_settings_content(source, host, mut context)
}

fn decode_extensions_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !ExtensionsSettingsContent {
	known := ['all_languages']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 1 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := ExtensionsSettingsContent{}
	if span := fields['all_languages'] {
		raw := source[span.start..span.end]
		result.all_languages = decode_all_language_settings_content(&raw, mut context)!
	} else {
		return error('missing field all_languages')
	}
	return result
}

pub fn (value &ExtensionsSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	fields << '"all_languages":' + value.all_languages.to_json()
	return '{' + fields.join(',') + '}'
}

pub fn audio_settings_content_from_json(source &string, host &SiblingCodecs) !AudioSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_audio_settings_content(source, host, mut context)
}

fn decode_audio_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !AudioSettingsContent {
	known := ['experimental.output_audio_device', 'experimental.input_audio_device']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := AudioSettingsContent{}
	if span := fields['experimental.output_audio_device'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := audio_output_device_name_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'experimental.output_audio_device: ' + err.msg()
				accepted = false
				AudioOutputDeviceName{}
			}
			if accepted { result.output_audio_device = parsed }
		}
	}
	if span := fields['experimental.input_audio_device'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := audio_input_device_name_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'experimental.input_audio_device: ' + err.msg()
				accepted = false
				AudioInputDeviceName{}
			}
			if accepted { result.input_audio_device = parsed }
		}
	}
	return result
}

pub fn (value &AudioSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.output_audio_device {
		fields << '"experimental.output_audio_device":' + item.to_json()
	}
	if item := value.input_audio_device {
		fields << '"experimental.input_audio_device":' + item.to_json()
	}
	return '{' + fields.join(',') + '}'
}

pub fn telemetry_settings_content_from_json(source &string, host &SiblingCodecs) !TelemetrySettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_telemetry_settings_content(source, host, mut context)
}

fn decode_telemetry_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !TelemetrySettingsContent {
	known := ['diagnostics', 'metrics', 'anthropic_retention']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := TelemetrySettingsContent{}
	if span := fields['diagnostics'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'diagnostics: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.diagnostics = parsed }
		}
	}
	if span := fields['metrics'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'metrics: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.metrics = parsed }
		}
	}
	if span := fields['anthropic_retention'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'anthropic_retention: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.anthropic_retention = parsed }
		}
	}
	return result
}

pub fn (value &TelemetrySettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.diagnostics { fields << '"diagnostics":' + json2.encode(item) }
	if item := value.metrics { fields << '"metrics":' + json2.encode(item) }
	if item := value.anthropic_retention { fields << '"anthropic_retention":' + json2.encode(item) }
	return '{' + fields.join(',') + '}'
}

pub fn debugger_settings_content_from_json(source &string, host &SiblingCodecs) !DebuggerSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_debugger_settings_content(source, host, mut context)
}

fn decode_debugger_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !DebuggerSettingsContent {
	known := ['stepping_granularity', 'save_breakpoints', 'button', 'timeout', 'log_dap_communications',
		'format_dap_log_messages', 'dock', 'default_width', 'default_height']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := DebuggerSettingsContent{}
	if span := fields['stepping_granularity'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := stepping_granularity_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'stepping_granularity: ' + err.msg()
				accepted = false
				SteppingGranularity.statement
			}
			if accepted { result.stepping_granularity = parsed }
		}
	}
	if span := fields['save_breakpoints'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'save_breakpoints: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.save_breakpoints = parsed }
		}
	}
	if span := fields['button'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'button: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.button = parsed }
		}
	}
	if span := fields['timeout'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'timeout: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.timeout = parsed }
		}
	}
	if span := fields['log_dap_communications'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'log_dap_communications: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.log_dap_communications = parsed }
		}
	}
	if span := fields['format_dap_log_messages'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'format_dap_log_messages: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.format_dap_log_messages = parsed }
		}
	}
	if span := fields['dock'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := dock_position_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'dock: ' + err.msg()
				accepted = false
				DockPosition.left
			}
			if accepted { result.dock = parsed }
		}
	}
	if span := fields['default_width'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := pixel_setting_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'default_width: ' + err.msg()
				accepted = false
				PixelSetting{}
			}
			if accepted { result.default_width = parsed }
		}
	}
	if span := fields['default_height'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := pixel_setting_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'default_height: ' + err.msg()
				accepted = false
				PixelSetting{}
			}
			if accepted { result.default_height = parsed }
		}
	}
	return result
}

pub fn (value &DebuggerSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.stepping_granularity { fields << '"stepping_granularity":' + item.to_json() }
	if item := value.save_breakpoints { fields << '"save_breakpoints":' + json2.encode(item) }
	if item := value.button { fields << '"button":' + json2.encode(item) }
	if item := value.timeout { fields << '"timeout":' + json2.encode(item) }
	if item := value.log_dap_communications {
		fields << '"log_dap_communications":' + json2.encode(item)
	}
	if item := value.format_dap_log_messages {
		fields << '"format_dap_log_messages":' + json2.encode(item)
	}
	if item := value.dock { fields << '"dock":' + item.to_json() }
	if item := value.default_width { fields << '"default_width":' + item.to_json() }
	if item := value.default_height { fields << '"default_height":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn call_settings_content_from_json(source &string, host &SiblingCodecs) !CallSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_call_settings_content(source, host, mut context)
}

fn decode_call_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !CallSettingsContent {
	known := ['mute_on_join', 'share_on_join']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := CallSettingsContent{}
	if span := fields['mute_on_join'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'mute_on_join: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.mute_on_join = parsed }
		}
	}
	if span := fields['share_on_join'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'share_on_join: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.share_on_join = parsed }
		}
	}
	return result
}

pub fn (value &CallSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.mute_on_join { fields << '"mute_on_join":' + json2.encode(item) }
	if item := value.share_on_join { fields << '"share_on_join":' + json2.encode(item) }
	return '{' + fields.join(',') + '}'
}

pub fn git_panel_settings_content_from_json(source &string, host &SiblingCodecs) !GitPanelSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_git_panel_settings_content(source, host, mut context)
}

fn decode_git_panel_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !GitPanelSettingsContent {
	known := ['date_style', 'button', 'dock', 'default_width', 'status_style', 'file_icons',
		'folder_indicator', 'scrollbar', 'fallback_branch_name', 'sort_by', 'group_by',
		'collapse_untracked_diff', 'tree_view', 'diff_stats', 'show_count_badge', 'starts_open',
		'commit_title_max_length', 'entry_primary_click_action', 'commit_editor']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := GitPanelSettingsContent{}
	if span := fields['date_style'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_git_date_style(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'date_style: ' + err.msg()
				accepted = false
				GitDateStyle{}
			}
			if accepted { result.date_style = parsed }
		}
	}
	if span := fields['button'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'button: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.button = parsed }
		}
	}
	if span := fields['dock'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := dock_position_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'dock: ' + err.msg()
				accepted = false
				DockPosition.left
			}
			if accepted { result.dock = parsed }
		}
	}
	if span := fields['default_width'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := pixel_setting_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'default_width: ' + err.msg()
				accepted = false
				PixelSetting{}
			}
			if accepted { result.default_width = parsed }
		}
	}
	if span := fields['status_style'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := status_style_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'status_style: ' + err.msg()
				accepted = false
				StatusStyle.icon
			}
			if accepted { result.status_style = parsed }
		}
	}
	if span := fields['file_icons'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'file_icons: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.file_icons = parsed }
		}
	}
	if span := fields['folder_indicator'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_folder_indicator(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'folder_indicator: ' + err.msg()
				accepted = false
				FolderIndicator{}
			}
			if accepted { result.folder_indicator = parsed }
		}
	}
	if span := fields['scrollbar'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_scrollbar_settings(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar: ' + err.msg()
				accepted = false
				ScrollbarSettings{}
			}
			if accepted { result.scrollbar = parsed }
		}
	}
	if span := fields['fallback_branch_name'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'fallback_branch_name: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.fallback_branch_name = parsed }
		}
	}
	if span := fields['sort_by'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := git_panel_sort_by_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'sort_by: ' + err.msg()
				accepted = false
				GitPanelSortBy.path
			}
			if accepted { result.sort_by = parsed }
		}
	}
	if span := fields['group_by'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := git_panel_group_by_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'group_by: ' + err.msg()
				accepted = false
				GitPanelGroupBy.status
			}
			if accepted { result.group_by = parsed }
		}
	}
	if span := fields['collapse_untracked_diff'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'collapse_untracked_diff: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.collapse_untracked_diff = parsed }
		}
	}
	if span := fields['tree_view'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'tree_view: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.tree_view = parsed }
		}
	}
	if span := fields['diff_stats'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'diff_stats: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.diff_stats = parsed }
		}
	}
	if span := fields['show_count_badge'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'show_count_badge: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.show_count_badge = parsed }
		}
	}
	if span := fields['starts_open'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'starts_open: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.starts_open = parsed }
		}
	}
	if span := fields['commit_title_max_length'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'commit_title_max_length: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.commit_title_max_length = parsed }
		}
	}
	if span := fields['entry_primary_click_action'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := git_panel_click_behavior_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'entry_primary_click_action: ' + err.msg()
				accepted = false
				GitPanelClickBehavior.project_diff
			}
			if accepted { result.entry_primary_click_action = parsed }
		}
	}
	if span := fields['commit_editor'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := git_panel_commit_editor_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'commit_editor: ' + err.msg()
				accepted = false
				GitPanelCommitEditor.expanded
			}
			if accepted { result.commit_editor = parsed }
		}
	}
	return result
}

pub fn (value &GitPanelSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.date_style { fields << '"date_style":' + item.to_json(host) }
	if item := value.button { fields << '"button":' + json2.encode(item) }
	if item := value.dock { fields << '"dock":' + item.to_json() }
	if item := value.default_width { fields << '"default_width":' + item.to_json() }
	if item := value.status_style { fields << '"status_style":' + item.to_json() }
	if item := value.file_icons { fields << '"file_icons":' + json2.encode(item) }
	if item := value.folder_indicator { fields << '"folder_indicator":' + item.to_json(host) }
	if item := value.scrollbar { fields << '"scrollbar":' + item.to_json(host) }
	if item := value.fallback_branch_name {
		fields << '"fallback_branch_name":' + json2.encode(item)
	}
	if item := value.sort_by { fields << '"sort_by":' + item.to_json() }
	if item := value.group_by { fields << '"group_by":' + item.to_json() }
	if item := value.collapse_untracked_diff {
		fields << '"collapse_untracked_diff":' + json2.encode(item)
	}
	if item := value.tree_view { fields << '"tree_view":' + json2.encode(item) }
	if item := value.diff_stats { fields << '"diff_stats":' + json2.encode(item) }
	if item := value.show_count_badge { fields << '"show_count_badge":' + json2.encode(item) }
	if item := value.starts_open { fields << '"starts_open":' + json2.encode(item) }
	if item := value.commit_title_max_length {
		fields << '"commit_title_max_length":' + json2.encode(item)
	}
	if item := value.entry_primary_click_action {
		fields << '"entry_primary_click_action":' + item.to_json()
	}
	if item := value.commit_editor { fields << '"commit_editor":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn git_graph_settings_content_from_json(source &string, host &SiblingCodecs) !GitGraphSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_git_graph_settings_content(source, host, mut context)
}

fn decode_git_graph_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !GitGraphSettingsContent {
	known := ['date_style']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := GitGraphSettingsContent{}
	if span := fields['date_style'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_git_date_style(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'date_style: ' + err.msg()
				accepted = false
				GitDateStyle{}
			}
			if accepted { result.date_style = parsed }
		}
	}
	return result
}

pub fn (value &GitGraphSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.date_style { fields << '"date_style":' + item.to_json(host) }
	return '{' + fields.join(',') + '}'
}

pub fn scrollbar_settings_from_json(source &string, host &SiblingCodecs) !ScrollbarSettings {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_scrollbar_settings(source, host, mut context)
}

fn decode_scrollbar_settings(input &string, host &SiblingCodecs, mut context DecodeContext) !ScrollbarSettings {
	known := ['show']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := ScrollbarSettings{}
	if span := fields['show'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_show_scrollbar(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'show: ' + err.msg()
				accepted = false
				ShowScrollbar{}
			}
			if accepted { result.show = parsed }
		}
	}
	return result
}

pub fn (value &ScrollbarSettings) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.show { fields << '"show":' + item.to_json(host) }
	return '{' + fields.join(',') + '}'
}

pub fn panel_settings_content_from_json(source &string, host &SiblingCodecs) !PanelSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_panel_settings_content(source, host, mut context)
}

fn decode_panel_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !PanelSettingsContent {
	known := ['button', 'dock', 'default_width']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := PanelSettingsContent{}
	if span := fields['button'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'button: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.button = parsed }
		}
	}
	if span := fields['dock'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := dock_position_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'dock: ' + err.msg()
				accepted = false
				DockPosition.left
			}
			if accepted { result.dock = parsed }
		}
	}
	if span := fields['default_width'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := pixel_setting_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'default_width: ' + err.msg()
				accepted = false
				PixelSetting{}
			}
			if accepted { result.default_width = parsed }
		}
	}
	return result
}

pub fn (value &PanelSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.button { fields << '"button":' + json2.encode(item) }
	if item := value.dock { fields << '"dock":' + item.to_json() }
	if item := value.default_width { fields << '"default_width":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn command_palette_settings_content_from_json(source &string, host &SiblingCodecs) !CommandPaletteSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_command_palette_settings_content(source, host, mut context)
}

fn decode_command_palette_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !CommandPaletteSettingsContent {
	known := ['use_command_history']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := CommandPaletteSettingsContent{}
	if span := fields['use_command_history'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'use_command_history: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.use_command_history = parsed }
		}
	}
	return result
}

pub fn (value &CommandPaletteSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.use_command_history { fields << '"use_command_history":' + json2.encode(item) }
	return '{' + fields.join(',') + '}'
}

pub fn file_finder_settings_content_from_json(source &string, host &SiblingCodecs) !FileFinderSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_file_finder_settings_content(source, host, mut context)
}

fn decode_file_finder_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !FileFinderSettingsContent {
	known := ['file_icons', 'modal_max_width', 'skip_focus_for_active_in_search', 'include_ignored',
		'include_channels', 'prefill_query_from_selection']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := FileFinderSettingsContent{}
	if span := fields['file_icons'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'file_icons: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.file_icons = parsed }
		}
	}
	if span := fields['modal_max_width'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := modal_width_content_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'modal_max_width: ' + err.msg()
				accepted = false
				ModalWidthContent.small
			}
			if accepted { result.modal_max_width = parsed }
		}
	}
	if span := fields['skip_focus_for_active_in_search'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'skip_focus_for_active_in_search: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.skip_focus_for_active_in_search = parsed }
		}
	}
	if span := fields['include_ignored'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := include_ignored_content_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'include_ignored: ' + err.msg()
				accepted = false
				IncludeIgnoredContent.smart
			}
			if accepted { result.include_ignored = parsed }
		}
	}
	if span := fields['include_channels'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'include_channels: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.include_channels = parsed }
		}
	}
	if span := fields['prefill_query_from_selection'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'prefill_query_from_selection: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.prefill_query_from_selection = parsed }
		}
	}
	return result
}

pub fn (value &FileFinderSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.file_icons { fields << '"file_icons":' + json2.encode(item) }
	if item := value.modal_max_width { fields << '"modal_max_width":' + item.to_json() }
	if item := value.skip_focus_for_active_in_search {
		fields << '"skip_focus_for_active_in_search":' + json2.encode(item)
	}
	if item := value.include_ignored { fields << '"include_ignored":' + item.to_json() }
	if item := value.include_channels { fields << '"include_channels":' + json2.encode(item) }
	if item := value.prefill_query_from_selection {
		fields << '"prefill_query_from_selection":' + json2.encode(item)
	}
	return '{' + fields.join(',') + '}'
}

pub fn call_hierarchy_settings_content_from_json(source &string, host &SiblingCodecs) !CallHierarchySettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_call_hierarchy_settings_content(source, host, mut context)
}

fn decode_call_hierarchy_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !CallHierarchySettingsContent {
	known := ['modal_max_width']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := CallHierarchySettingsContent{}
	if span := fields['modal_max_width'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := modal_width_content_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'modal_max_width: ' + err.msg()
				accepted = false
				ModalWidthContent.small
			}
			if accepted { result.modal_max_width = parsed }
		}
	}
	return result
}

pub fn (value &CallHierarchySettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.modal_max_width { fields << '"modal_max_width":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn vim_settings_content_from_json(source &string, host &SiblingCodecs) !VimSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_vim_settings_content(source, host, mut context)
}

fn decode_vim_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !VimSettingsContent {
	known := ['default_mode', 'toggle_relative_line_numbers', 'use_system_clipboard',
		'use_smartcase_find', 'use_regex_search', 'gdefault', 'custom_digraphs',
		'highlight_on_yank_duration', 'cursor_shape', 'show_edit_predictions_in_normal_mode']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := VimSettingsContent{}
	if span := fields['default_mode'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := mode_content_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'default_mode: ' + err.msg()
				accepted = false
				ModeContent.normal
			}
			if accepted { result.default_mode = parsed }
		}
	}
	if span := fields['toggle_relative_line_numbers'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'toggle_relative_line_numbers: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.toggle_relative_line_numbers = parsed }
		}
	}
	if span := fields['use_system_clipboard'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := use_system_clipboard_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'use_system_clipboard: ' + err.msg()
				accepted = false
				UseSystemClipboard.never
			}
			if accepted { result.use_system_clipboard = parsed }
		}
	}
	if span := fields['use_smartcase_find'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'use_smartcase_find: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.use_smartcase_find = parsed }
		}
	}
	if span := fields['use_regex_search'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'use_regex_search: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.use_regex_search = parsed }
		}
	}
	if span := fields['gdefault'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'gdefault: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.gdefault = parsed }
		}
	}
	if span := fields['custom_digraphs'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := shared_string_map_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'custom_digraphs: ' + err.msg()
				accepted = false
				SharedStringMap{}
			}
			if accepted { result.custom_digraphs = parsed }
		}
	}
	if span := fields['highlight_on_yank_duration'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'highlight_on_yank_duration: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.highlight_on_yank_duration = parsed }
		}
	}
	if span := fields['cursor_shape'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_cursor_shape_settings(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'cursor_shape: ' + err.msg()
				accepted = false
				CursorShapeSettings{}
			}
			if accepted { result.cursor_shape = parsed }
		}
	}
	if span := fields['show_edit_predictions_in_normal_mode'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'show_edit_predictions_in_normal_mode: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.show_edit_predictions_in_normal_mode = parsed }
		}
	}
	return result
}

pub fn (value &VimSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.default_mode { fields << '"default_mode":' + item.to_json() }
	if item := value.toggle_relative_line_numbers {
		fields << '"toggle_relative_line_numbers":' + json2.encode(item)
	}
	if item := value.use_system_clipboard { fields << '"use_system_clipboard":' + item.to_json() }
	if item := value.use_smartcase_find { fields << '"use_smartcase_find":' + json2.encode(item) }
	if item := value.use_regex_search { fields << '"use_regex_search":' + json2.encode(item) }
	if item := value.gdefault { fields << '"gdefault":' + json2.encode(item) }
	if item := value.custom_digraphs { fields << '"custom_digraphs":' + item.to_json() }
	if item := value.highlight_on_yank_duration {
		fields << '"highlight_on_yank_duration":' + json2.encode(item)
	}
	if item := value.cursor_shape { fields << '"cursor_shape":' + item.to_json(host) }
	if item := value.show_edit_predictions_in_normal_mode {
		fields << '"show_edit_predictions_in_normal_mode":' + json2.encode(item)
	}
	return '{' + fields.join(',') + '}'
}

pub fn cursor_shape_settings_from_json(source &string, host &SiblingCodecs) !CursorShapeSettings {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_cursor_shape_settings(source, host, mut context)
}

fn decode_cursor_shape_settings(input &string, host &SiblingCodecs, mut context DecodeContext) !CursorShapeSettings {
	known := ['normal', 'replace', 'visual', 'insert']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := CursorShapeSettings{}
	if span := fields['normal'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_cursor_shape(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'normal: ' + err.msg()
				accepted = false
				CursorShape{}
			}
			if accepted { result.normal = parsed }
		}
	}
	if span := fields['replace'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_cursor_shape(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'replace: ' + err.msg()
				accepted = false
				CursorShape{}
			}
			if accepted { result.replace = parsed }
		}
	}
	if span := fields['visual'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_cursor_shape(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'visual: ' + err.msg()
				accepted = false
				CursorShape{}
			}
			if accepted { result.visual = parsed }
		}
	}
	if span := fields['insert'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := vim_insert_mode_cursor_shape_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'insert: ' + err.msg()
				accepted = false
				VimInsertModeCursorShape.inherit
			}
			if accepted { result.insert = parsed }
		}
	}
	return result
}

pub fn (value &CursorShapeSettings) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.normal { fields << '"normal":' + item.to_json(host) }
	if item := value.replace { fields << '"replace":' + item.to_json(host) }
	if item := value.visual { fields << '"visual":' + item.to_json(host) }
	if item := value.insert { fields << '"insert":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn journal_settings_content_from_json(source &string, host &SiblingCodecs) !JournalSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_journal_settings_content(source, host, mut context)
}

fn decode_journal_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !JournalSettingsContent {
	known := ['path', 'hour_format']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := JournalSettingsContent{}
	if span := fields['path'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'path: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.path = parsed }
		}
	}
	if span := fields['hour_format'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := hour_format_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'hour_format: ' + err.msg()
				accepted = false
				HourFormat.hour12
			}
			if accepted { result.hour_format = parsed }
		}
	}
	return result
}

pub fn (value &JournalSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.path { fields << '"path":' + json2.encode(item) }
	if item := value.hour_format { fields << '"hour_format":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn outline_panel_settings_content_from_json(source &string, host &SiblingCodecs) !OutlinePanelSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_outline_panel_settings_content(source, host, mut context)
}

fn decode_outline_panel_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !OutlinePanelSettingsContent {
	known := ['button', 'default_width', 'dock', 'file_icons', 'folder_indicator', 'git_status',
		'indent_size', 'auto_reveal_entries', 'auto_fold_dirs', 'indent_guides', 'scrollbar',
		'expand_outlines_with_depth', 'multi_buffer_hide_symbols']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := OutlinePanelSettingsContent{}
	if span := fields['button'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'button: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.button = parsed }
		}
	}
	if span := fields['default_width'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := pixel_setting_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'default_width: ' + err.msg()
				accepted = false
				PixelSetting{}
			}
			if accepted { result.default_width = parsed }
		}
	}
	if span := fields['dock'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := dock_side_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'dock: ' + err.msg()
				accepted = false
				DockSide.left
			}
			if accepted { result.dock = parsed }
		}
	}
	if span := fields['file_icons'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'file_icons: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.file_icons = parsed }
		}
	}
	if span := fields['folder_indicator'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_folder_indicator(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'folder_indicator: ' + err.msg()
				accepted = false
				FolderIndicator{}
			}
			if accepted { result.folder_indicator = parsed }
		}
	}
	if span := fields['git_status'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'git_status: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.git_status = parsed }
		}
	}
	if span := fields['indent_size'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := pixel_setting_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'indent_size: ' + err.msg()
				accepted = false
				PixelSetting{}
			}
			if accepted { result.indent_size = parsed }
		}
	}
	if span := fields['auto_reveal_entries'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'auto_reveal_entries: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.auto_reveal_entries = parsed }
		}
	}
	if span := fields['auto_fold_dirs'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'auto_fold_dirs: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.auto_fold_dirs = parsed }
		}
	}
	if span := fields['indent_guides'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_indent_guides_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'indent_guides: ' + err.msg()
				accepted = false
				IndentGuidesSettingsContent{}
			}
			if accepted { result.indent_guides = parsed }
		}
	}
	if span := fields['scrollbar'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_scrollbar_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar: ' + err.msg()
				accepted = false
				ScrollbarSettingsContent{}
			}
			if accepted { result.scrollbar = parsed }
		}
	}
	if span := fields['expand_outlines_with_depth'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'expand_outlines_with_depth: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.expand_outlines_with_depth = parsed }
		}
	}
	if span := fields['multi_buffer_hide_symbols'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'multi_buffer_hide_symbols: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.multi_buffer_hide_symbols = parsed }
		}
	}
	return result
}

pub fn (value &OutlinePanelSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.button { fields << '"button":' + json2.encode(item) }
	if item := value.default_width { fields << '"default_width":' + item.to_json() }
	if item := value.dock { fields << '"dock":' + item.to_json() }
	if item := value.file_icons { fields << '"file_icons":' + json2.encode(item) }
	if item := value.folder_indicator { fields << '"folder_indicator":' + item.to_json(host) }
	if item := value.git_status { fields << '"git_status":' + json2.encode(item) }
	if item := value.indent_size { fields << '"indent_size":' + item.to_json() }
	if item := value.auto_reveal_entries { fields << '"auto_reveal_entries":' + json2.encode(item) }
	if item := value.auto_fold_dirs { fields << '"auto_fold_dirs":' + json2.encode(item) }
	if item := value.indent_guides { fields << '"indent_guides":' + item.to_json(host) }
	if item := value.scrollbar { fields << '"scrollbar":' + item.to_json(host) }
	if item := value.expand_outlines_with_depth {
		fields << '"expand_outlines_with_depth":' + json2.encode(item)
	}
	if item := value.multi_buffer_hide_symbols {
		fields << '"multi_buffer_hide_symbols":' + json2.encode(item)
	}
	return '{' + fields.join(',') + '}'
}

pub fn indent_guides_settings_content_from_json(source &string, host &SiblingCodecs) !IndentGuidesSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_indent_guides_settings_content(source, host, mut context)
}

fn decode_indent_guides_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !IndentGuidesSettingsContent {
	known := ['show']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := IndentGuidesSettingsContent{}
	if span := fields['show'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := show_indent_guides_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'show: ' + err.msg()
				accepted = false
				ShowIndentGuides.always
			}
			if accepted { result.show = parsed }
		}
	}
	return result
}

pub fn (value &IndentGuidesSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.show { fields << '"show":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn markdown_preview_settings_content_from_json(source &string, host &SiblingCodecs) !MarkdownPreviewSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_markdown_preview_settings_content(source, host, mut context)
}

fn decode_markdown_preview_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !MarkdownPreviewSettingsContent {
	known := ['font_family', 'code_font_family', 'font_size', 'theme', 'heading_font_weight',
		'open_markdown_files_in_preview', 'limit_content_width', 'max_width']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := MarkdownPreviewSettingsContent{}
	if span := fields['font_family'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := themecontent.font_family_name_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'font_family: ' + err.msg()
				accepted = false
				themecontent.font_family_name('')
			}
			if accepted { result.font_family = parsed }
		}
	}
	if span := fields['code_font_family'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := themecontent.font_family_name_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'code_font_family: ' + err.msg()
				accepted = false
				themecontent.font_family_name('')
			}
			if accepted { result.code_font_family = parsed }
		}
	}
	if span := fields['font_size'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := themecontent.font_size_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'font_size: ' + err.msg()
				accepted = false
				themecontent.FontSize{}
			}
			if accepted { result.font_size = parsed }
		}
	}
	if span := fields['theme'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := themecontent.theme_selection_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'theme: ' + err.msg()
				accepted = false
				themecontent.default_theme_selection()
			}
			if accepted { result.theme = parsed }
		}
	}
	if span := fields['heading_font_weight'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := themecontent.font_weight_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'heading_font_weight: ' + err.msg()
				accepted = false
				themecontent.FontWeightContent{}
			}
			if accepted { result.heading_font_weight = parsed }
		}
	}
	if span := fields['open_markdown_files_in_preview'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'open_markdown_files_in_preview: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.open_markdown_files_in_preview = parsed }
		}
	}
	if span := fields['limit_content_width'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'limit_content_width: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.limit_content_width = parsed }
		}
	}
	if span := fields['max_width'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := pixel_setting_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'max_width: ' + err.msg()
				accepted = false
				PixelSetting{}
			}
			if accepted { result.max_width = parsed }
		}
	}
	return result
}

pub fn (value &MarkdownPreviewSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.font_family { fields << '"font_family":' + item.to_json() }
	if item := value.code_font_family { fields << '"code_font_family":' + item.to_json() }
	if item := value.font_size { fields << '"font_size":' + item.to_json() }
	if item := value.theme { fields << '"theme":' + item.to_json() }
	if item := value.heading_font_weight { fields << '"heading_font_weight":' + item.to_json() }
	if item := value.open_markdown_files_in_preview {
		fields << '"open_markdown_files_in_preview":' + json2.encode(item)
	}
	if item := value.limit_content_width { fields << '"limit_content_width":' + json2.encode(item) }
	if item := value.max_width { fields << '"max_width":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn image_viewer_settings_content_from_json(source &string, host &SiblingCodecs) !ImageViewerSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_image_viewer_settings_content(source, host, mut context)
}

fn decode_image_viewer_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !ImageViewerSettingsContent {
	known := ['unit']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := ImageViewerSettingsContent{}
	if span := fields['unit'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := image_file_size_unit_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'unit: ' + err.msg()
				accepted = false
				ImageFileSizeUnit.binary
			}
			if accepted { result.unit = parsed }
		}
	}
	return result
}

pub fn (value &ImageViewerSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.unit { fields << '"unit":' + item.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn remote_settings_content_from_json(source &string, host &SiblingCodecs) !RemoteSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_remote_settings_content(source, host, mut context)
}

fn decode_remote_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !RemoteSettingsContent {
	known := ['ssh_connections', 'wsl_connections', 'dev_container_connections', 'read_ssh_config',
		'use_podman', 'dev_container_use_buildkit']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := RemoteSettingsContent{}
	if span := fields['ssh_connections'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_ssh_connection_array(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ssh_connections: ' + err.msg()
				accepted = false
				[]SshConnection{}
			}
			if accepted { result.ssh_connections = parsed }
		}
	}
	if span := fields['wsl_connections'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_wsl_connection_array(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'wsl_connections: ' + err.msg()
				accepted = false
				[]WslConnection{}
			}
			if accepted { result.wsl_connections = parsed }
		}
	}
	if span := fields['dev_container_connections'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_dev_container_connection_array(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'dev_container_connections: ' + err.msg()
				accepted = false
				[]DevContainerConnection{}
			}
			if accepted { result.dev_container_connections = parsed }
		}
	}
	if span := fields['read_ssh_config'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'read_ssh_config: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.read_ssh_config = parsed }
		}
	}
	if span := fields['use_podman'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'use_podman: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.use_podman = parsed }
		}
	}
	if span := fields['dev_container_use_buildkit'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'dev_container_use_buildkit: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.dev_container_use_buildkit = parsed }
		}
	}
	return result
}

pub fn (value &RemoteSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.ssh_connections {
		fields << '"ssh_connections":' + ssh_connection_array_to_json(&item, host)
	}
	if item := value.wsl_connections {
		fields << '"wsl_connections":' + wsl_connection_array_to_json(&item, host)
	}
	if item := value.dev_container_connections {
		fields << '"dev_container_connections":' + dev_container_connection_array_to_json(&item, host)
	}
	if item := value.read_ssh_config { fields << '"read_ssh_config":' + json2.encode(item) }
	if item := value.use_podman { fields << '"use_podman":' + json2.encode(item) }
	if item := value.dev_container_use_buildkit {
		fields << '"dev_container_use_buildkit":' + json2.encode(item)
	}
	return '{' + fields.join(',') + '}'
}

pub fn dev_container_connection_from_json(source &string, host &SiblingCodecs) !DevContainerConnection {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_dev_container_connection(source, host, mut context)
}

fn decode_dev_container_connection(input &string, host &SiblingCodecs, mut context DecodeContext) !DevContainerConnection {
	known := ['name', 'remote_user', 'container_id', 'use_podman', 'extension_ids', 'remote_env']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 6 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := DevContainerConnection{}
	if span := fields['name'] {
		raw := source[span.start..span.end]
		result.name = string_from_json(&raw)!
	} else {
		return error('missing field name')
	}
	if span := fields['remote_user'] {
		raw := source[span.start..span.end]
		result.remote_user = string_from_json(&raw)!
	} else {
		return error('missing field remote_user')
	}
	if span := fields['container_id'] {
		raw := source[span.start..span.end]
		result.container_id = string_from_json(&raw)!
	} else {
		return error('missing field container_id')
	}
	if span := fields['use_podman'] {
		raw := source[span.start..span.end]
		result.use_podman = bool_from_json(&raw)!
	} else {
		return error('missing field use_podman')
	}
	if span := fields['extension_ids'] {
		raw := source[span.start..span.end]
		result.extension_ids = decode_string_array(&raw, host, mut context)!
	} else {
		return error('missing field extension_ids')
	}
	if span := fields['remote_env'] {
		raw := source[span.start..span.end]
		result.remote_env = string_map_from_json(&raw)!
	} else {
		return error('missing field remote_env')
	}
	return result
}

pub fn (value &DevContainerConnection) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	fields << '"name":' + json2.encode(value.name)
	fields << '"remote_user":' + json2.encode(value.remote_user)
	fields << '"container_id":' + json2.encode(value.container_id)
	fields << '"use_podman":' + json2.encode(value.use_podman)
	fields << '"extension_ids":' + string_array_to_json(&value.extension_ids, host)
	fields << '"remote_env":' + string_map_to_json(&value.remote_env, true)
	return '{' + fields.join(',') + '}'
}

pub fn ssh_connection_from_json(source &string, host &SiblingCodecs) !SshConnection {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_ssh_connection(source, host, mut context)
}

fn decode_ssh_connection(input &string, host &SiblingCodecs, mut context DecodeContext) !SshConnection {
	known := ['host', 'username', 'port', 'args', 'projects', 'nickname', 'upload_binary_over_ssh',
		'port_forwards', 'connection_timeout']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 1 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := SshConnection{}
	if span := fields['host'] {
		raw := source[span.start..span.end]
		result.host = string_from_json(&raw)!
	} else {
		return error('missing field host')
	}
	if span := fields['username'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'username: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.username = parsed }
		}
	}
	if span := fields['port'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u16_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'port: ' + err.msg()
				accepted = false
				u16(0)
			}
			if accepted { result.port = parsed }
		}
	}
	if span := fields['args'] {
		raw := source[span.start..span.end]
		result.args = decode_string_array(&raw, host, mut context)!
	}
	if span := fields['projects'] {
		raw := source[span.start..span.end]
		result.projects = decode_remote_project_set(&raw, host, mut context)!
	}
	if span := fields['nickname'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'nickname: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.nickname = parsed }
		}
	}
	if span := fields['upload_binary_over_ssh'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'upload_binary_over_ssh: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.upload_binary_over_ssh = parsed }
		}
	}
	if span := fields['port_forwards'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_ssh_port_forward_option_array(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'port_forwards: ' + err.msg()
				accepted = false
				[]SshPortForwardOption{}
			}
			if accepted { result.port_forwards = parsed }
		}
	}
	if span := fields['connection_timeout'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u16_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'connection_timeout: ' + err.msg()
				accepted = false
				u16(0)
			}
			if accepted { result.connection_timeout = parsed }
		}
	}
	return result
}

pub fn (value &SshConnection) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	fields << '"host":' + json2.encode(value.host)
	if item := value.username { fields << '"username":' + json2.encode(item) }
	if item := value.port { fields << '"port":' + json2.encode(item) }
	fields << '"args":' + string_array_to_json(&value.args, host)
	fields << '"projects":' + value.projects.to_json(host)
	if item := value.nickname { fields << '"nickname":' + json2.encode(item) }
	if item := value.upload_binary_over_ssh {
		fields << '"upload_binary_over_ssh":' + json2.encode(item)
	}
	if item := value.port_forwards {
		fields << '"port_forwards":' + ssh_port_forward_option_array_to_json(&item, host)
	}
	if item := value.connection_timeout { fields << '"connection_timeout":' + json2.encode(item) }
	return '{' + fields.join(',') + '}'
}

pub fn wsl_connection_from_json(source &string, host &SiblingCodecs) !WslConnection {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_wsl_connection(source, host, mut context)
}

fn decode_wsl_connection(input &string, host &SiblingCodecs, mut context DecodeContext) !WslConnection {
	known := ['distro_name', 'user', 'projects']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 1 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := WslConnection{}
	if span := fields['distro_name'] {
		raw := source[span.start..span.end]
		result.distro_name = string_from_json(&raw)!
	} else {
		return error('missing field distro_name')
	}
	if span := fields['user'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			result.user = string_from_json(&raw)!
		}
	}
	if span := fields['projects'] {
		raw := source[span.start..span.end]
		result.projects = decode_remote_project_set(&raw, host, mut context)!
	}
	return result
}

pub fn (value &WslConnection) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	fields << '"distro_name":' + json2.encode(value.distro_name)
	if item := value.user {
		fields << '"user":' + json2.encode(item)
	} else {
		fields << '"user":null'
	}
	fields << '"projects":' + value.projects.to_json(host)
	return '{' + fields.join(',') + '}'
}

pub fn remote_project_from_json(source &string, host &SiblingCodecs) !RemoteProject {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_remote_project(source, host, mut context)
}

fn decode_remote_project(input &string, host &SiblingCodecs, mut context DecodeContext) !RemoteProject {
	known := ['paths']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 1 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := RemoteProject{}
	if span := fields['paths'] {
		raw := source[span.start..span.end]
		result.paths = decode_string_array(&raw, host, mut context)!
	} else {
		return error('missing field paths')
	}
	return result
}

pub fn (value &RemoteProject) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	fields << '"paths":' + string_array_to_json(&value.paths, host)
	return '{' + fields.join(',') + '}'
}

pub fn ssh_port_forward_option_from_json(source &string, host &SiblingCodecs) !SshPortForwardOption {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_ssh_port_forward_option(source, host, mut context)
}

fn decode_ssh_port_forward_option(input &string, host &SiblingCodecs, mut context DecodeContext) !SshPortForwardOption {
	known := ['local_host', 'local_port', 'remote_host', 'remote_port']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 4 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := SshPortForwardOption{}
	if span := fields['local_host'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'local_host: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.local_host = parsed }
		}
	}
	if span := fields['local_port'] {
		raw := source[span.start..span.end]
		result.local_port = u16_from_json(&raw)!
	} else {
		return error('missing field local_port')
	}
	if span := fields['remote_host'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := string_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'remote_host: ' + err.msg()
				accepted = false
				''
			}
			if accepted { result.remote_host = parsed }
		}
	}
	if span := fields['remote_port'] {
		raw := source[span.start..span.end]
		result.remote_port = u16_from_json(&raw)!
	} else {
		return error('missing field remote_port')
	}
	return result
}

pub fn (value &SshPortForwardOption) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.local_host { fields << '"local_host":' + json2.encode(item) }
	fields << '"local_port":' + json2.encode(value.local_port)
	if item := value.remote_host { fields << '"remote_host":' + json2.encode(item) }
	fields << '"remote_port":' + json2.encode(value.remote_port)
	return '{' + fields.join(',') + '}'
}

pub fn repl_settings_content_from_json(source &string, host &SiblingCodecs) !ReplSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_repl_settings_content(source, host, mut context)
}

fn decode_repl_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !ReplSettingsContent {
	known := ['max_lines', 'max_columns', 'inline_output', 'inline_output_max_length',
		'output_max_height_lines']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := ReplSettingsContent{}
	if span := fields['max_lines'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'max_lines: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.max_lines = parsed }
		}
	}
	if span := fields['max_columns'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'max_columns: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.max_columns = parsed }
		}
	}
	if span := fields['inline_output'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := bool_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'inline_output: ' + err.msg()
				accepted = false
				false
			}
			if accepted { result.inline_output = parsed }
		}
	}
	if span := fields['inline_output_max_length'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'inline_output_max_length: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.inline_output_max_length = parsed }
		}
	}
	if span := fields['output_max_height_lines'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := u64_from_json(&raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'output_max_height_lines: ' + err.msg()
				accepted = false
				u64(0)
			}
			if accepted { result.output_max_height_lines = parsed }
		}
	}
	return result
}

pub fn (value &ReplSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.max_lines { fields << '"max_lines":' + json2.encode(item) }
	if item := value.max_columns { fields << '"max_columns":' + json2.encode(item) }
	if item := value.inline_output { fields << '"inline_output":' + json2.encode(item) }
	if item := value.inline_output_max_length {
		fields << '"inline_output_max_length":' + json2.encode(item)
	}
	if item := value.output_max_height_lines {
		fields << '"output_max_height_lines":' + json2.encode(item)
	}
	return '{' + fields.join(',') + '}'
}

pub fn tab_switcher_settings_content_from_json(source &string, host &SiblingCodecs) !TabSwitcherSettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_tab_switcher_settings_content(source, host, mut context)
}

fn decode_tab_switcher_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !TabSwitcherSettingsContent {
	known := ['show_file_preview']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := TabSwitcherSettingsContent{}
	if span := fields['show_file_preview'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			result.show_file_preview = bool_from_json(&raw)!
		}
	}
	return result
}

pub fn (value &TabSwitcherSettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.show_file_preview {
		fields << '"show_file_preview":' + json2.encode(item)
	} else {
		fields << '"show_file_preview":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn which_key_settings_content_from_json(source &string, host &SiblingCodecs) !WhichKeySettingsContent {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_which_key_settings_content(source, host, mut context)
}

fn decode_which_key_settings_content(input &string, host &SiblingCodecs, mut context DecodeContext) !WhichKeySettingsContent {
	known := ['enabled', 'delay_ms']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := WhichKeySettingsContent{}
	if span := fields['enabled'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			result.enabled = bool_from_json(&raw)!
		}
	}
	if span := fields['delay_ms'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			result.delay_ms = u64_from_json(&raw)!
		}
	}
	return result
}

pub fn (value &WhichKeySettingsContent) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.enabled {
		fields << '"enabled":' + json2.encode(item)
	} else {
		fields << '"enabled":null'
	}
	if item := value.delay_ms {
		fields << '"delay_ms":' + json2.encode(item)
	} else {
		fields << '"delay_ms":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn release_channel_overrides_from_json(source &string, host &SiblingCodecs) !ReleaseChannelOverrides {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_release_channel_overrides(source, host, mut context)
}

fn decode_release_channel_overrides(input &string, host &SiblingCodecs, mut context DecodeContext) !ReleaseChannelOverrides {
	known := ['dev', 'nightly', 'preview', 'stable']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := ReleaseChannelOverrides{}
	if span := fields['dev'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_box_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'dev: ' + err.msg()
				accepted = false
				Box[SettingsContent]{}
			}
			if accepted { result.dev = parsed }
		}
	}
	if span := fields['nightly'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_box_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'nightly: ' + err.msg()
				accepted = false
				Box[SettingsContent]{}
			}
			if accepted { result.nightly = parsed }
		}
	}
	if span := fields['preview'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_box_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'preview: ' + err.msg()
				accepted = false
				Box[SettingsContent]{}
			}
			if accepted { result.preview = parsed }
		}
	}
	if span := fields['stable'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_box_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'stable: ' + err.msg()
				accepted = false
				Box[SettingsContent]{}
			}
			if accepted { result.stable = parsed }
		}
	}
	return result
}

pub fn (value &ReleaseChannelOverrides) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.dev { fields << '"dev":' + item.as_ref().to_json(host) }
	if item := value.nightly { fields << '"nightly":' + item.as_ref().to_json(host) }
	if item := value.preview { fields << '"preview":' + item.as_ref().to_json(host) }
	if item := value.stable { fields << '"stable":' + item.as_ref().to_json(host) }
	return '{' + fields.join(',') + '}'
}

pub fn platform_overrides_from_json(source &string, host &SiblingCodecs) !PlatformOverrides {
	json_validate(source)!
	mut context := DecodeContext{}
	return decode_platform_overrides(source, host, mut context)
}

fn decode_platform_overrides(input &string, host &SiblingCodecs, mut context DecodeContext) !PlatformOverrides {
	known := ['macos', 'linux', 'windows']
	if input.trim_space().starts_with('[') && json_array_spans(input, json_root_span(input)!)!.len < 0 {
		return error('not enough positional struct fields')
	}
	source := json_struct_text(input, &known)!
	members := json_members(&source, json_root_span(&source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(&members)
	mut result := PlatformOverrides{}
	if span := fields['macos'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_box_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'macos: ' + err.msg()
				accepted = false
				Box[SettingsContent]{}
			}
			if accepted { result.macos = parsed }
		}
	}
	if span := fields['linux'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_box_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'linux: ' + err.msg()
				accepted = false
				Box[SettingsContent]{}
			}
			if accepted { result.linux = parsed }
		}
	}
	if span := fields['windows'] {
		raw := source[span.start..span.end]
		if raw != 'null' {
			mut accepted := true
			parsed := decode_box_settings_content(&raw, host, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'windows: ' + err.msg()
				accepted = false
				Box[SettingsContent]{}
			}
			if accepted { result.windows = parsed }
		}
	}
	return result
}

pub fn (value &PlatformOverrides) to_json(host &SiblingCodecs) string {
	mut fields := []string{}
	if item := value.macos { fields << '"macos":' + item.as_ref().to_json(host) }
	if item := value.linux { fields << '"linux":' + item.as_ref().to_json(host) }
	if item := value.windows { fields << '"windows":' + item.as_ref().to_json(host) }
	return '{' + fields.join(',') + '}'
}

fn decode_string_array(source &string, host &SiblingCodecs, mut context DecodeContext) ![]string {
	mut values := []string{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := (*source)[span.start..span.end]
		values << string_from_json(&raw)!
	}
	return values
}

fn string_array_to_json(values &[]string, host &SiblingCodecs) string {
	mut result := []string{}
	for item in values { result << json2.encode(item) }
	return '[' + result.join(',') + ']'
}

fn decode_ssh_connection_array(source &string, host &SiblingCodecs, mut context DecodeContext) ![]SshConnection {
	mut values := []SshConnection{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := (*source)[span.start..span.end]
		values << decode_ssh_connection(&raw, host, mut context)!
	}
	return values
}

fn ssh_connection_array_to_json(values &[]SshConnection, host &SiblingCodecs) string {
	mut result := []string{}
	for item in values { result << item.to_json(host) }
	return '[' + result.join(',') + ']'
}

fn decode_wsl_connection_array(source &string, host &SiblingCodecs, mut context DecodeContext) ![]WslConnection {
	mut values := []WslConnection{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := (*source)[span.start..span.end]
		values << decode_wsl_connection(&raw, host, mut context)!
	}
	return values
}

fn wsl_connection_array_to_json(values &[]WslConnection, host &SiblingCodecs) string {
	mut result := []string{}
	for item in values { result << item.to_json(host) }
	return '[' + result.join(',') + ']'
}

fn decode_dev_container_connection_array(source &string, host &SiblingCodecs, mut context DecodeContext) ![]DevContainerConnection {
	mut values := []DevContainerConnection{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := (*source)[span.start..span.end]
		values << decode_dev_container_connection(&raw, host, mut context)!
	}
	return values
}

fn dev_container_connection_array_to_json(values &[]DevContainerConnection, host &SiblingCodecs) string {
	mut result := []string{}
	for item in values { result << item.to_json(host) }
	return '[' + result.join(',') + ']'
}

fn decode_ssh_port_forward_option_array(source &string, host &SiblingCodecs, mut context DecodeContext) ![]SshPortForwardOption {
	mut values := []SshPortForwardOption{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := (*source)[span.start..span.end]
		values << decode_ssh_port_forward_option(&raw, host, mut context)!
	}
	return values
}

fn ssh_port_forward_option_array_to_json(values &[]SshPortForwardOption, host &SiblingCodecs) string {
	mut result := []string{}
	for item in values { result << item.to_json(host) }
	return '[' + result.join(',') + ']'
}
