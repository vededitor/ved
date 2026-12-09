// vtest vflags: -ownership
module utilmacros

fn test_cross_platform_literal_transformations_are_exact() {
	abs := '/Users/user/file.txt'.to_owned()
	assert path(&abs, .windows) == 'C:\\Users\\user\\file.txt'
	assert path(&abs, .other) == '/Users/user/file.txt'
	assert path_literal('relative/path', .windows) == 'relative\\path'
	assert uri_literal('file:///path/to/file', .windows) == 'file:///C:/path/to/file'
	assert uri_literal('file:///a file:///b', .windows) == 'file:///C:/a file:///C:/b'
	assert uri_literal('https://example.org/a', .windows) == 'https://example.org/a'
	assert lines_literal('Hello\nWorld', .windows) == 'Hello\r\nWorld'
	assert lines_literal('a\r\nb', .windows) == 'a\r\r\nb'
	assert lines_literal('Hello\nWorld', .other) == 'Hello\nWorld'
	assert abs == '/Users/user/file.txt'
}

fn test_perf_argument_parser_preserves_expressions_and_last_override() {
	mut args := PerfArgs{}
	args.parse_into(&PerfArgument{ name: 'iterations', value: 'count + 1' })!
	args.parse_into(&PerfArgument{ name: 'weight', value: '30' })!
	args.parse_into(&PerfArgument{ name: 'important' })!
	assert args.importance == .important
	args.parse_into(&PerfArgument{ name: 'fluff' })!
	assert args.importance == .fluff
	assert args.iterations or { '' } == 'count + 1'
	assert args.weight or { '' } == '30'
	mut rejected := false
	args.parse_into(&PerfArgument{ name: 'unknown' }) or { rejected = true; assert err.msg() == 'unexpected identifier' }
	assert rejected
	mut no_value := false
	args.parse_into(&PerfArgument{ name: 'iterations' }) or { no_value = true }
	assert no_value
}

fn definition() FunctionDefinition {
	return FunctionDefinition{ attributes: ['ui2::test', 'should_panic'], visibility: 'pub', name: 'test_render', parameters: 'mut cx UiContext', return_type: '!', type_parameters: ['T'], body: 'assert render(mut cx)' }
}

fn test_disabled_perf_preserves_function_and_does_not_duplicate_test_attribute() {
	input := definition()
	emitted := perf(&[]PerfArgument{}, input, false)!
	assert emitted.len == 1
	assert emitted[0].attributes == ['ui2::test', 'should_panic', 'allow(non_snake_case)']
	assert emitted[0].name == 'test_render'
	assert emitted[0].parameters == 'mut cx UiContext'
	assert emitted[0].body == 'assert render(mut cx)'
	assert emitted[0].type_parameters == ['T']
}

fn test_enabled_perf_generates_loop_and_independent_metadata_test() {
	arguments := [PerfArgument{ name: 'critical' }, PerfArgument{ name: 'iterations', value: '2' }, PerfArgument{ name: 'weight', value: '30' }]
	emitted := perf(&arguments, definition(), true)!
	assert emitted.len == 2
	assert emitted[0].name == 'test_render__ZED_PERF_FN'
	assert emitted[1].name == 'test_render__ZED_PERF_MDATA'
	assert emitted[0].v_name() == 'test_render__zed_perf_fn'
	assert emitted[1].v_name() == 'test_render__zed_perf_mdata'
	assert emitted[0].body.contains('ZED_PERF_ITER')
	assert emitted[0].body.contains('parse_iteration_count(&iter_value)')
	assert emitted[0].body.contains('for _ in u64(0) .. iter_count')
	assert emitted[0].body.contains('assert render(mut cx)')
	assert emitted[1].parameters == '' && emitted[1].return_type == ''
	assert emitted[1].type_parameters.len == 0
	assert emitted[1].visibility == 'pub'
	assert emitted[1].attributes == ['test', 'allow(non_snake_case)']
	assert emitted[1].body.contains('ZED_MDATA_ iter_count')
	assert emitted[1].body.contains('ZED_MDATA_ importance critical')
	assert !emitted[1].body.contains('should_panic')
}

fn test_default_metadata_and_runtime_iteration_parsing() {
	emitted := perf(&[]PerfArgument{}, FunctionDefinition{ name: 'test_default', body: 'assert true' }, true)!
	assert emitted[0].attributes == ['test', 'allow(non_snake_case)']
	assert !emitted[1].body.contains('iter_count')
	assert emitted[1].body.contains('(50).str()')
	assert emitted[1].body.contains('importance average')
	assert parse_literal('0')! == 0
	assert parse_literal('123')! == 123
	for invalid in ['', '-1', 'abc', '18446744073709551616'] {
		mut rejected := false
		parse_iteration_count(&invalid) or { rejected = true }
		assert rejected
	}
}

fn path_literal(value string, target TargetOs) string { return path(&value, target) }
fn uri_literal(value string, target TargetOs) string { return uri(&value, target) }
fn lines_literal(value string, target TargetOs) string { return line_endings(&value, target) }
fn parse_literal(value string) !u64 { return parse_iteration_count(&value) }
