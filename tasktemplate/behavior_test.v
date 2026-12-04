// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module tasktemplate

import json2

fn test_resolution_env_atomic_args_and_borrowed_inputs() {
	template := TaskTemplate{
		label:                 r'Run $ZED_FILE'
		command:               'runner'
		args:                  [r'$ZED_WORKTREE_ROOT', r'$ZED_CUSTOM_FLAG', '',
			r'--value=$ZED_CUSTOM_FLAG']
		cwd:                   r'$ZED_WORKTREE_ROOT'
		env:                   {
			'OVERRIDE':         'task'
			r'$ZED_CUSTOM_KEY': r'$ZED_FILE'
			'ZED_FILE':         'wrong'
		}
		use_new_terminal:      true
		allow_concurrent_runs: true
		reveal:                .no_focus
		reveal_target:         .center
		hide:                  .on_success
		shell:                 Shell{ kind: .program, program: '/bin/fish' }
		show_summary:          true
		show_command:          true
		save:                  .all
	}
	context := TaskContext{
		cwd:            '/fallback'
		task_variables: {
			'ZED_FILE':          'my file.rs'
			'ZED_WORKTREE_ROOT': r'C:\Godot Projects\sample'
			'ZED_CUSTOM_FLAG':   ''
			'ZED_CUSTOM_KEY':    'GENERATED'
		}
		project_env:    {
			'OVERRIDE':     'project'
			'ONLY_PROJECT': 'retained'
		}
	}
	result := template.resolve_fixture('source', &context) or { panic('resolution failed') }
	assert result.resolved_label == 'Run my file.rs'
	assert result.resolved.args == [r'C:\Godot Projects\sample', '', '--value=']
	assert result.resolved.command_label == r'runner C:\Godot Projects\sample  --value='
	assert result.resolved.cwd or { '' } == r'C:\Godot Projects\sample'
	assert result.resolved.env['OVERRIDE'] == 'task' && result.resolved.env['ONLY_PROJECT'] == 'retained'
	assert result.resolved.env['GENERATED'] == 'my file.rs' && result.resolved.env['ZED_FILE'] == 'my file.rs'
	assert result.substituted_variables.len == 4
	assert result.resolved.use_new_terminal && result.resolved.allow_concurrent_runs
	assert result.resolved.reveal == .no_focus && result.resolved.reveal_target == .center
	assert result.resolved.hide == .on_success && result.resolved.save == .all
	assert result.resolved.shell.program == '/bin/fish'
	assert result.resolved.show_summary && result.resolved.show_command && result.resolved.show_rerun
	assert template.label == r'Run $ZED_FILE' && context.task_variables['ZED_FILE'] == 'my file.rs'
	assert result.original_task.to_json() == template.to_json()
}

fn temporary_result() ResolvedTask {
	template := TaskTemplate{ label: r'$ZED_FILE', command: r'echo $ZED_FILE' }
	context := TaskContext{ cwd: '/tmp/project', task_variables: {
		'ZED_FILE': 'owned-file'
	} }
	return template.resolve_fixture('source', &context) or { panic('resolution failed') }
}

fn test_lifetime_cwd_blank_fields_and_missing_variables() {
	result := temporary_result()
	assert result.resolved_label == 'owned-file' && (result.resolved.command or { '' }) == 'echo owned-file'
	assert result.resolved.cwd or { '' } == '/tmp/project'
	context := TaskContext{}
	assert TaskTemplate{ label: ' ', command: 'echo' }.resolve_fixture('id', &context) == none
	assert TaskTemplate{ label: 'x', command: '\t\n' }.resolve_fixture('id', &context) == none
	assert TaskTemplate{ label: 'x', command: r'$ZED_MISSING' }.resolve_fixture('id', &context) == none
	assert TaskTemplate{ label: 'x', command: 'echo', env: {
		'KEY': r'$ZED_MISSING'
	} }.resolve_fixture('id', &context) == none
	no_cwd := TaskTemplate{ label: 'x', command: 'echo' }.resolve_fixture('id', &context) or { panic('cwd') }
	assert no_cwd.resolved.cwd == none
}

fn test_defaults_escapes_unicode_and_unknown_names() {
	context := TaskContext{ task_variables: {
		'ZED_FILE':         'actual.rs'
		'ZED_CUSTOM_EMPTY': ''
		'ZED_CUSTOM_é':     'unicode'
	} }
	input := r'${ZED_FILE:fallback} ${ZED_UNKNOWN:default} ${ZED_UNKNOWN:} $PATH ${PATH:keep} $$ZED_FILE'
	assert substitute_variables_in_str(&input, &context) or { panic('default') } == r'actual.rs default  $PATH ${PATH:keep} $ZED_FILE'
	shell_default := r'${ZED_UNKNOWN:-fallback} ${PATH:-fallback} ${ZED_CUSTOM_EMPTY:-fallback}'
	assert substitute_variables_in_str(&shell_default, &context) or { panic('shell default') } == 'fallback fallback '
	unclosed := r'${unfinished $ZED_FILE'
	assert substitute_variables_in_str(&unclosed, &context) or { panic('unclosed') } == r'${unfinished actual.rs'
	unicode_name := r'$ZED_CUSTOM_é'
	assert substitute_variables_in_str(&unicode_name, &context) or { panic('unicode') } == 'unicode'
	template := TaskTemplate{
		label:   r'$ZED_BAD ${ZED_BAD:default}'
		command: r'$ZED_CUSTOM_DYNAMIC $PATH $$ZED_ESCAPED'
		args:    [r'$ZED_BAD_2']
		env:     {
			r'$ZED_KEY_IGNORED': r'$ZED_BAD_3'
		}
		cwd:     r'$ZED_BAD_4'
	}
	mut unknown := template.unknown_variables()
	unknown.sort()
	assert unknown == ['ZED_BAD', 'ZED_BAD_2', 'ZED_BAD_3', 'ZED_BAD_4']
}

