module predictionmetricscli

import json2
import modules.agent.edit_prediction.keptrate

fn test_file_patch_application_newline_and_multiple_hunk_delta() {
	base := 'fn main() {\n    println!("hello");\n}\n'
	patch := '@@ -1,3 +1,3 @@\n fn main() {\n-    println!("hello");\n+    println!("world");\n }\n'
	assert apply_patch_to_excerpt(&base, &patch, 0, none)! == 'fn main() {\n    println!("world");\n}\n'
	multiple := '@@ -1 +1,2 @@\n-a\n+x\n+y\n@@ -3 +4 @@\n-c\n+z\n'
	original := 'a\nb\nc'
	assert apply_patch_to_excerpt(&original, &multiple, 0, none)! == 'x\ny\nb\nz'
	crlf := 'a\r\nb\r\n'
	assert split_preserving_final_empty_line(&crlf) == ['a', 'b', '']
	blank := '\n\n'
	assert split_preserving_final_empty_line(&blank) == ['', '']
	empty := ''
	assert split_preserving_final_empty_line(&empty).len == 0
	lines := ['a', '']
	assert join_lines(&lines, false) == 'a'
}

fn test_excerpt_fallback_global_priority_and_file_selection() {
	target := 'main.rs'
	base := 'a\nb\nc\nd\n'
	relative := '@@ -2,2 +2,2 @@\n-b\n-c\n+x\n+y\n'
	assert apply_patch_to_excerpt(&base, &relative, 100, none)! == 'a\nx\ny\nd\n'
	global := '@@ -6,2 +6,2 @@\n-a\n-b\n+x\n+y\n'
	assert apply_patch_to_excerpt(&base, &global, 5, none)! == 'x\ny\nc\nd\n'
	other := '--- a/other.rs\n+++ b/other.rs\n@@ -2 +2 @@\n-b\n+changed\n'
	assert apply_patch_to_excerpt(&base, &other, 0, &target)! == base
	matching := '--- a/main.rs\n+++ b/main.rs\n@@ -2 +2 @@\n-b\n+changed\n'
	assert apply_patch_to_excerpt(&base, &matching, 0, &target)! == 'a\nchanged\nc\nd\n'
	assert apply_patch_to_excerpt(&base, &relative, 0, &target)! == 'a\nx\ny\nd\n'
}

fn test_hunk_parsing_clipping_insert_boundaries_and_context_errors() {
	header := '@@ -0,0 +1,2 @@ function'
	assert parse_hunk_header(&header) or { panic('missing header') } == HunkHeader{ old_start: 0, old_count: 0, new_start: 1, new_count: 2 }
	bad := '@@ -4294967296 +1 @@'
	assert parse_hunk_header(&bad) == none
	path := ' b/src/main.rs '
	assert normalize_diff_path(&path) or { panic('path missing') } == 'src/main.rs'
	null_path := '--- /dev/null'
	assert parse_diff_filename(&null_path) == none
	text := 'preamble\n--- a/file.rs\n+++ b/file.rs\n@@ -1,2 +1,2 @@\n-old\n+new\n keep\n\\ No newline at end of file\n'
	hunks := parse_diff_hunks(&text)
	assert hunks.len == 1 && hunks[0].lines.len == 3
	assert hunks[0].filename or { '' } == 'file.rs'
	clipped := filter_hunk_to_excerpt(&hunks[0], 1, 2) or { panic('clipped missing') }
	assert clipped.old_start == 1 && clipped.lines.len == 2
	assert clipped.lines[0].kind == .addition && clipped.lines[1].kind == .context
	base := 'a\n'
	wrong := '@@ -1 +1 @@\n-missing\n+new\n'
	if result := apply_patch_to_excerpt(&base, &wrong, 0, none) {
		assert false, result
	} else {
		assert err.msg().contains('patch context mismatch near source row 0: expected ["missing"], found ["a"]')
	}
	insert := '@@ -0,0 +1 @@\n+x\n'
	empty := ''
	assert apply_patch_to_excerpt(&empty, &insert, 0, none)! == 'x'
}

fn test_argument_validation_modes_duplicate_flags_and_help() {
	args := ['--base', 'old', '--base', 'new', '--expected-patch', 'expected', '--actual-patch',
		'actual', '--prediction-index', '2']
	input := parse(&args)! as FilesInput
	assert input.base_path == 'new' && input.expected_patch_path == 'expected' && input.actual_patch_path == 'actual'
	json_args := ['--json', 'example.json', '--prediction-index', '3']
	json_input := parse(&json_args)! as JsonInput
	assert json_input.prediction_index == 3 && json_input.json_path == 'example.json'
	conflict := ['--json', 'e', '--base', 'b']
	if parsed_input := parse(&conflict) {
		assert false, parsed_input.str()
	} else {
		assert err.msg().contains('--json cannot be combined')
	}
	missing := ['--actual-patch']
	if parsed_input := parse(&missing) {
		assert false, parsed_input.str()
	} else {
		assert err.msg() == 'missing value for --actual-patch'
	}
	invalid := ['--prediction-index', '-1', '--json', 'e']
	if parsed_input := parse(&invalid) {
		assert false, parsed_input.str()
	} else {
		assert err.msg().contains('invalid value for --prediction-index (-1)')
	}
	unknown := ['--unknown']
	if parsed_input := parse(&unknown) {
		assert false, parsed_input.str()
	} else {
		assert err.msg() == 'unrecognized argument: --unknown'
	}
	help := ['--help', '--unknown']
	assert parse(&help)! is HelpInput
	flag := '--base'
	owned_arguments := new_arguments(args.clone())
	borrowed := owned_arguments.string_arg(1, &flag)!
	assert borrowed.text == 'old'
}

