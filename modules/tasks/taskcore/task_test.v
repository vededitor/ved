module taskcore

import json2

fn test_variable_names_and_source_asymmetry() {
	name := VariableName{ kind: .file }
	assert name.str() == 'ZED_FILE'
	assert name.template_value() == '$ZED_FILE'
	assert name.template_value_with_whitespace() == '"$ZED_FILE"'
	custom_input := 'ZED_CUSTOM_name'
	custom := variable_from_str(&custom_input) or { panic(err) }
	assert custom.kind == .custom && custom.custom_name == 'name'
	assert custom.str() == custom_input
	// The pinned FromStr intentionally has no PICK_PID branch, although Display does.
	pid := VariableName{ kind: .pick_process_id }
	pid_text := pid.str()
	if _ := variable_from_str(&pid_text) {
		assert false
	}
	invalid := 'FILE'
	if _ := variable_from_str(&invalid) {
		assert false
	}
}

fn test_variables_replace_remove_sweep_and_iteration() {
	mut variables := TaskVariables{}
	file := VariableName{ kind: .file }
	assert variables.insert(file.clone(), 'first'.to_owned()) == none
	assert variables.insert(file.clone(), 'second'.to_owned()) or { '' } == 'first'
	assert *(variables.get(&file) or { panic('missing') }) == 'second'
	variables.insert(VariableName{ kind: .custom, custom_name: '_capture' }, 'private')
	variables.insert(VariableName{ kind: .custom, custom_name: 'visible' }, 'public')
	variables.sweep()
	assert variables.iter().len == 2
	for view in variables.iter() {
		assert view.value.len > 0
	}
	assert variables.remove(&file) or { '' } == 'second'
	assert variables.get(&file) == none
	other := variables_from_iter([
		VariableBinding{ variable: file.clone(), value: 'third' },
		VariableBinding{ variable: file.clone(), value: 'fourth' },
	])
	variables.extend(other)
	assert *(variables.get(&file) or { panic('missing') }) == 'fourth'
	entries := variables.into_iter()
	assert entries.len == 2
}

fn test_proto_and_shell_roundtrip_defaults() {
	terminal := SpawnInTerminal{ id: TaskId{ value: 'id' }, label: 'build', full_label: 'full', command: 'cargo', args: ['build'], env: {
		'RUST_LOG': 'info'
	}, cwd: '/work', show_summary: true, use_new_terminal: true }
	proto := terminal.to_proto()
	copy := spawn_from_proto(proto)
	assert copy.label == terminal.label && copy.args == terminal.args
	assert copy.cwd or { '' } == '/work'
	assert copy.id.value == '' && !copy.show_summary && !copy.use_new_terminal
	assert copy.save == .none_
	shell := Shell{ kind: .with_arguments, program: 'bash', args: ['-lc'], title_override: 'title' }
	restored := shell_from_proto(shell_to_proto(shell)) or { panic(err) }
	assert restored.program == 'bash' && restored.args == ['-lc'] && restored.title_override == none
	if _ := shell_from_proto(ProtoShell{}) {
		assert false
	}
}

fn count_with_clone(context &SharedTaskContext) u64 {
	copy := context.clone()
	return copy.strong_count()
}

fn test_shared_context_retains_one_allocation() {
	context := shared_context(TaskContext{ cwd: '/work', project_env: {
		'MODE': 'test'
	} })
	assert context.strong_count() == 1
	assert count_with_clone(&context) == 2
	assert context.strong_count() == 1
	assert context.deref().cwd or { '' } == '/work'
	assert context.deref().project_env['MODE'] == 'test'
	default_context := SharedTaskContext{}
	assert default_context.deref().project_env.len == 0
}

fn test_resolved_task_borrowed_accessors() {
	task := ResolvedTask{ template: TaskTemplate{ label: 'template' }, resolved: SpawnInTerminal{ label: 'resolved' }, used_variables: [VariableName{ kind: .file }] }
	assert task.original_task().label == 'template'
	assert *task.display_label() == 'resolved'
	assert task.substituted_variables().len == 1
}

fn test_replacer_variables_commands_defaults_and_escaping() {
	replacer := new_replacer({
		'file':            'ZED_FILE'
		'workspaceFolder': 'ZED_WORKTREE_ROOT'
	}).with_commands({
		'pickProcess': 'ZED_PICK_PID'
	})
	input := r'${file} $workspaceFolder ${env:HOME} ${command:pickProcess} $PATH'
	assert replacer.replace(&input) == r'${ZED_FILE} ${ZED_WORKTREE_ROOT} ${HOME} ${ZED_PICK_PID} $PATH'
	defaults := r'${file:fallback} ${unknown:unchanged} ${unknown:-fallback} ${file:-fallback}'
	assert replacer.replace(&defaults) == r'${ZED_FILE:fallback} ${unknown:unchanged} fallback ${ZED_FILE}'
	escaped := r'$$file ${unclosed $file'
	assert replacer.replace(&escaped) == r'$file ${unclosed ${ZED_FILE}'
	empty := r'${:-x} ${unknown:-}'
	assert replacer.replace(&empty) == r'${:-x} '
}

fn test_replacer_recurses_objects_arrays_and_scalars() {
	replacer := new_replacer({
		'file': 'ZED_FILE'
	})
	input := json2.decode[json2.Any](r'{"${file}":["$file",3,true,null],"keep":{"x":"${env:HOME}"}}') or { panic(err) }
	result := replacer.replace_value(input)
	expected := json2.decode[json2.Any](r'{"${ZED_FILE}":["${ZED_FILE}",3,true,null],"keep":{"x":"${HOME}"}}') or { panic(err) }
	assert result == expected
}
