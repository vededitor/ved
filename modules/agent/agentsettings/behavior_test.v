// vtest vflags: -ownership
module agentsettings

import sync.arc

fn test_thresholds_and_model_parameters() {
	for input, expected in {
		' 90% ': ThresholdKind.percentage
		'200':   .tokens_used
		'-45':   .tokens_remaining
	} {
		value := parse_auto_compact_threshold(&input) or { panic(err) }
		assert value.kind == expected
	}
	for input in ['0', '0%', '101%', 'NaN%', 'junk', '9223372036854775808'] {
		if _ := parse_auto_compact_threshold(&input) {
			assert false, input
		}
	}
	minimum := '-9223372036854775808'
	assert (parse_auto_compact_threshold(&minimum) or { panic(err) }).tokens == u64(9223372036854775808)
	model := LanguageModel{ provider: 'p', id: 'm', supports_thinking: true, supported_effort_levels: [
		'low',
		'high',
	], default_effort_level: 'low', supported_speeds: ['fast'] }
	current := LanguageModelSelection{ provider: 'old', model: 'old', enable_thinking: false, effort: 'invalid', speed: 'fast' }
	selected := language_model_to_selection(&model, current)
	assert selected.provider == 'p' && selected.model == 'm'
	assert !selected.enable_thinking
	assert (selected.effort or { '' }) == 'low'
	assert (selected.speed or { '' }) == 'fast'
	settings := AgentSettings{ default_profile: default_profile_id(), model_parameters: [
		LanguageModelParameters{ temperature: 0.1 },
		LanguageModelParameters{ provider: 'p', model: 'm', temperature: 0.8 },
		LanguageModelParameters{ provider: 'else', temperature: 0.9 },
	] }
	assert (settings.temperature_for_model(&model) or { f32(0) }) == f32(0.8)
}

fn test_compiled_regex_and_security_denials() {
	text := 'GIT status'
	pattern := r'^git\s+(status|diff)$'
	compiled := compiled_regex(&pattern, false) or { panic(err) }
	assert compiled.is_match(&text)
	other := compiled.clone()
	assert arc.ptr_eq(&compiled.regex, &other.regex)
	terminal := 'terminal'
	for input in ['rm -rf /', 'rm -rf /tmp/../', 'rm -rf safe / other', 'rm -rf ~/', r'rm -rf $HOME/a/..',
		'rm -rf .', 'rm -rf ./a/..', 'rm -rf .. --force'] {
		assert check_hardcoded_security_rules(&terminal, &terminal, &input, none) != none
	}
	for input in ['rm safe', 'rm -rf /tmp', 'echo rm -rf /tmp', 'ls /', r'rm -rf $HOMEwork'] {
		assert check_hardcoded_security_rules(&terminal, &terminal, &input, none) == none
	}
	input := 'echo ok && rm -rf /'
	assert check_hardcoded_security_rules(&terminal, &terminal, &input, ['echo ok', 'rm -rf /']) != none
}

fn test_path_normalization_and_canonical_subtrees() {
	for raw, expected in {
		'/a/./b/../c': '/a/c'
		'../../a/..':  '../..'
		'/../../a':    '/a'
		'a/..':        ''
		'~//a/..':     '~'
	} {
		assert normalize_path(&raw) == expected
	}
	permissions := compile_sandbox_permissions(SandboxPermissionsContent{ write_paths: [
		GrantedWritePath{ requested: '/alias/a', resolved: '/real/a' },
		GrantedWritePath{ requested: '/alias', resolved: '/real' },
		GrantedWritePath{ requested: '/../escape' },
		GrantedWritePath{ requested: '/real2' },
	] })
	assert permissions.write_paths.len == 2
	assert permissions.write_paths[0].requested == '/alias'
	assert permissions.write_paths[1].requested == '/real2'
	assert permissions.warn_confusable_unicode
	assert !permissions.allow_unsandboxed
}

fn test_invalid_patterns_keep_rule_context() {
	content := ToolPermissionsContent{ default_mode: .deny, tools: {
		'terminal': ToolRulesContent{ always_allow: [ToolRegexRule{ pattern: '' },
			ToolRegexRule{ pattern: '[' }, ToolRegexRule{ pattern: 'git status' }] }
	} }
	permissions := compile_tool_permissions(content)
	assert permissions.default_mode == .deny
	assert permissions.has_invalid_patterns()
	assert permissions.tools['terminal'].always_allow.len == 1
	assert permissions.tools['terminal'].invalid_patterns.len == 2
	assert permissions.tools['terminal'].invalid_patterns[0].rule_type == 'always_allow'
	assert permissions.invalid_patterns().len == 2
}

fn test_layout_diff_and_backfill() {
	agent := agent_panel_layout()
	editor := editor_panel_layout()
	assert agent.is_agent_layout() && !agent.is_editor_layout()
	assert editor.is_editor_layout()
	mut content := SettingsContent{ panels: PanelLayout{ agent_dock: .bottom } }
	user := read_panel_layout(&content)
	editor.backfill_to(&user, mut content)
	assert (content.panels.agent_dock or { panic('dock') }) == DockPosition.bottom
	assert (content.panels.project_panel_dock or { panic('dock') }) == DockSide.left
	agent.write_diff_to(&editor, mut content)
	assert (content.panels.agent_dock or { panic('dock') }) == DockPosition.left
	store := SettingsStore{ merged: SettingsContent{ panels: agent }, raw_user: SettingsContent{ panels: PanelLayout{ agent_dock: .bottom } } }
	selected := get_layout(&store)
	assert selected.kind == .agent
	assert ((selected.saved or { panic('missing saved') }).agent_dock or { panic('dock') }) == DockPosition.bottom
}

fn test_settings_resolution_preserves_all_fields_and_clamps() {
	content := SettingsContent{ agent: AgentContent{ settings: AgentSettings{ default_profile: default_profile_id(), enabled: true, threads_sidebar: ThreadsSidebarSettings{ default_width: 1200 }, terminal_init_command: '  ', favorite_models: [LanguageModelSelection{ provider: 'p', model: 'm' }] }, auto_compact_threshold: 'invalid', limit_content_width: false } }
	settings := from_settings(&content) or { panic(err) }
	assert settings.enabled && settings.is_enabled(false) && !settings.is_enabled(true)
	assert settings.threads_sidebar.default_width == threads_list_max_width
	assert settings.terminal_init_command == none
	assert settings.max_content_width == none
	assert settings.auto_compact.threshold.percentage == 0.9
	assert settings.inline_assistant_use_streaming_tools
	assert settings.favorite_model_ids() == ['p/m']
	assert *settings.default_profile.as_str() == 'write'
}

fn test_missing_writer_is_explicit() {
	store := SettingsStore{}
	host := placeholder_settings_host()
	if _ := set_layout(agent_window_layout(), &store, host) {
		assert false
	}
}
