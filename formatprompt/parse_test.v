// SPDX-License-Identifier: GPL-3.0-or-later
// Successful parse paths from format_prompt.rs, with typed external-service fixtures.
// vtest vflags: -ownership -W -gc none -no-parallel
module formatprompt

fn parse_example(excerpt string, cursor int, previous string) Example {
	prompt := 'reasoning\n${editable_region_start}${previous}${editable_region_end}\n'
	return Example{
		spec:              ExampleSpec{ cursor_path: 'src/main.rs'.to_owned() }
		has_prompt:        true
		prompt:            ExamplePrompt{ input: prompt }
		has_prompt_inputs: true
		prompt_inputs:     PromptInput{ cursor_excerpt: excerpt, cursor_offset_in_excerpt: cursor }
	}
}

fn parse_repeated_diff(old &string, new &string, old_row u32, new_row u32, context_lines u32) !string {
	assert *old == 'same'
	assert *new == 'sa雪me'
	assert old_row == 2 && new_row == 2 && context_lines == 1
	return '@@ -3 +3 @@\n-same\n+sa雪me\n'.to_owned()
}

fn parse_repeated_cursor(path &string, offset int, new &string, content &string, region_start int, row int) !ActualCursor {
	assert *path == 'src/main.rs'
	assert offset == 5 // UTF-8 byte offset after the three-byte snow character.
	assert *new == 'sa雪me'
	assert *content == 'same\nother\nsame\ntail'
	assert region_start == 11 && row == 2
	return ActualCursor{ path: path.clone(), row: 2, column: 5 }
}

fn test_teacher_parse_selects_closest_repeated_region_and_returns_cursor() {
	example := parse_example('same\nother\nsame\ntail'.to_owned(), 13, 'sa<|user_cursor|>me'.to_owned())
	response := 'Explanation\n${editable_region_start}sa雪${user_cursor_marker}me${editable_region_end}\n'
	host := Host{ unified_diff: parse_repeated_diff, actual_cursor: parse_repeated_cursor }
	output := teacher_parse(&example, &response, &host) or { panic(err) }
	assert output.patch == '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -3 +3 @@\n-same\n+sa雪me\n'
	assert output.has_cursor
	assert output.cursor == ActualCursor{ path: 'src/main.rs', row: 2, column: 5 }
	// Parsing borrows both inputs, and removes markers only from owned local text.
	assert example.prompt.input.contains(user_cursor_marker)
	assert response.contains(user_cursor_marker)
}

fn parse_leading_blank_diff(old &string, new &string, old_row u32, new_row u32, context_lines u32) !string {
	assert *old == '\nold'
	assert *new == '\nnew'
	assert old_row == 1 && new_row == 1 && context_lines == 2
	return '@@ -2,2 +2,2 @@\n \n-old\n+new\n'.to_owned()
}

fn parse_leading_blank_cursor(path &string, offset int, new &string, content &string, region_start int, row int) !ActualCursor {
	assert *path == 'src/main.rs'
	assert *new == '\nnew' && *content == 'head\n\nold\nfoot'
	assert region_start == 5 && row == 1
	// Preserve the source's order: it measures the cursor before restoring the
	// omitted leading newline, so the callback still receives offset 3.
	assert offset == 3
	return ActualCursor{ path: path.clone(), row: 2, column: 2 }
}

fn test_teacher_parse_restores_leading_blank_line_in_source_order() {
	example := parse_example('head\n\nold\nfoot'.to_owned(), 8, '\nold'.to_owned())
	response := '${editable_region_start}new${user_cursor_marker}${editable_region_end}'
	host := Host{ unified_diff: parse_leading_blank_diff, actual_cursor: parse_leading_blank_cursor }
	output := teacher_parse(&example, &response, &host) or { panic(err) }
	assert output.patch.ends_with('@@ -2,2 +2,2 @@\n \n-old\n+new\n')
	assert output.has_cursor && output.cursor.row == 2 && output.cursor.column == 2
}

fn parse_crlf_diff(old &string, new &string, old_row u32, new_row u32, context_lines u32) !string {
	// Rust trim_suffix('\n') removes one LF only; the preceding CR survives.
	assert *old == 'old\r' && *new == 'new\r'
	assert old_row == 1 && new_row == 1 && context_lines == 1
	return '@@ -2 +2 @@\n-old\r\n+new\r\n'.to_owned()
}

fn test_teacher_parse_without_cursor_preserves_crlf_content() {
	example := parse_example('a\r\nold\r\nz'.to_owned(), 4, 'old\r\n'.to_owned())
	response := '${editable_region_start}new\r\n${editable_region_end}'
	host := Host{ unified_diff: parse_crlf_diff }
	output := teacher_parse(&example, &response, &host) or { panic(err) }
	assert output.patch == '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -2 +2 @@\n-old\r\n+new\r\n'
	assert !output.has_cursor
}

fn parse_span_fixture(block &string) !MarkerSpan {
	if block.starts_with('<|marker_a|>\n') {
		assert *block == '<|marker_a|>\nnew one\n<|marker_b|>\n'
		return MarkerSpan{ start: '<|marker_a|>'.to_owned(), end: '<|marker_b|>'.to_owned(), new_text: 'new one\n'.to_owned() }
	}
	assert *block == '<|marker_c|>\nnew<|user_cursor|> two\n<|marker_d|>\n'
	return MarkerSpan{ start: '<|marker_c|>'.to_owned(), end: '<|marker_d|>'.to_owned(), new_text: 'new<|user_cursor|> two\n'.to_owned() }
}

