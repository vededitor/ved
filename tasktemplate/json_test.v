// vtest vflags: -ownership
module tasktemplate

fn test_json_null_collections_differ_from_missing_defaults() {
	minimal := r'{"label":"x","command":"echo","cwd":null,"tags":[]}'
	value := parse_task_template(&minimal) or { panic(err) }
	assert value.args.len == 0 && value.env.len == 0 && value.hooks.len == 0 && value.tags.len == 0
	assert value.cwd == none
	for input in [r'{"label":"x","command":"echo","args":null}',
		r'{"label":"x","command":"echo","env":null}', r'{"label":"x","command":"echo","tags":null}',
		r'{"label":"x","command":"echo","hooks":null}',
		r'{"label":"x","command":"echo","shell":{"with_arguments":{"program":"bash","args":null}}}'] {
		if _ := parse_task_template(&input) {
			assert false
		}
	}
}

fn test_json_rejects_duplicate_known_fields_and_escaped_aliases() {
	for input in [r'{"label":"x","label":"y","command":"echo"}',
		r'{"label":"x","l\u0061bel":"y","command":"echo"}',
		r'{"label":"x","command":"echo","show_summary":false,"show_summary":true}',
		r'{"label":"x","command":"echo","cwd":null,"cwd":"/tmp"}',
		r'{"label":"x","command":"echo","hooks":[],"hooks":[]}'] {
		if _ := parse_task_template(&input) {
			assert false
		}
	}
}

fn test_json_nested_shell_duplicate_fields_are_rejected_before_map_collapse() {
	for input in [
		r'{"label":"x","command":"echo","shell":{"program":"a","program":"b"}}',
		r'{"label":"x","command":"echo","shell":{"with_arguments":{"program":"a","program":"b","args":[]}}}',
		r'{"label":"x","command":"echo","shell":{"with_arguments":{"program":"a","args":[],"args":["x"]}}}',
		r'{"label":"x","command":"echo","shell":{"with_arguments":{"program":"a","args":[],"title_override":null,"title_override":"x"}}}',
	] {
		if _ := parse_task_template(&input) {
			assert false
		}
	}
}

fn test_json_task_array_validates_original_members_before_any_decode() {
	input := r'[{"label":"x","label":"y","command":"echo"}]'
	if _ := parse_task_templates(&input) {
		assert false
	}
	valid := r'[{"label":"x","command":"echo","env":{"A":"first","A":"last"}}]'
	batch := parse_task_templates(&valid) or { panic(err) }
	assert batch.templates.len == 1 && batch.templates[0].env['A'] == 'last'
}

fn test_json_unknown_fields_and_hash_map_duplicates_remain_allowed() {
	input := r'{"label":"{\"inner\":1}","command":"echo \"a,b\"","unknown":{"x":[1,{"label":"a","label":"b"}]},"unknown":null,"env":{"A":"first","A":"last"},"shell":{"with_arguments":{"program":"bash","args":[],"unknown":1,"unknown":2}}}'
	value := parse_task_template(&input) or { panic(err) }
	assert value.label == '{"inner":1}' && value.command == 'echo "a,b"'
	assert value.env['A'] == 'last'
	assert value.shell.program == 'bash'
}

fn test_json_unit_enum_object_forms_and_attach_duplicate_fields() {
	input := r'{"label":"x","command":"echo","shell":{"system":null}}'
	value := parse_task_template(&input) or { panic(err) }
	assert value.shell.kind == .system
	launch := r'{"Launch":null}'
	assert (parse_debug_args_request(&launch) or { panic(err) }) is LaunchRequest
	for invalid in [r'{"Attach":{"process_id":1,"process_id":2}}',
		r'{"Attach":{"process_id":1},"Attach":{"process_id":2}}', r'{"Launch":1}',
		r'{"Launch":null,"Launch":null}'] {
		if _ := parse_debug_args_request(&invalid) {
			assert false
		}
	}
}

fn test_json_attach_request_requires_a_non_null_u32() {
	valid := r'{"Attach":{"process_id":4294967295,"ignored":1,"ignored":2}}'
	value := parse_debug_args_request(&valid) or { panic(err) }
	assert value is AttachRequest
	if value is AttachRequest {
		assert value.process_id or { 0 } == u32(4294967295)
	}
	for invalid in [r'{"Attach":{}}', r'{"Attach":{"process_id":null}}', r'{"Attach":{"process_id":-1}}',
		r'{"Attach":{"process_id":4294967296}}', r'{"Attach":{"process_id":1.5}}',
		r'{"Attach":{"process_id":"1"}}'] {
		if _ := parse_debug_args_request(&invalid) {
			assert false
		}
	}
}

