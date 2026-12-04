// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module emmetext

import sync.arc

fn make_editor(text string) Editor {
	length := text.len
	return Editor{
		snapshot: Snapshot{text: text}
		project: Project{
			available: true
			server_names: ['emmet-language-server'.to_owned()]
			buffers: [BufferContext{
				buffer: arc.new(BufferIdentity{id: 1})
				range: Range{end: length}
				language: 'HTML'.to_owned()
				server_id: 7
				adapter_available: true
				language_id: 'html'.to_owned()
			}]
			adapters: [LanguageAdapter{name: 'HTML'.to_owned(), language_id: 'html'.to_owned()}]
		}
	}
}

fn test_filters_markers_escaping_and_unicode_whitespace() {
	input := '  ul>li* |t |c |bem  '.to_owned()
	parsed := parse_abbreviation(&input) or { panic('expected parsed abbreviation') }
	assert parsed.text == 'ul>li*'
	assert parsed.filters.trim && parsed.filters.comment && parsed.filters.bem
	empty := ' |t |c '.to_owned()
	assert parse_abbreviation(&empty) == none
	text := '1. one \$x\n  • two\\x  \n'.to_owned()
	indent := '  '.to_owned()
	lines := selection_lines(&text, &indent, true) or { panic('lines missing') }
	assert lines == ['one \\\$x', 'two\\\\x', '']
	nbsp := '\u00a0# title\u3000'.to_owned()
	assert trim_list_marker(&nbsp) == 'title'
	assert input == '  ul>li* |t |c |bem  '
}

fn test_ancestor_and_partial_tag_range_expansion() {
	snapshot := Snapshot{
		text: '<div>x</div>'.to_owned()
		nodes: [
			SyntaxNode{kind: 'start_tag'.to_owned(), range: Range{end: 5}},
			SyntaxNode{kind: 'end_tag'.to_owned(), range: Range{start: 6, end: 12}},
			SyntaxNode{kind: 'element'.to_owned(), range: Range{end: 12}},
		]
	}
	assert enclosing_element_range(2, &snapshot) == ?Range(Range{end: 12})
	assert element_range_for_partial_tag(2, &snapshot) == ?Range(Range{end: 12})
	assert element_range_for_partial_tag(5, &snapshot) == none
	assert expand_over_partial_tags(Range{start: 2, end: 7}, &snapshot) == Range{end: 12}
}

fn test_wrap_falls_back_to_line_trims_and_positions_input() {
	mut editor := make_editor('  one  \n  two '.to_owned())
	editor.selections = [Range{start: 3, end: 3}, Range{start: 3, end: 5}]
	app := App{history: ['div'.to_owned()]}
	apply_related_actions(mut editor)
	assert editor.action_registered
	wrap_with_abbreviation(mut editor, &app)
	assert editor.selections == [Range{start: 2, end: 5}]
	state := editor.inline_input or { panic('input missing') }
	assert state.position == 2
	assert state.history == ['div']
	assert state.confirm_ranges == state.preview_ranges
	assert app.history == ['div']
}

fn test_target_filters_stylesheets_and_missing_adapters() {
	mut editor := make_editor('  abc\n  def'.to_owned())
	target := build_wrap_target(&editor, Range{start: 2, end: 11}, WrapFilters{}, &editor.snapshot) or { panic('target missing') }
	assert target.base_indent == '  ' && target.indent == '    '
	assert (target.text or { []string{} }) == ['abc', 'def']
	assert target.server_id == 7 && target.buffer.get().id == 1
	project := Project{adapters: [LanguageAdapter{name: 'CSS'.to_owned(), language_id: 'css'.to_owned()}]}
	language := Language{name: 'CSS'.to_owned()}
	assert !language_supports_wrap(&language, &project)
	editor.project = Project{}
	assert build_wrap_target(&editor, Range{}, WrapFilters{}, &editor.snapshot) == none
}

