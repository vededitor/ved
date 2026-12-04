// vtest vflags: -ownership
module projectcontent

fn test_defaults_and_git_flags() {
	lsp := default_lsp_settings()
	assert lsp.enable_lsp_tasks && lsp.binary == none
	default_git := GitEnabledSettings{}
	assert default_git.is_git_status_enabled() && default_git.is_git_diff_enabled()
	disabled := GitEnabledSettings{ disable_git: true, enable_status: true, enable_diff: true }
	assert !disabled.is_git_status_enabled() && !disabled.is_git_diff_enabled()
	partial := GitEnabledSettings{ enable_status: false }
	assert !partial.is_git_status_enabled() && partial.is_git_diff_enabled()
	text := '{"disable_git":true,"git_gutter":"hide"}'
	git := git_settings_from_json(&text) or { panic(err) }
	enabled := git.enabled?
	assert !enabled.is_git_status_enabled() && git.git_gutter? == .hide
	assert !git.to_json().contains('"enabled":')
}

fn test_flatten_round_trip_and_fallible_recovery() {
	source := '{"file_scan_depth":7,"load_direnv":"disabled","languages":{"Rust":{"tab_size":4}},"lsp":{"s":{"enable_lsp_tasks":false}}}'.to_owned()
	value := project_settings_content_from_json(&source) or { panic(err) }
	assert value.worktree.file_scan_depth? == 7 && value.load_direnv? == .disabled
	assert !value.lsp.values['s'].enable_lsp_tasks
	encoded := value.to_json()
	assert encoded.contains('"languages"') && !encoded.contains('"all_languages"')
	copy := project_settings_content_from_json(&encoded) or { panic(err) }
	assert copy.worktree.file_scan_depth? == 7 && source.contains('file_scan_depth')
	bad := '{/* comment */"file_scan_depth":"bad","lsp":{"s":{"binary":{"path":false,"arguments":["--stdio"]}}},}'
	result := parse_json(&bad)
	assert result.status == .failed && result.has_value() && result.issues.len == 2
	recovered := result.clone_value()?
	binary := recovered.lsp.values['s'].binary?
	assert binary.path == none && binary.arguments? == ['--stdio']
	if _ := parse_json_with_comments(&bad) {
		assert false
	}
	fatal := '{"lsp":false}'
	assert !parse_json(&fatal).has_value()
}

fn test_unsigned_duplicates_and_invalid_strings() {
	source := '{"context_server_timeout":18446744073709551615,"file_scan_depth":4294967295,"file_scan_depth":3}'
	value := project_settings_content_from_json(&source) or { panic(err) }
	assert value.context_server_timeout? == u64(18446744073709551615)
	assert value.worktree.file_scan_depth? == 3
	for bad in ['-1', '1.0', '1e1', '18446744073709551616'] {
		text := '{"context_server_timeout":' + bad + '}'
		assert parse_json(&text).status == .failed
	}
	duplicate := '{"path":"one","path":"two"}'
	if _ := binary_settings_from_json(&duplicate) {
		assert false
	}
	for input in ['{"x":"\\q"}', '{"x":"\\uD800"}', '{"x":"\\uDC00"}'] {
		assert !parse_json(&input).has_value()
	}
}

fn test_splicing_extending_saturating_and_deep_merges() {
	a := '{"file_scan_exclusions":["a","b"],"private_files":["secret"],"disable_ai":true,"lsp":{"s":{"settings":{"a":{"x":1},"list":[1]},"binary":{"path":"server","env":{"A":"1"}}}}}'
	b := '{"file_scan_exclusions":["b","...","c","b"],"private_files":["secret","new"],"disable_ai":false,"lsp":{"s":{"settings":{"a":{"y":2},"list":[2]},"binary":{"arguments":["arg"],"env":{"B":"2"}}}}}'
	mut value := project_settings_content_from_json(&a) or { panic(err) }
	incoming := project_settings_content_from_json(&b) or { panic(err) }
	value.merge_from(&incoming)
	assert value.worktree.file_scan_exclusions?.values == ['b', 'a', 'c']
	assert value.worktree.private_files?.values == ['secret', 'secret', 'new'] && value.disable_ai?.value
	assert incoming.worktree.file_scan_exclusions?.values == ['b', '...', 'c', 'b']
	settings := value.lsp.values['s'].settings?
	assert settings.raw.contains('"x":1') && settings.raw.contains('"y":2') && settings.raw.contains('"list":[2]')
	binary := value.lsp.values['s'].binary?
	assert binary.path? == 'server' && binary.arguments? == ['arg']
	env := (binary.env?).clone()
	assert env['A'] == '1' && env['B'] == '2'
}

fn test_semantic_precedence_and_every_style_field() {
	a := '[{"token_type":"variable"}]'
	b := '[{"token_type":"function","foreground_color":"#f08","underline":true,"font_weight":"bold"}]'
	mut rules := parse_semantic_token_rules(&a) or { panic(err) }
	incoming := parse_semantic_token_rules(&b) or { panic(err) }
	assert rules.rules[0].no_style_defined() && !incoming.rules[0].no_style_defined()
	rules.merge_from(&incoming)
	assert rules.rules.len == 2 && rules.rules[0].token_type? == 'function'
	assert rules.to_json().contains('"#ff0088ff"') && incoming.rules.len == 1
	for text in ['[{"underline":false}]', '[{"background_color":"#0000"}]', '[{"strikethrough":true}]',
		'[{"font_style":"normal"}]', '[{"font_weight":"normal"}]', '[{"style":["unused"]}]'] {
		value := parse_semantic_token_rules(&text) or { panic(err) }
		assert !value.rules[0].no_style_defined()
	}
}