fn example_json(predictions string) string {
	return '{"prompt_inputs":{"cursor_excerpt":"first\\nsecond\\nthird\\n","excerpt_start_row":0},"cursor_path":"src/main.rs","expected_patches":["--- a/src/main.rs\\n+++ b/src/main.rs\\n@@ -2 +2 @@\\n-second\\n+changed\\n"]' + predictions + '}'
}

fn test_json_defaults_prediction_errors_context_and_real_metrics() {
	text := example_json('')
	example := json2.decode[JsonExample](text)!
	context := get_context_excerpts(&example)
	assert context.len == 1 && context[0].row_range.start == 0 && context[0].row_range.end == 3
	report := report_from_json_example(example, 99)!
	assert report.base == 'first\nsecond\nthird\n' && report.actual == report.base
	assert report.expected == 'first\nchanged\nthird\n'
	assert report.actual_changed_lines == 0
	assert report.editable_context_coverage.lines_tp == 3
	assert report.editable_context_coverage.files_tp == 1
	assert report.editable_context_coverage.lines_fp == 0 && report.editable_context_coverage.lines_fn == 0
	with_prediction := example_json(',"predictions":[{"actual_patch":""}]')
	bad_index := json2.decode[JsonExample](with_prediction)!
	if result := report_from_json_example(bad_index, 1) {
		assert false, result.actual
	} else {
		assert err.msg() == 'JSON input does not contain predictions[1]'
	}
	no_patches := JsonExample{ prompt_inputs: PromptInputs{ cursor_excerpt: '', excerpt_start_row: 0 }, cursor_path: 'x', expected_patches: [] }
	if result := report_from_json_example(no_patches, 0) {
		assert false, result.actual
	} else {
		assert err.msg() == 'JSON input is missing expected_patches[0]'
	}
	if result := json2.decode[JsonExample]('{"cursor_path":"x"}') {
		assert false, result.cursor_path
	} else {
		assert err.msg().contains('required')
	}
}

fn test_report_text_ansi_tokens_and_unicode_whitespace() {
	tokens := [keptrate.AnnotatedToken{ token: 'x ', annotation: .context },
		keptrate.AnnotatedToken{ token: 'a\t', annotation: .kept },
		keptrate.AnnotatedToken{ token: 'β\n', annotation: .discarded }]
	assert render_annotated_tokens(&tokens) == 'x·\x1b[30;42ma⇥\x1b[0m\x1b[30;41mβ↵\n\x1b[0m'
	text := example_json('')
	example := json2.decode[JsonExample](text)!
	report := report_from_json_example(example, 0)!
	printed := print_report(&report)
	assert printed.starts_with('Metrics\n=======\nkept_rate: ')
	assert printed.contains('delta_chr_f_beta: 0.500000')
	assert printed.contains('Exact line match\n----------------\n')
	assert printed.contains('actual_changed_lines: 0\n')
	assert printed.contains('Kept-rate explanation\n---------------------\n')
	assert printed.ends_with('Editable context files: P=100%, R=100%, F1=100% (tp: 1, fp: 0, fn: 0)\n')
}

struct TestIo {
	files map[string]string
mut:
	output string
	errors string
}

fn (io &TestIo) read_file(path &string) !string {
	value := io.files[*path] or { return error('file not found') }
	return value.clone()
}

fn (mut io TestIo) stdout(text &string) { io.output += *text }

fn (mut io TestIo) stderr(text &string) { io.errors += *text }

fn test_cli_entry_io_error_status_and_both_input_modes() {
	mut missing_io := CliIo(TestIo{})
	empty := []string{}
	assert main_entry(&empty, mut missing_io) == 1
	if mut missing_io is TestIo {
		assert missing_io.errors.starts_with('Usage:') && missing_io.errors.contains('error: missing arguments')
	}
	mut help_io := CliIo(TestIo{})
	help := ['-h']
	assert main_entry(&help, mut help_io) == 0
	mut files_io := CliIo(TestIo{
		files: {
			'b': 'a\n'
			'e': '@@ -1 +1 @@\n-a\n+b\n'
			'a': ''
		}
	})
	files_args := ['--base', 'b', '--expected-patch', 'e', '--actual-patch', 'a']
	assert main_entry(&files_args, mut files_io) == 0
	if mut files_io is TestIo {
		assert files_io.output.contains('Metrics\n') && files_io.errors == ''
	}
	mut json_io := CliIo(TestIo{
		files: {
			'example': example_json('')
		}
	})
	json_args := ['--json', 'example']
	assert main_entry(&json_args, mut json_io) == 0
	mut failure_io := CliIo(TestIo{})
	assert main_entry(&json_args, mut failure_io) == 1
	if mut failure_io is TestIo {
		assert failure_io.errors == 'error: failed to read example: file not found\n'
	}
}

fn owned_argument_after_owner_drop() !ArgumentValue {
	args := new_arguments(['retained value'.to_owned()])
	flag := '--base'
	return args.string_arg(0, &flag)!
}

fn drop_argument_owner(args Arguments) { _ = args.values.len }

fn test_argument_result_survives_owner_drop_and_move() ! {
	retained := owned_argument_after_owner_drop()!
	assert retained.text == 'retained value'
	args := new_arguments(['moved owner'.to_owned()])
	flag := '--base'
	value := args.string_arg(0, &flag)!
	drop_argument_owner(args)
	assert value.text == 'moved owner'
}
