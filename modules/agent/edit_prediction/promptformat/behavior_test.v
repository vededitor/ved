// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module promptformat

import sync.arc

fn test_fences_with_embedded_shorter_fence() {
	response := 'reason\n`````rust\none\n```\ntwo\n`````\nafter\n```\nNO_EDITS\n```\n'
	blocks := extract_all_codeblocks(&response)
	assert blocks == ['one\n```\ntwo\n', 'NO_EDITS\n']
	assert (extract_last_codeblock(&response) or { panic('missing block') }) == 'NO_EDITS\n'
	malformed := '```rust\nunclosed'
	assert extract_all_codeblocks(&malformed).len == 0
}

fn test_editable_region_uses_last_markers_and_removes_one_newline() {
	text := '<|editable_region_start|>\nold\n<|editable_region_end|>\n<|editable_region_start|>\nnew\n\n\n<|editable_region_end|>'
	assert (extract_editable_region(&text) or { panic(err) }) == 'new\n'
	invalid := '<|editable_region_start|>\n\n<|editable_region_end|>'
	if _ := extract_editable_region(&invalid) {
		assert false
	}
	empty := ''
	assert line_start_offset(&empty, 0) == ?int(0)
	assert line_start_offset(&empty, 1) == none
}

fn test_cursor_excerpt_fallback_and_exact_byte_offsets() {
	example := Example{ spec: ExampleSpec{ cursor_path: 'src/é.v' }, prompt_inputs: PromptInput{ cursor_excerpt: 'éx\n', cursor_offset_in_excerpt: 2 } }
	excerpt := extract_cursor_excerpt_from_example(&example) or { panic('missing excerpt') }
	assert excerpt == '`````src/é.v\n<|editable_region_start|>\né<|user_cursor|>x\n\n<|editable_region_end|>\n`````'
	narrow := teacher_format_cursor_excerpt(&example, Range{ start: 0, end: 3 }, Range{ start: 0, end: 4 })
	assert narrow == '`````src/é.v\n<|editable_region_start|>\né<|user_cursor|>x\n<|editable_region_end|>\n\n`````'
}

fn test_history_line_budget_and_no_edit_results() {
	history := []string{len: 130, init: '${index}'}.join('\n')
	formatted := teacher_format_edit_history(&history)
	assert formatted.starts_with('2\n3\n')
	assert formatted.ends_with('129\n[...truncated...]')
	host := Host{}
	example := Example{}
	response := 'All done\n```\nNO_EDITS\n```'
	result := teacher_parse(&host, &example, &response) or { panic(err) }
	assert result.patch.len == 0
	assert result.cursor == none
}

fn fixture_omitted(excerpt &RelatedExcerpt, next ?int, max_row int) bool {
	endpoint := next or { max_row }
	return excerpt.row_range.end < endpoint
}

fn test_jumps_budget_prefers_order_but_renders_file_order() {
	files := [
		RelatedFile{ path: 'cursor.v', excerpts: [RelatedExcerpt{ text: 'cursor', row_range: Range{ start: 0, end: 1 } }], max_row: 1 },
		RelatedFile{ path: 'a.v', excerpts: [RelatedExcerpt{ text: 'AAA', row_range: Range{ start: 0, end: 1 }, order: 2 }], max_row: 1 },
		RelatedFile{ path: 'b.v', excerpts: [RelatedExcerpt{ text: 'BBB', row_range: Range{ start: 0, end: 1 }, order: 1 }], max_row: 1 },
	]
	input := PromptInput{ related_files: files }
	host := Host{ rows_omitted_after_excerpt: fixture_omitted }
	markers := []SnippetMarkers{}
	limited := jumps_format_context(&host, &input, &markers, 6, 0)
	assert limited == '`````b.v\nBBB\n`````\n\n'
	full := jumps_format_context(&host, &input, &markers, 100, 0)
	assert full == '`````a.v\nAAA\n`````\n\n`````b.v\nBBB\n`````\n\n'
}

fn fixture_retrieve(mut example Example, _ arc.Arc[NativeResource], _ &ExampleProgress, kinds []ContextRetrievalType, force bool, _ arc.Arc[NativeResource]) ! {
	assert kinds == [ContextRetrievalType.lsp]
	assert !force
	assert example.prompt_inputs != none
}

fn fixture_progress(_ &ExampleProgress, step ProgressStep) StepProgress {
	assert step == .format_prompt
	return StepProgress{}
}

fn fixture_status(_ &StepProgress, status &string) {
	assert *status == 'formatting zeta2 prompt'
}

fn fixture_zeta(_ &PromptInput, _ ZetaFormat) ?string { return 'student prompt'.to_owned() }

fn fixture_prefill(_ &PromptInput, _ ZetaFormat) string { return 'prefill'.to_owned() }

fn fixture_expected(_ &PromptInput, _ ZetaFormat, patch &string, cursor ?int) !string {
	if *patch == 'rejected' { return error('invalid rejected patch') }
	assert *patch == 'expected'
	assert cursor == ?int(2)
	return 'expected result'.to_owned()
}

fn test_zeta_format_keeps_prompt_inputs_and_ignores_invalid_rejected_output() {
	host := Host{ retrieve_context: fixture_retrieve, start_progress: fixture_progress, set_substatus: fixture_status, format_zeta_prompt: fixture_zeta, get_prefill: fixture_prefill, format_expected_output: fixture_expected }
	mut example := Example{ spec: ExampleSpec{ cursor_path: 'a.v', expected_patches: [ExpectedPatch{ patch: 'expected', cursor_offset: 2 }], rejected_patch: 'rejected' }, prompt_inputs: PromptInput{ cursor_excerpt: 'content' } }
	args := FormatPromptArgs{ provider: PredictionProvider{ kind: .zeta2 } }
	progress := ExampleProgress{}
	run_format_prompt(&host, mut example, &args, arc.new(NativeResource{}), &progress, arc.new(NativeResource{})) or { panic(err) }
	prompt := example.prompt or { panic('missing prompt') }
	assert prompt.input == 'student prompt'
	assert prompt.expected_output == ?string('expected result')
	assert prompt.rejected_output == none
	assert prompt.prefill == ?string('prefill')
	input := example.prompt_inputs or { panic('missing retained input') }
	assert input.cursor_excerpt == 'content'
}