fn parse_multi_patch(input &PromptInput, spans &[]MarkerSpan, marker &string) !PatchWithCursor {
	assert input.cursor_excerpt == 'existing\n'
	assert spans.len == 2 && *marker == user_cursor_marker
	assert (*spans)[0].start == '<|marker_a|>' && (*spans)[0].end == '<|marker_b|>'
	assert (*spans)[0].new_text == 'new one\n'
	assert (*spans)[1].start == '<|marker_c|>' && (*spans)[1].end == '<|marker_d|>'
	assert (*spans)[1].new_text == 'new<|user_cursor|> two\n'
	return PatchWithCursor{
		patch:      '--- a/src/other.rs\n+++ b/src/other.rs\n@@ -11 +11 @@\n-old two\n+new two\n'.to_owned()
		has_cursor: true
		cursor:     PatchCursor{
			path:                      'src/other.rs'.to_owned()
			cursor_offset_in_new_text: 3
			new_text:                  'new two\n'.to_owned()
			old_text:                  'old two\n'.to_owned()
			start_row:                 10
		}
	}
}

fn parse_jumps_cursor(path &string, offset int, new &string, old &string, region_start int, row int) !ActualCursor {
	assert *path == 'src/other.rs'
	assert offset == 3 && *new == 'new two\n' && *old == 'old two\n'
	assert region_start == 0 && row == 10
	return ActualCursor{ path: path.clone(), row: 10, column: 3 }
}

fn test_jumps_parse_orders_marker_spans_and_normalizes_crlf_fences() {
	example := Example{ has_prompt_inputs: true, prompt_inputs: PromptInput{ cursor_excerpt: 'existing\n'.to_owned() } }
	response := 'analysis\r\n```text\r\nignore this\r\n```\r\n`````rust\r\n<|marker_a|>\r\nnew one\r\n<|marker_b|>\r\n`````\r\nbetween\r\n`````\r\n<|marker_c|>\r\nnew<|user_cursor|> two\r\n<|marker_d|>\r\n`````\r\n'
	host := Host{ extract_marker_span: parse_span_fixture, build_patch: parse_multi_patch, actual_cursor: parse_jumps_cursor }
	output := jumps_parse(&example, &response, &host) or { panic(err) }
	assert output.patch == '--- a/src/other.rs\n+++ b/src/other.rs\n@@ -11 +11 @@\n-old two\n+new two\n'
	assert output.has_cursor && output.cursor == ActualCursor{ path: 'src/other.rs', row: 10, column: 3 }
}

fn parse_single_patch(input &PromptInput, spans &[]MarkerSpan, marker &string) !PatchWithCursor {
	assert input.cursor_excerpt == 'existing\n'
	assert spans.len == 1 && (*spans)[0].new_text == 'new one\n'
	assert *marker == user_cursor_marker
	return PatchWithCursor{ patch: '--- a/one\n+++ b/one\n@@ -1 +1 @@\n-old one\n+new one\n'.to_owned() }
}

fn test_jumps_parse_returns_patch_without_invoking_cursor_adapter() {
	example := Example{ has_prompt_inputs: true, prompt_inputs: PromptInput{ cursor_excerpt: 'existing\n'.to_owned() } }
	response := 'reasoning\n`````\n<|marker_a|>\nnew one\n<|marker_b|>\n`````\n'
	host := Host{ extract_marker_span: parse_span_fixture, build_patch: parse_single_patch }
	output := jumps_parse(&example, &response, &host) or { panic(err) }
	assert output.patch == '--- a/one\n+++ b/one\n@@ -1 +1 @@\n-old one\n+new one\n'
	assert !output.has_cursor
}

fn parse_rejected_span(_ &string) !MarkerSpan { return error('invalid marker span') }

fn parse_rejected_patch(_ &PromptInput, _ &[]MarkerSpan, _ &string) !PatchWithCursor {
	return error('patch assembly failed')
}

fn test_normal_parse_failures_propagate_exact_local_or_adapter_error() {
	example := parse_example('unrelated'.to_owned(), 0, 'absent'.to_owned())
	response := '${editable_region_start}replacement${editable_region_end}'
	empty_host := Host{}
	mut missing_region := false
	teacher_parse(&example, &response, &empty_host) or {
		assert err.msg() == 'editable region not found in prompt content'
		missing_region = true
	}
	assert missing_region
	jumps_example := Example{ has_prompt_inputs: true }
	jumps_response := '`````\n<|marker_a|>\nnew one\n<|marker_b|>\n`````'
	bad_span := Host{ extract_marker_span: parse_rejected_span }
	mut span_failed := false
	jumps_parse(&jumps_example, &jumps_response, &bad_span) or {
		assert err.msg() == 'invalid marker span'
		span_failed = true
	}
	assert span_failed
	bad_patch := Host{ extract_marker_span: parse_span_fixture, build_patch: parse_rejected_patch }
	mut patch_failed := false
	jumps_parse(&jumps_example, &jumps_response, &bad_patch) or {
		assert err.msg() == 'patch assembly failed'
		patch_failed = true
	}
	assert patch_failed
}
