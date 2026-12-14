// vtest vflags: -ownership
module tasktemplate

fn test_unicode_alphabetic_combining_marks_in_variable_names() {
	name := 'ZED_CUSTOM_' + rune(0x345).str()
	context := TaskContext{task_variables: {name.clone(): 'value'}}
	input := '$' + name
	assert substitute_variables_in_str(&input, &context)? == 'value'
	assert is_rust_alphanumeric(rune(0x345))
	assert is_rust_alphanumeric(rune(0x2160))
	assert !is_rust_alphanumeric(rune(0x2003))
}

fn test_unicode_whitespace_does_not_make_a_runnable_task() {
	space := rune(0xa0).str() + rune(0x2003).str()
	context := TaskContext{}
	id := 'unicode'
	label_only := TaskTemplate{label: space.clone(), command: 'echo'}
	assert label_only.resolve_task(&id, &context) == none
	command_only := TaskTemplate{label: 'run', command: space}
	assert command_only.resolve_task(&id, &context) == none
}
