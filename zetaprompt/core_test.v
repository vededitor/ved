// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module zetaprompt

import sync.arc

fn core_input(text string, cursor int) Zeta2PromptInput {
	range := ByteRange{0, text.len}
	return Zeta2PromptInput{ cursor_path: shared_text('src/main.v'), cursor_excerpt: shared_text(text), cursor_offset_in_excerpt: cursor, excerpt_start_row: u32(0), excerpt_ranges: ExcerptRanges{ editable_150: range, editable_180: range, editable_350: range, editable_150_context_350: range, editable_180_context_350: range, editable_350_context_150: range } }
}

fn test_shared_inputs_clone_the_arc_without_copying_payload() {
	input := core_input('alpha\n', 2)
	copy := input.clone()
	assert input.cursor_excerpt.value.strong_count() == 2
	assert arc.ptr_eq(&input.cursor_excerpt.value, &copy.cursor_excerpt.value)
	assert *input.cursor_excerpt.get() == 'alpha\n'
	assert *copy.cursor_excerpt.get() == 'alpha\n'
}

fn test_token_clamping_preserves_utf8_and_whole_lines() {
	text := 'éé\nnext\n'
	assert *clamp_text_to_token_count(&text, 1) == 'éé\n'
	assert *clamp_text_to_token_count(&text, 0) == ''
	assert *clamp_text_to_token_count(&text, 3) == text
	assert estimate_tokens(8) == 2
	assert apply_prompt_budget_margin(101) == 90
}

fn test_format_exact_match_and_ambiguous_substrings() {
	exact := 'v0318seedmultiregions'
	assert parse_format(&exact)! == .v0318_seed_multi_regions
	ambiguous := 'seed'
	if _ := parse_format(&ambiguous) {
		assert false
	} else {
		assert err.msg().contains('matched more than one')
	}
	missing := 'not-a-format'
	if _ := parse_format(&missing) {
		assert false
	} else {
		assert err.msg().contains('did not match any')
	}
	alias := 'Zeta2.1'
	assert deserialize_format(&alias)! == .v0318_seed_multi_regions
	dotted := 'SİNGLE'
	if _ := parse_format(&dotted) {
		assert false
	} else {
		assert err.msg().contains('did not match any')
	}
	assert all_formats().len == 19
}

fn test_line_tokens_do_not_match_comment_substrings() {
	comment := core_input('// ======= is a separator\n', 0)
	assert !prompt_input_contains_special_tokens(&comment, .v0131_git_merge_markers_prefix)
	actual := core_input('=======\n', 0)
	assert prompt_input_contains_special_tokens(&actual, .v0131_git_merge_markers_prefix)
	cursor := core_input('text<|user_cursor|>inside', 4)
	assert prompt_input_contains_special_tokens(&cursor, .v0113_ordered)
}

fn test_seed_and_legacy_prompt_rendering() {
	input := core_input('abc\n', 1)
	adapters := Adapters{}
	seed := format_zeta_prompt(&input, .v0211_seed_coder, &adapters)!
	assert (seed.value or { panic('missing prompt') }) == '<[fim-suffix]>\n<[fim-prefix]><filename>src/main.v\n<<<<<<< CURRENT\na<|user_cursor|>bc\n=======\n<[fim-middle]>'
	legacy := format_zeta_prompt(&input, .v0131_git_merge_markers_prefix, &adapters)!
	assert (legacy.value or { panic('missing prompt') }) == '<|file_sep|>src/main.v\n<|fim_prefix|><<<<<<< CURRENT\na<|user_cursor|>bc\n=======\n<|fim_suffix|>\n<|fim_middle|>'
	middle := format_zeta_prompt(&input, .v0112_middle_at_end, &adapters)!
	assert (middle.value or { panic('missing prompt') }).contains('<|fim_middle|>current\na<|user_cursor|>bc\n<|fim_middle|>updated\n')
	small := format_prompt_with_budget_for_format(&input, .v0211_seed_coder, 1, &adapters)!
	assert small.value == none
}

fn test_prefill_clips_utf8_and_consumes_newline_runs() {
	text := 'a\n\n\nbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
	assert v0211_get_prefill(&text, ByteRange{0, text.len}) == 'a\n\n\n'
	unicode := 'ééééé'
	assert v0211_get_prefill(&unicode, ByteRange{0, unicode.len}) == ''
}

fn test_related_context_order_and_contiguous_rows() {
	files := [RelatedFile{
		path:     shared_text('a.v')
		max_row:  3
		excerpts: [
			RelatedExcerpt{ row_range: RowRange{0, 1}, text: shared_text('a\n'), order: 0 },
			RelatedExcerpt{ row_range: RowRange{1, 3}, text: shared_text('b\nc\n'), order: 1 },
		]
	}]
	prefix := 'F:'
	suffix := ''
	assert format_related_files_within_budget(&files, &prefix, &suffix, 100) == 'F:a.v\na\nb\nc\n'
	mut out := TextBuffer{}
	ranges := write_related_files(mut out, &files)
	assert ranges == [ByteRange{0, out.text.len}]
	assert !out.text.contains('...')
	// A high-priority oversized excerpt stops ordinary context selection.
	prioritized := [RelatedFile{
		path:     shared_text('a')
		max_row:  2
		excerpts: [
			RelatedExcerpt{ row_range: RowRange{0, 1}, text: shared_text('very-long-content\n'), order: 0 },
			RelatedExcerpt{ row_range: RowRange{1, 2}, text: shared_text('x'), order: 1 },
		]
	}]
	assert format_related_files_within_budget(&prioritized, &prefix, &suffix, 3) == ''
}