fn test_context_variants_and_redacted_debug() {
	stdio_json := '{"command":"server","args":["--stdio"],"env":{"KEY":"x"},"timeout":9,"remote":true}'
	mut stdio := context_server_settings_content_from_json(&stdio_json) or { panic(err) }
	assert stdio.kind == .stdio && stdio.enabled && stdio.remote && stdio.command.timeout? == 9
	stdio.set_enabled(false)
	assert !stdio.enabled
	http_json := '{"url":"https://example.test","oauth":{"client_id":"registered"}}'
	mut http := context_server_settings_content_from_json(&http_json) or { panic(err) }
	assert http.kind == .http && !http.to_json().contains('headers')
	http.set_enabled(false)
	assert !http.enabled
	fallback_json := '{"command":17,"settings":{"one":1}}'
	mut extension := context_server_settings_content_from_json(&fallback_json) or { panic(err) }
	assert extension.kind == .extension && extension.settings.raw == '{"one":1}'
	extension.set_enabled(false)
	assert !extension.enabled
	command := ContextServerCommand{ path: 'server', args: ['--flag'], env: {
		'API_KEY':         'hide'
		'KEY_SUFFIX':      'show'
		'lowercase_token': 'show2'
	}, timeout: 25 }
	debug := command.debug_string()
	assert debug.contains('[REDACTED]') && !debug.contains('hide')
	assert debug.contains('show2') && !debug.contains('timeout')
}

fn test_owner_transfer_and_schema() {
	value := make_settings()
	assert value.lsp.values['s'].binary?.path? == 'server'
	map_value := LspSettingsMap{ values: {
		's': default_lsp_settings()
	} }
	entries := map_value.into_iter()
	assert entries['s'].enable_lsp_tasks
	name := 'ProjectSettingsContent'
	schema := json_schema(&name) or { panic(err) }
	assert schema.contains('file_scan_depth') && schema.contains('context_servers')
	assert direnv_settings_variants() == [DirenvSettings.shell_hook, .direct, .disabled]
	assert git_hosting_provider_kind_variants().len == 9
}

fn make_settings() ProjectSettingsContent {
	input := '{"lsp":{"s":{"binary":{"path":"server"}}}}'.to_owned()
	result := parse_json(&input)
	return result.into_value() or { panic('expected settings') }
}

fn test_json_value_equality_and_variant_validation() {
	a := '{"a":1,"b":[2]}'
	b := '{"b":[2],"a":1}'
	left := json_value_from_json(&a) or { panic(err) }
	right := json_value_from_json(&b) or { panic(err) }
	assert left == right
	assert left.to_json().len > 0 && right.to_json().len > 0
	bad_remote := '{"command":"server","remote":4}'
	if _ := context_server_settings_content_from_json(&bad_remote) {
		assert false
	}
	http_ignores_remote := '{"url":"https://example.test","remote":4}'
	http := context_server_settings_content_from_json(&http_ignores_remote) or { panic(err) }
	assert http.kind == .http
}

fn test_enum_merge_replaces_matching_variant_payload() {
	old := '{"url":"first","headers":{"X":"old"},"timeout":7,"oauth":{"client_id":"old"}}'
	fresh := '{"url":"second"}'
	mut value := context_server_settings_content_from_json(&old) or { panic(err) }
	incoming := context_server_settings_content_from_json(&fresh) or { panic(err) }
	value.merge_from(&incoming)
	assert value.url == 'second' && value.headers.len == 0 && value.timeout == none && value.oauth == none
	extension_old := '{"settings":{"old":1}}'
	extension_new := '{"settings":{"new":2}}'
	mut extension := context_server_settings_content_from_json(&extension_old) or { panic(err) }
	replacement := context_server_settings_content_from_json(&extension_new) or { panic(err) }
	extension.merge_from(&replacement)
	assert extension.settings.to_json() == '{"new":2}'
}

fn test_root_normalizes_nested_duplicates_before_strict_decoding() {
	input := '{"lsp":{"s":{"binary":{"path":"first","path":"second"}}},"context_servers":{"s":{"enabled":false,"enabled":true}}}'
	value := project_settings_content_from_json(&input) or { panic(err) }
	assert value.lsp.values['s'].binary?.path? == 'second'
	assert value.context_servers['s'].enabled
	result := parse_json(&input)
	assert result.status == .success
	direct := '{"path":"first","path":"second"}'
	if _ := binary_settings_from_json(&direct) {
		assert false
	}
}

fn test_rgba_accepts_rust_unicode_whitespace() {
	text := '[{"foreground_color":" \u00a0#f08\u2003 "}]'
	rules := parse_semantic_token_rules(&text) or { panic(err) }
	assert rules.to_json().contains('"#ff0088ff"')
}