fn test_confirm_joins_errors_and_success_and_retains_buffer_ownership() {
	mut editor := make_editor('one two'.to_owned())
	editor.inline_input = InlineInput{}
	mut app := App{}
	ranges := [Range{end: 3}, Range{start: 4, end: 7}]
	task := wrap_targets_in_expanded_abbreviation(mut editor, &ranges, 'b'.to_owned()) or { panic('task missing') }
	assert task.requests.len == 2
	assert task.requests[0].buffer.strong_count() == 3
	task.complete(mut editor, mut app, [
		ExpansionResult{expansion: '<b>one</b>'.to_owned()},
		ExpansionResult{error: 'server failed'.to_owned()},
	])
	assert editor.snapshot.text == '<b>one</b> two'
	assert app.history == ['b']
	assert editor.logs == ['server failed']
	assert editor.transaction_count == 1 && editor.autoscroll_fit
	assert editor.confirm_task_detached
	assert editor.project.buffers[0].buffer.strong_count() == 1
}

fn test_confirm_failure_keeps_input_and_reports_first_error() {
	mut editor := make_editor('one'.to_owned())
	editor.inline_input = InlineInput{}
	mut app := App{}
	ranges := [Range{end: 3}]
	task := wrap_targets_in_expanded_abbreviation(mut editor, &ranges, 'bad'.to_owned()) or { panic('task missing') }
	task.complete(mut editor, mut app, [ExpansionResult{error: 'root cause'.to_owned()}])
	preview := editor.preview or { panic('preview missing') }
	assert preview.kind == .error && preview.message == 'root cause'
	assert editor.inline_input != none && app.history.len == 0
	assert editor.snapshot.text == 'one'
	assert editor.project.buffers[0].buffer.strong_count() == 1
}

fn parse_example_snippet(text &string) ?Snippet {
	if *text == '<b>\$0</b>' { return Snippet{text: '<b></b>'.to_owned(), tabstops: [Range{start: 3, end: 3}]} }
	return none
}

fn test_single_snippet_uses_snippet_path_and_preview_debounce() {
	mut editor := make_editor('one'.to_owned())
	editor.parse_snippet = parse_example_snippet
	editor.inline_input = InlineInput{has_confirm_task: false}
	mut app := App{}
	ranges := [Range{end: 3}]
	task := update_expansion_preview(mut editor, &ranges, 'b'.to_owned(), 1000) or { panic('preview task missing') }
	assert !task.ready(1149) && task.ready(1150)
	assert task.request.base_indent == ''
	task.complete(mut editor, ExpansionResult{expansion: '<b>\$0</b>'.to_owned()}, 1150)
	preview := editor.preview or { panic('preview missing') }
	assert preview.kind == .text && preview.message == '<b></b>'
	assert editor.project.buffers[0].buffer.strong_count() == 1
	confirm := wrap_targets_in_expanded_abbreviation(mut editor, &ranges, 'b'.to_owned()) or { panic('confirm missing') }
	confirm.complete(mut editor, mut app, [ExpansionResult{expansion: '<b>\$0</b>'.to_owned()}])
	assert editor.snippet_inserted && editor.snapshot.text == '<b></b>'
	assert editor.inserted_tabstops == [Range{start: 3, end: 3}]
	assert editor.transaction_count == 0 && !editor.autoscroll_fit
	assert !editor.confirm_task_detached
}

fn test_history_deduplicates_limits_and_empty_preview_clears() {
	mut app := App{}
	for index in 0 .. 25 { remember_abbreviation(index.str(), mut app) }
	assert app.history.len == 20 && app.history[0] == '24'
	remember_abbreviation('20'.to_owned(), mut app)
	assert app.history.len == 20 && app.history[0] == '20'
	mut editor := make_editor('a'.to_owned())
	editor.preview = Preview{kind: .error, message: 'old'.to_owned()}
	ranges := [Range{end: 1}]
	assert update_expansion_preview(mut editor, &ranges, ' '.to_owned(), 0) == none
	assert editor.preview == none
}

