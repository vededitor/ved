module vscodetasks

fn test_generated_labels_and_explicit_empty_label() {
	input := '{"tasks":[{"type":"npm","script":"start"},{"type":"gulp","task":"build"},{"type":"shell","command":" echo hello "},{"type":"shell","command":"  "},{"label":"","type":"shell","command":"echo"},{}]}'
	decoded := decode(&input) or { panic(err) }
	assert decoded.tasks.len == 6
	assert decoded.tasks[0].label == 'npm: start'
	assert decoded.tasks[1].label == 'gulp: build'
	assert decoded.tasks[2].label == ' echo hello '
	assert decoded.tasks[3].label == 'shell'
	assert decoded.tasks[4].label == ''
	assert decoded.tasks[5].label == 'Untitled Task'
}

fn test_npm_gulp_and_shell_conversion_keep_order_and_defaults() {
	input := '{"tasks":[{"type":"npm","script":"start","path":"editors/code/"},{"type":"gulp","task":"build"},{"type":"shell","command":"cargo build","args":["--release"]}]}'
	result := decode_templates(&input) or { panic(err) }
	assert result.templates.len == 3
	assert result.errors.len == 0
	assert result.templates[0].command == 'npm'
	assert result.templates[0].args == ['run', 'start']
	assert result.templates[0].cwd or { panic('missing cwd') } == '\$ZED_WORKTREE_ROOT/editors/code/'
	assert result.templates[1].command == 'gulp'
	assert result.templates[1].args == ['build']
	assert result.templates[1].cwd == none
	assert result.templates[2].command == 'cargo build'
	assert result.templates[2].args == ['--release']
	assert !result.templates[2].show_summary && !result.templates[2].show_command
	assert !result.templates[2].allow_concurrent_runs && !result.templates[2].use_new_terminal
	assert result.templates[2].save == 'none'
	assert result.templates[2].reveal == 'always'
}

fn test_substitution_cwd_override_labels_and_env_boundaries() {
	input := '{"tasks":[{"label":"\${file}","type":"npm","script":"\${selectedText}","path":"ignored","options":{"cwd":"\${workspaceFolder}/src","env":{"FILE":"\${file}"}}},{"type":"shell","command":"\${file}","args":["\$lineNumber","\${selectedText:default}","\${env:HOME}","\$UNKNOWN"]}]}'
	result := decode_templates(&input) or { panic(err) }
	assert result.templates[0].label == '\${file}'
	assert result.templates[0].args == ['run', '\${ZED_SELECTED_TEXT}']
	assert result.templates[0].cwd or { panic('missing cwd') } == '\${ZED_WORKTREE_ROOT}/src'
	assert result.templates[0].env['FILE'] == '\${file}'
	assert result.templates[1].command == '\${ZED_FILE}'
	assert result.templates[1].args == ['\${ZED_ROW}', '\${ZED_SELECTED_TEXT:default}', '\${HOME}', '\$UNKNOWN']
}

fn test_depends_on_takes_precedence_over_missing_type_and_errors_filter() {
	input := '{"tasks":[{"label":"group","dependsOn":null},{"label":"missing"},{"type":"unknown","command":"ignored"},{"type":"shell","command":"ok"},{"type":"npm","script":"also skipped","dependsOn":[]}]}'
	result := decode_templates(&input) or { panic(err) }
	assert result.templates.len == 1
	assert result.templates[0].command == 'ok'
	assert result.warnings.len == 2
	assert result.warnings[0] == 'Skipping deserializing of a task `group` with the unsupported `dependsOn` key'
	assert result.errors == ['Missing `type` field in task', 'Missing `type` field in task']
}

fn test_extra_attributes_and_flattened_command_fields() {
	input := '{"tasks":[{"label":null,"type":"shell","command":"ok","args":[],"problemMatcher":["\$rustc"],"presentation":{"reveal":"silent"},"options":null}]}'
	decoded := decode(&input) or { panic(err) }
	assert decoded.tasks[0].label == 'ok'
	assert decoded.tasks[0].other_attributes.len == 2
	assert decoded.tasks[0].other_attributes['problemMatcher'].serialized == '["\$rustc"]'
	assert 'type' !in decoded.tasks[0].other_attributes
	assert 'options' !in decoded.tasks[0].other_attributes
}

fn test_parse_invalid_options_and_shapes_fail_without_partial_success() {
	for input in ['[]','{}','{"tasks":{}}','{"tasks":[null]}','{"tasks":[{"label":5}]}','{"tasks":[{"options":true}]}','{"tasks":[{"options":{"env":{"x":1}}}]}','{"tasks":[{"options":{"cwd":3}}]}','{"tasks":[{"options":{"env":null}}]}'] {
		if _ := decode(&input) { assert false, input }
	}
}

fn test_comments_and_trailing_commas_decode_like_lenient_serde() {
	input := '{/* tasks */ "tasks": [ {"type":"shell", "command":"echo café",}, ],}'
	decoded := decode(&input) or { panic(err) }
	assert decoded.tasks[0].label == 'echo café'
}

fn test_variable_adapter_preserves_unknown_defaults_and_unclosed_braces() {
	replacer := default_replacer()
	for input in ['Food','\$PATH','\${PATH}','\${PATH:food}','\${unclosed','trailing\$'] {
		assert replacer.replace(&input) == input
	}
	input := 'echo \$file \${file:default} \${env:HOME} \${command:pickProcess}'
	assert replacer.replace(&input) == 'echo \${ZED_FILE} \${ZED_FILE:default} \${HOME} \${command:pickProcess}'
}

fn test_conversion_consumes_source_and_result_survives_scope() {
	result := make_result()
	assert result.templates[0].label == 'owned task'
	assert result.templates[0].command == 'owned command'
	assert result.templates[0].env['OWNED'] == 'owned environment'
}

fn make_result() TaskConversion {
	input := '{"tasks":[{"label":"owned task","type":"shell","command":"owned command","options":{"env":{"OWNED":"owned environment"}}}]}'.to_owned()
	decoded := decode(&input) or { panic(err) }
	return try_from(decoded)
}

fn test_unicode_whitespace_labels_and_empty_env_name() {
	for blank in ['\u2003', '\u00a0', '\u3000', '\u0085', '\u1680', '\u2028', '\u2029', '\u202f', '\u205f'] {
		command := Command{kind: .shell, text: blank}
		assert generate_label(&command) == 'shell'
	}
	command := Command{kind: .shell, text: '\u2003x\u3000'}
	assert generate_label(&command) == '\u2003x\u3000'
	replacer := default_replacer()
	input := '\${env:}'
	assert replacer.replace(&input) == '\${}'
}