fn test_json_positional_task_structs_preserve_defaults_and_original_fields() {
	minimal := r'["x","echo"]'
	value := parse_task_template(&minimal) or { panic(err) }
	assert value.label == 'x' && value.command == 'echo'
	assert value.show_summary && value.show_command && value.reveal == .always
	assert value.args.len == 0 && value.tags.len == 0
	complete := r'["x","echo",["arg"],{"K":"V"},"/tmp",true,true,"never","center","on_success",["tag"],"system",false,false,"all",["create_git_worktree"]]'
	full := parse_task_template(&complete) or { panic(err) }
	assert full.args == ['arg'] && full.env['K'] == 'V'
	assert full.cwd or { '' } == '/tmp'
	assert full.use_new_terminal && full.allow_concurrent_runs
	assert full.reveal == .never && full.reveal_target == .center && full.hide == .on_success
	assert full.tags == ['tag'] && !full.show_summary && !full.show_command
	assert full.save == .all && full.hooks == [TaskHook.create_worktree]
	batch_json := r'[["first","echo"],{"label":"second","command":"echo"}]'
	batch := parse_task_templates(&batch_json) or { panic(err) }
	assert batch.templates.len == 2 && batch.templates[1].label == 'second'
	for invalid in [r'[]', r'["x"]', r'["x","echo",null]',
		r'["x","echo",[],{},null,false,false,"always","dock","never",[],"system",true,true,"none",[],0]',
		r'["x","echo",[],{},null,false,false,"always","dock","never",[],{"program":"a","program":"b"}]'] {
		if _ := parse_task_template(&invalid) {
			assert false
		}
	}
}

fn test_json_positional_shell_and_attach_structs() {
	input := r'{"label":"x","command":"echo","shell":{"with_arguments":["bash",["-lc"],"Title"]}}'
	value := parse_task_template(&input) or { panic(err) }
	assert value.shell.kind == .with_arguments && value.shell.program == 'bash'
	assert value.shell.args == ['-lc'] && value.shell.title_override or { '' } == 'Title'
	without_title := r'{"label":"x","command":"echo","shell":{"with_arguments":["bash",[]]}}'
	short := parse_task_template(&without_title) or { panic(err) }
	assert short.shell.title_override == none
	attach := r'{"Attach":[123]}'
	request := parse_debug_args_request(&attach) or { panic(err) }
	assert request is AttachRequest
	if request is AttachRequest {
		assert request.process_id or { 0 } == 123
	}
	for invalid in [r'{"Attach":[]}', r'{"Attach":[null]}', r'{"Attach":[1,2]}'] {
		if _ := parse_debug_args_request(&invalid) {
			assert false
		}
	}
	for invalid in [
		r'{"label":"x","command":"echo","shell":{"with_arguments":["bash"]}}',
		r'{"label":"x","command":"echo","shell":{"with_arguments":["bash",null]}}',
		r'{"label":"x","command":"echo","shell":{"with_arguments":["bash",[],null,0]}}',
	] {
		if _ := parse_task_template(&invalid) {
			assert false
		}
	}
}

fn test_json_unit_strategy_and_hook_object_variants() {
	input := r'{"label":"x","command":"echo","reveal":{"never":null},"reveal_target":{"center":null},"hide":{"on_success":null},"save":{"all":null},"hooks":[{"create_git_worktree":null},"create_worktree"]}'
	value := parse_task_template(&input) or { panic(err) }
	assert value.reveal == .never && value.reveal_target == .center && value.hide == .on_success
	assert value.save == .all && value.hooks == [TaskHook.create_worktree]
	for invalid in [
		r'{"label":"x","command":"echo","reveal":{"always":null,"always":null}}',
		r'{"label":"x","command":"echo","save":{"all":1}}',
		r'{"label":"x","command":"echo","hooks":[{"create_worktree":null,"create_worktree":null}]}',
		r'{"label":"x","command":"echo","hooks":[{"create_worktree":{}}]}',
	] {
		if _ := parse_task_template(&invalid) {
			assert false
		}
	}
}
