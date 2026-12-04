// vtest vflags: -ownership
module formatprompt

import strings
import sync.arc

fn example_input(text string, cursor int) Example {
	return Example{
		spec:              ExampleSpec{ cursor_path: 'src/main.rs' }
		has_prompt_inputs: true
		prompt_inputs:     PromptInput{ cursor_excerpt: text, cursor_offset_in_excerpt: cursor }
	}
}

fn template_fixture(name &string) !string {
	if *name == 'teacher.md' {
		return '{{context}}\n{{edit_history}}\n{{diagnostics}}\n# 3. Current File\n{{cursor_excerpt}}'
	}
	return '{{context}}\n{{edit_history}}\n{{cursor_excerpt}}'
}

fn diagnostics_fixture(_ &[]Diagnostic, row ?u32, budget int) !string {
	assert row or { u32(999) } == 12
	assert budget == 2000
	return '<filename>diagnostics\nproblem'
}

fn write_snippet_fixture(mut out strings.Builder, text &string, markers &[]Marker, injection ?CursorInjection) ! {
	for marker in *markers { out.write_string(marker.label) }
	if cursor := injection {
		out.write_string((*text)[..cursor.offset])
		out.write_string(cursor.marker)
		out.write_string((*text)[cursor.offset..])
	} else {
		out.write_string(*text)
	}
}

fn rows_omitted_fixture(excerpt &Excerpt, next ?u32, max_row u32) !bool {
	if next_row := next { return excerpt.row_range.end < next_row }
	return excerpt.row_range.end < max_row
}

fn test_code_fences_respect_nested_and_unclosed_blocks() {
	text := 'reasoning\n````rust\nalpha\n```\ninner\n```\nomega\n````\n```\nNO_EDITS\n```\n```unclosed\nx'
	blocks := extract_all_codeblocks(&text)
	assert blocks == ['alpha\n```\ninner\n```\nomega\n', 'NO_EDITS\n']
	assert extract_last_codeblock(&text) or { panic('last') } == 'NO_EDITS\n'
	empty := '```\n```'
	assert extract_last_codeblock(&empty) or { panic('empty') } == ''
	assert extract_all_codeblocks(&empty) == ['']
}

fn test_editable_regions_history_and_offsets() {
	text := 'prefix\n<|editable_region_start|>\nold\n<|editable_region_end|>\n<|editable_region_start|>\nnew\n<|editable_region_end|>'
	assert extract_editable_region(&text) or { panic(err) } == 'new'
	malformed := '<|editable_region_end|><|editable_region_start|>\n'
	if _ := extract_editable_region(&malformed) { panic('accepted reversed markers') }
	mut lines := []string{}
	for index in 0 .. 130 { lines << index.str() }
	history := lines.join('\n')
	formatted := teacher_format_edit_history(&history)
	assert formatted.starts_with('2\n3\n')
	assert formatted.ends_with('129\n[...truncated...]')
	empty := ''
	assert teacher_format_edit_history(&empty) == '(No edit history)'
	unicode := '雪\nabc\n'
	assert line_start_offset(&unicode, 1) or { -1 } == 4
	assert line_start_offset(&unicode, 2) or { -1 } == 8
	assert line_start_offset(&unicode, 3) == none
	crlf := 'a\r\nb\r\r\nc\r'
	assert teacher_format_edit_history(&crlf) == 'a\nb\r\nc\r'
}

fn test_unicode_whitespace_in_fences_and_no_edits() {
	response := '```\n\u2003NO_EDITS\u00a0\n\u2003```\u00a0'
	example := Example{}
	host := Host{}
	assert (teacher_parse(&example, &response, &host) or { panic(err) }).patch == ''
	assert (jumps_parse(&example, &response, &host) or { panic(err) }).patch == ''
	plain := '\u2003NO_EDITS\u00a0'
	assert (jumps_parse(&example, &plain, &host) or { panic(err) }).patch == ''
}

fn test_teacher_prompt_and_excerpt_fallback() {
	mut example := example_input('before\nhello\nafter', 9)
	example.prompt_inputs.excerpt_start_row = 11
	host := Host{ get_prompt: template_fixture, format_diagnostics: diagnostics_fixture }
	text := teacher_format_prompt(&example, ByteRange{7, 12}, ByteRange{0, 18}, true, &host) or { panic(err) }
	assert text.contains('# 4. Diagnostics\n\nproblem')
	assert text.contains('he<|user_cursor|>llo')
	example.prompt = ExamplePrompt{ input: text }
	example.has_prompt = true
	excerpt := extract_cursor_excerpt_from_example(&example) or { panic('excerpt') }
	assert excerpt.starts_with('`````src/main.rs\nbefore\n')
	example.has_prompt = false
	fallback := extract_cursor_excerpt_from_example(&example) or { panic('fallback') }
	assert fallback.contains('<|editable_region_start|>\nbefore\nhe<|user_cursor|>llo')
	// A saved Current File section with malformed fences returns none; it
	// must not silently fall through to the available prompt inputs.
	example.has_prompt = true
	for malformed in ['# 3. Current File', '# 3. Current File\n```path',
		'# 3. Current File\n```path\nmissing closer'] {
		example.prompt = ExamplePrompt{ input: malformed.clone() }
		assert extract_cursor_excerpt_from_example(&example) == none
	}
	example.prompt = ExamplePrompt{ input: 'No current file section' }
	assert (extract_cursor_excerpt_from_example(&example) or { panic('section fallback') }).contains(user_cursor_marker)
}

