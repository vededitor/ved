// SPDX-License-Identifier: GPL-3.0-or-later
module vlang

struct FixtureHost {
mut:
	programs map[string]string
	settings ?SettingsValue
	errors   []string
}

fn (mut host FixtureHost) which(program &string) ?string {
	if *program in host.programs {
		return host.programs[*program]
	}
	return none
}

fn (mut host FixtureHost) language_server_settings(name &string) ?SettingsValue {
	if *name == 'vls' {
		if settings := host.settings {
			return settings.clone()
		}
	}
	return none
}

fn (mut host FixtureHost) log_error(message &string) {
	host.errors << message.clone()
}

fn test_language_registration_data() {
	assert language_name == 'V'
	assert grammar_name == 'v'
	assert 'v' in path_suffixes
	assert 'vsh' in path_suffixes
	assert 'vh' in path_suffixes
	assert 'vv' in path_suffixes
	assert 'v.mod' in path_suffixes
	config := config_toml()
	assert config.contains('name = "V"')
	assert config.contains('hard_tabs = true')
	assert config.contains('code_fence_block_name = "v"')
	assert config.contains('block_comment')
}

fn test_all_queries_are_embedded() {
	all := queries()
	assert all.len == query_names.len
	assert all['highlights'].contains('(function_declaration')
	assert all['indents'].len > 0
	assert all['outline'].contains('(struct_declaration')
	assert all['runnables'].contains('v-main')
	assert all['textobjects'].len > 0
}

fn test_snippets_decode() {
	assert snippet_count() == 71
	all := snippets()
	assert 'snippet.assert' in all
	assert all['snippet.assert'].prefix == 'as'
	assert all['snippet.assert'].body.len > 0
}

fn test_task_templates_cover_the_vscode_set() {
	tasks := task_templates()
	assert tasks.len == 13
	mut main_count := 0
	mut main_index := -1
	mut test_count := 0
	mut test_index := -1
	for index in 0 .. tasks.len {
		if 'v-main' in tasks[index].tags {
			main_count++
			main_index = index
		}
		if 'v-test' in tasks[index].tags {
			test_count++
			test_index = index
		}
	}
	assert main_count == 1
	assert tasks[main_index].command == 'v'
	assert r'$ZED_FILE' in tasks[main_index].args
	assert test_count == 1
	assert tasks[test_index].args[0] == 'test'
}

fn test_vls_command_uses_path_and_v_compiler() {
	mut host := FixtureHost{
		programs: {
			'vls': '/tools/vls'
			'v':   '/tools/v'
		}
	}
	adapter := new_vls_adapter()
	binary := adapter.language_server_command(mut host)!
	assert binary.path == '/tools/vls'
	assert binary.env['VLS_V_COMMAND'] == '/tools/v'
	assert host.errors.len == 0
}

fn test_vls_command_without_v_compiler() {
	mut host := FixtureHost{
		programs: {
			'vls': '/tools/vls'
		}
	}
	binary := new_vls_adapter().language_server_command(mut host)!
	assert binary.path == '/tools/vls'
	assert binary.env.len == 0
}

fn test_missing_vls_is_reported() {
	mut host := FixtureHost{}
	new_vls_adapter().language_server_command(mut host) or {
		assert err.msg().contains('v ls --install')
		assert host.errors.len == 1
		return
	}
	assert false
}

fn test_workspace_configuration_forwards_settings() {
	mut host := FixtureHost{
		settings: SettingsValue{
			json: '{"vls":{"inlayHints":false}}'
		}
	}
	settings := new_vls_adapter().workspace_configuration(mut host)!
	assert settings.json == '{"vls":{"inlayHints":false}}'
	mut empty_host := FixtureHost{}
	defaults := new_vls_adapter().workspace_configuration(mut empty_host)!
	assert defaults.json == 'null'
}

fn test_context_server_commands() {
	v_command := 'v'
	compiler := context_server_command(&v_command)!
	assert compiler.command == 'v'
	assert compiler.args == ['mcp', 'serve', '--read-only']
	vls_command := 'vls'
	server := context_server_command(&vls_command)!
	assert server.command == 'vls'
	assert server.args == ['--mcp']
	unknown := 'other'
	context_server_command(&unknown) or {
		assert err.msg().contains('unknown V context server')
		return
	}
	assert false
}

fn test_completion_highlight_uses_defined_captures() {
	assert completion_highlight(.function) == 'function'
	assert completion_highlight(.method) == 'function'
	assert completion_highlight(.struct) == 'type'
	assert completion_highlight(.interface) == 'type'
	assert completion_highlight(.enum_type) == 'type'
	assert completion_highlight(.field) == 'property'
	assert completion_highlight(.enum_member) == 'constant'
	assert completion_highlight(.snippet) == 'text.literal'
	assert completion_highlight(.variable) == 'variable'
	assert completion_highlight(.keyword) == 'keyword'
	assert completion_highlight(.file) == 'identifier'
	assert completion_highlight(.text) == 'identifier'
}

fn test_completion_detail_is_deduplicated() {
	count := 'count'
	count_typed := 'count int'
	println_name := 'println'
	assert completion_detail(&count, none) == none
	assert completion_detail(&count, '   ') == none
	assert completion_detail(&count_typed, 'count int') == none
	if detail := completion_detail(&count, 'int') {
		assert detail == 'int'
	} else {
		assert false
	}
	if detail := completion_detail(&println_name, '(string, ...string) msg)') {
		assert detail.contains('...string')
	} else {
		assert false
	}
}

fn test_completion_label_keeps_filter_on_identifier() {
	label := completion_label(Completion{
		label:  'count'
		detail: 'int'
	})
	assert label.code == 'count'
	assert label.spans.len == 2
	assert label.spans[0].text == 'count'
	assert (label.spans[0].highlight or { '' }) == 'identifier'
	assert label.spans[1].text == ' int'
	assert label.filter_start == 0
	assert label.filter_end == 5
}

fn test_restated_detail_adds_no_second_span() {
	label := completion_label(Completion{
		label:  'count int'
		detail: 'count int'
	})
	assert label.spans.len == 1
	assert label.filter_end == 9
}