fn test_label_truncation_unicode_and_line_folding() {
	long_value := 'é'.repeat(60)
	template := TaskTemplate{ label: r'run $ZED_SYMBOL', command: 'echo' }
	context := TaskContext{ task_variables: {
		'ZED_SYMBOL': long_value.clone()
	} }
	result := template.resolve_fixture('id', &context) or { panic('truncation') }
	assert result.resolved_label == 'run ' + long_value
	assert result.resolved.label == 'run …' + 'é'.repeat(15)
	assert flatten_fixture('\n\nfirst\r\n\nlast\n') == r'first\n\nlast'
	assert flatten_fixture('a\r') == 'a\r' && flatten_fixture('') == ''
	short_context := TaskContext{ task_variables: {
		'ZED_SYMBOL': 'twentycharacterslong'
	} }
	short := template.resolve_fixture('id', &short_context) or { panic('short') }
	assert short.resolved.label == 'run twentycharacterslong'
}

fn test_wire_defaults_hook_alias_schema_and_rejections() {
	text := r'{"label":"build","command":"cargo","hooks":["create_git_worktree","create_worktree"],"shell":{"with_arguments":{"program":"bash","args":["-l"],"title_override":"build"}},"save":"current"}'
	template := parse_task_template(&text) or { panic(err) }
	assert template.show_summary && template.show_command
	assert template.reveal == .always && template.reveal_target == .dock && template.hide == .never
	assert template.save == .current && template.hooks == [TaskHook.create_worktree]
	assert template.shell.kind == .with_arguments && template.shell.args == ['-l']
	encoded := template.to_json()
	decoded := parse_task_template(&encoded) or { panic(err) }
	assert decoded.to_json() == encoded
	assert !TaskTemplate{}.show_summary && !TaskTemplate{}.show_command
	for bad in [r'{"command":"echo"}', r'{"label":"x","command":"echo","tags":[""]}',
		r'{"label":"x","command":"echo","show_summary":null}',
		r'{"label":"x","command":"echo","hooks":["unknown"]}',
		r'{"label":"x","command":"echo","shell":"bad"}'] {
		if _ := parse_task_template(&bad) {
			assert false
		}
	}
	batch := '[' + encoded + ']'
	templates := parse_task_templates(&batch) or { panic(err) }
	assert templates.templates.len == 1 && templates.to_json() == batch
	launch := r'"Launch"'
	assert (parse_debug_args_request(&launch) or { panic(err) }) is LaunchRequest
	attach := r'{"Attach":{"process_id":123}}'
	assert (parse_debug_args_request(&attach) or { panic(err) }) is AttachRequest
	bad_attach := r'{"Attach":{}}'
	if _ := parse_debug_args_request(&bad_attach) {
		assert false
	}
	schema := generate_json_schema()
	assert schema.contains('https://json-schema.org/draft/2019-09/schema')
	assert schema.contains('"allowTrailingCommas": true') && schema.contains('"additionalProperties": false')
	assert schema.contains('"minItems": 1')
	_ := json2.decode[json2.Any](schema, strict: true) or { panic(err) }
}

fn test_identity_hashes_template_and_all_variables() {
	assert hash_fixture('abc') or { panic(err) } == 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
	template := TaskTemplate{ label: 'same', command: 'echo' }
	context := TaskContext{ task_variables: {
		'ZED_FILE': 'a'
	} }
	first := template.resolve_fixture('first', &context) or { panic('first') }
	again := template.resolve_fixture('first', &context) or { panic('again') }
	other_base := template.resolve_fixture('second', &context) or { panic('base') }
	changed := TaskContext{ task_variables: {
		'ZED_FILE': 'b'
	} }
	other_context := template.resolve_fixture('first', &changed) or { panic('context') }
	assert first.id == again.id
	assert first.id != other_base.id && first.id != other_context.id
	assert first.id == first.resolved.id
}

fn (template &TaskTemplate) resolve_fixture(id_base string, context &TaskContext) ?ResolvedTask {
	return template.resolve_task(&id_base, context)
}

fn flatten_fixture(text string) string { return flatten_label_lines(&text) }

fn hash_fixture(text string) !string { return to_hex_hash(&text) }

fn test_map_substitution_owns_independent_keys_and_values() {
	context := TaskContext{task_variables: {'ZED_FILE': 'file.rs'}}
	input := {r'$ZED_FILE': r'${ZED_FILE}:$PATH'}
	mut resolved := substitute_variables_in_map(&input, &context) or { panic('resolve') }
	key := 'file.rs'
	assert resolved.len() == 1
	assert resolved.get(&key)? == r'file.rs:$PATH'
	copy := resolved.clone()
	resolved.set(key.clone(), 'changed'.to_owned())
	assert copy.get(&key)? == r'file.rs:$PATH'
	assert input[r'$ZED_FILE'] == r'${ZED_FILE}:$PATH'
	assert context.task_variables['ZED_FILE'] == 'file.rs'
}