fn test_no_edits_paths_do_not_require_external_services() {
	example := Example{}
	host := Host{}
	for response in ['NO_EDITS', 'reasoning\n```\nNO_EDITS\n```', 'more reasoning NO_EDITS'] {
		teacher := teacher_parse(&example, &response, &host) or { panic(err) }
		jumps := jumps_parse(&example, &response, &host) or { panic(err) }
		assert teacher.patch == '' && !teacher.has_cursor
		assert jumps.patch == '' && !jumps.has_cursor
	}
	input := 'make changes'
	if _ := teacher_parse(&example, &input, &host) { panic('missing prompt accepted') }
}

fn test_jumps_budget_priority_and_cursor_exclusion() {
	input := PromptInput{
		has_related_files: true
		related_files:     [
			RelatedFile{ path: 'cursor', max_row: 1, excerpts: [Excerpt{ text: 'CURSOR', order: 0, row_range: RowRange{0, 1} }] },
			RelatedFile{
				path:     'a'
				max_row:  4
				excerpts: [
					Excerpt{ text: 'late', order: 2, row_range: RowRange{0, 1} },
					Excerpt{ text: 'early', order: 1, row_range: RowRange{3, 4} },
				]
			},
		]
	}
	table := []SnippetMarkers{}
	host := Host{ write_snippet: write_snippet_fixture, rows_omitted: rows_omitted_fixture }
	// The complete file header/suffix costs four tokens and "early\n" costs
	// two; selecting a later source excerpt still renders source-file order.
	context := jumps_format_context(&input, &table, 6, 0, &host) or { panic(err) }
	assert !context.contains('CURSOR')
	assert context.contains('early') && !context.contains('late')
	assert jumps_format_context(&input, &table, 0, 0, &host) or { panic(err) } == '(No context)'
}

fn test_jumps_current_file_marker_requirements() {
	example := example_input('abc', 1)
	input := PromptInput{
		has_related_files: true
		related_files:     [RelatedFile{
			path:     'src/main.rs'
			max_row:  3
			excerpts: [Excerpt{ text: 'abc', row_range: RowRange{0, 1} }]
		}]
	}
	table := [SnippetMarkers{ markers: [Marker{ label: '<|marker_a|>' }] }]
	host := Host{ write_snippet: write_snippet_fixture }
	text := jumps_format_cursor_excerpt(&example, &input, &table, RelatedFileCursor{ offset_in_excerpt: 1 }, &host) or { panic(err) }
	assert text.contains('<|marker_a|>a<|user_cursor|>bc\n...\n')
	empty := []SnippetMarkers{}
	if _ := jumps_format_cursor_excerpt(&example, &input, &empty, RelatedFileCursor{}, &host) {
		panic('missing marker accepted')
	}
}

fn retrieve_fixture(mut example Example, owner arc.Arc[AppState], _ &ExampleProgress, kinds []ContextRetrievalType, flag bool, _ AsyncApp) ! {
	assert owner.get().identity == 'state'
	assert owner.strong_count() >= 2
	assert kinds == [.lsp] && !flag
	example.has_prompt_inputs = true
	example.prompt_inputs = PromptInput{ cursor_excerpt: 'abc', cursor_offset_in_excerpt: 1 }
}

fn start_fixture(_ &ExampleProgress, step Step) !StepProgress {
	assert step == .format_prompt
	return StepProgress{1}
}

fn status_fixture(_ &StepProgress, text &string) ! {
	assert *text == 'formatting teacher prompt'
}

fn ranges_fixture(_ &PromptInput, _ ZetaFormat) !ResolvedCursorRegion {
	return ResolvedCursorRegion{ByteRange{0, 3}, ByteRange{0, 3}}
}

fn test_orchestration_keeps_shared_state_and_moves_prompt_output() {
	state := arc.new(AppState{ identity: 'state' })
	mut example := Example{ spec: ExampleSpec{ cursor_path: 'a' } }
	args := FormatPromptArgs{ provider: PredictionProvider{ kind: .teacher } }
	host := Host{
		retrieve_context:      retrieve_fixture
		start_step:            start_fixture
		set_substatus:         status_fixture
		resolve_cursor_region: ranges_fixture
		get_prompt:            template_fixture
	}
	progress := ExampleProgress{}
	run_format_prompt(mut example, &args, state.clone(), &progress, AsyncApp{}, &host) or { panic(err) }
	assert state.strong_count() == 1
	assert example.has_prompt && example.prompt.input.contains('a<|user_cursor|>bc')
}