fn test_history_keeps_newest_six_but_renders_oldest_first() {
	mut events := []arc.Arc[Event]{}
	for i in 0 .. 8 {
		events << arc.new(Event{ path: shared_text('new.v'), old_path: shared_text('old.v'), diff: 'event ${i}\n', predicted: i == 7 })
	}
	name := 'history'
	marker := 'F:'
	history := format_edit_history_within_budget(&events, &marker, &name, 1000, 6)
	assert !history.contains('event 0') && !history.contains('event 1')
	assert (history.index('event 2') or { panic('event 2') }) < (history.index('event 7') or { panic('event 7') })
	assert history.contains('// User accepted prediction:\n--- a/old.v\n+++ b/new.v\nevent 7\n')
	assert format_edit_history_within_budget(&events, &marker, &name, 1, 6) == ''
}

fn test_diagnostics_prioritize_distance_and_obey_limit() {
	mut diagnostics := []ActiveBufferDiagnostic{}
	for i in 0 .. 15 {
		diagnostics << ActiveBufferDiagnostic{ message: 'issue ${i}', snippet: 'x\n', snippet_buffer_row_range: RowRange{u32(i), u32(i + 1)} }
	}
	rendered := format_active_buffer_diagnostics_with_budget(&diagnostics, u32(14), 1000)
	assert rendered.contains('*issue 14*')
	assert !rendered.contains('*issue 0*')
	assert rendered.count('```') == 20
	assert format_active_buffer_diagnostics_with_budget(&diagnostics, none, 1) == ''
}

fn test_zeta3_byte_columns_floor_to_utf8_boundary() {
	excerpt := RelatedExcerpt{ row_range: RowRange{3, 5}, text: shared_text('éx\nline\n'), context_source: .current_file }
	assert (offset_for_position_in_excerpt(&excerpt, FilePosition{3, 1}) or { panic('position') }) == 0
	assert (offset_for_position_in_excerpt(&excerpt, FilePosition{3, 2}) or { panic('position') }) == 2
	assert (offset_for_position_in_excerpt(&excerpt, FilePosition{4, 99}) or { panic('position') }) == 8
	assert offset_for_position_in_excerpt(&excerpt, FilePosition{2, 0}) == none
	assert offset_for_position_in_excerpt(&excerpt, FilePosition{7, 0}) == none
}

fn test_resolved_views_borrow_and_cursor_output_is_rebased() {
	text := 'prefix\nold\nsuffix\n'
	input := Zeta2PromptInput{ cursor_path: shared_text('file.v'), cursor_excerpt: shared_text(text.clone()), cursor_offset_in_excerpt: 8, excerpt_ranges: ExcerptRanges{ editable_350: ByteRange{7, 11}, editable_350_context_150: ByteRange{7, 18} } }
	adapters := Adapters{}
	region := resolve_cursor_region(&input, .v0131_git_merge_markers_prefix, &adapters)!
	assert *region.context == 'old\nsuffix\n'
	assert region.editable_range == ByteRange{0, 4}
	output := 'né<|user_cursor|>w\n>>>>>>> UPDATED\n'
	parsed := parse_zeta2_model_output(&output, .v0131_git_merge_markers_prefix, &input, &adapters)!
	assert parsed.range_in_excerpt == ByteRange{7, 11}
	assert parsed.new_editable_region == 'néw\n'
	position := cursor_position_from_parsed_output(&input, &parsed) or { panic('cursor') }
	assert position.row == 1 && position.column == 3 && position.offset == 10
}

fn test_legacy_zeta1_round_trip_and_absent_markers() {
	input := core_input('abc\n', 1)
	prompt := format_zeta1_from_input(&input, ByteRange{0, 4}, ByteRange{0, 4})
	assert prompt.contains('<|start_of_file|>\n<|editable_region_start|>\na<|user_cursor_is_here|>bc\n')
	response := '<|editable_region_start|>\nnew<|user_cursor_is_here|>text\n<|editable_region_end|>'
	assert (clean_zeta1_model_output(&response) or { panic('output') }) == 'new<|user_cursor|>text'
	plain := 'plain output'
	assert (clean_zeta1_model_output(&plain) or { panic('output') }) == plain
}

fn expired_shared_text() arc.Weak[string] {
	value := shared_text('temporary')
	return value.value.downgrade()
}

fn retained_shared_text() SharedText {
	value := shared_text('retained')
	return value.clone()
}

fn test_shared_text_drop_releases_last_owner_and_clone_retains_payload() {
	weak := expired_shared_text()
	assert weak.upgrade() == none
	retained := retained_shared_text()
	assert *retained.get() == 'retained'
	assert retained.value.strong_count() == 1
}

fn test_path_components_preserve_root_and_native_lexical_equality() {
	left := 'src//./file.v/'
	right := 'src/file.v'
	assert paths_equal(&left, &right)
	absolute := '/src/file.v'
	mut out := TextBuffer{}
	write_path_as_unix_str(mut out, &absolute)
	assert out.text == '///src/file.v'
}
