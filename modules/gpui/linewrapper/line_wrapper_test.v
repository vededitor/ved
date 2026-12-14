// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. and contributors.
// vtest vflags: -ownership -W -gc none
module linewrapper

import sync.arc

fn unit_width(_ int, _ f32, _ rune) f32 { return 1 }

fn fixture_breaks(text &string) []int {
	mut result := [0]
	for item in char_indices(text) {
		if item.character == ` ` || item.character == `\n` { result << item.index + item.byte_len }
	}
	if result.last() != text.len { result << text.len }
	return result
}

fn fixture_graphemes(text &string) []int {
	mut result := []int{}
	for item in char_indices(text) { if item.character != 0x301 { result << item.index } }
	return result
}

fn build_wrapper() LineWrapper {
	return new(0, 1, arc.new(TextSystem{ layout_width: unit_width, line_breaks: fixture_breaks, grapheme_indices: fixture_graphemes }), char_width_cache_default())
}

fn test_wrap_indents_and_unicode_graphemes() {
	mut wrapper := build_wrapper()
	text := 'xéy'
	fragments := [text_fragment(&text)]
	assert wrapper.wrap_line(&fragments, 1, IndentAdjustment{ kind: .no_indent }) == [
		boundary_new(1, 0),
		boundary_new(4, 0),
	]
	indented := '  xéyzéq'
	indented_fragments := [text_fragment(&indented)]
	assert wrapper.wrap_line(&indented_fragments, 5, IndentAdjustment{}) == [
		boundary_new(6, 2),
		boundary_new(8, 2),
	]
	assert wrapper.wrap_line(&indented_fragments, 5, IndentAdjustment{ kind: .extra_columns, extra: 1 }) == [
		boundary_new(6, 3),
		boundary_new(8, 3),
		boundary_new(11, 3),
	]
}

fn test_extra_indent_carry_guard_and_whitespace() {
	mut wrapper := build_wrapper()
	text := 'a abcdefghi'
	fragments := [text_fragment(&text)]
	assert wrapper.wrap_line(&fragments, 10, IndentAdjustment{ kind: .extra_columns, extra: 1 }) == [boundary_new(2, 1)]
	assert wrapper.wrap_line(&fragments, 10, IndentAdjustment{ kind: .extra_columns, extra: 2 }) == [boundary_new(2, 0)]
	spaces := '                    '
	space_fragments := [text_fragment(&spaces)]
	assert wrapper.wrap_line(&space_fragments, 10, IndentAdjustment{ kind: .extra_columns, extra: 8 }) == [boundary_new(10, 0)]
}

fn test_inline_element_preserves_grapheme_boundaries() {
	mut wrapper := build_wrapper()
	before := 'xé'
	after := 'éyz'
	fragments := [text_fragment(&before), element_fragment(4, 3), text_fragment(&after)]
	assert wrapper.wrap_line(&fragments, 2, IndentAdjustment{ kind: .no_indent }) == [
		boundary_new(1, 0),
		boundary_new(4, 0),
		boundary_new(7, 0),
		boundary_new(10, 0),
	]
}

fn test_truncation_middle_preserves_run_lengths() {
	mut wrapper := build_wrapper()
	runs := [TextRun{ len: 4, style: 1 }, TextRun{ len: 4, style: 2 }, TextRun{ len: 2, style: 3 }]
	affix := '…'
	result := wrapper.truncate_line('abcdefghij'.to_owned(), 7, &affix, &runs, .middle)
	assert result.text == 'abcd…ij'
	assert result.changed
	mut length := 0
	for run in result.runs() { length += run.len }
	assert length == result.text.len
	tiny := wrapper.truncate_line('abcdefghij'.to_owned(), 0, &affix, &runs, .middle)
	assert tiny.text == '…'
	assert (*tiny.runs())[0].len == 3
}

fn test_no_truncation_borrows_runs() {
	mut wrapper := build_wrapper()
	runs := [TextRun{ len: 5 }]
	affix := '…'
	result := wrapper.truncate_line('hello'.to_owned(), 20, &affix, &runs, .end)
	assert result.text == 'hello'
	assert !result.changed
	assert result.borrowed_runs == &runs
	assert result.owned_runs.len == 0
}

fn test_multiline_truncation_newlines_and_budget() {
	mut wrapper := build_wrapper()
	text := 'hello\nworld foo bar baz'
	runs := [TextRun{ len: text.len }]
	affix := '…'
	result := wrapper.truncate_wrapped_line(text.clone(), 7, 2, &affix, &runs, .end)
	assert result.text == 'hello\nworld…'
	assert (*result.runs())[0].len == result.text.len
	trailing := 'hello\nworld\n'
	trailing_runs := [TextRun{ len: trailing.len }]
	unchanged := wrapper.truncate_wrapped_line(trailing.clone(), 7, 2, &affix, &trailing_runs, .end)
	assert unchanged.text == trailing
	assert !unchanged.changed
}

fn test_truncation_direction_and_run_splices() {
	mut wrapper := build_wrapper()
	affix := '…'
	runs := [TextRun{ len: 3, style: 1 }, TextRun{ len: 3, style: 2 }, TextRun{ len: 4, style: 3 }]
	end := wrapper.truncate_line('abcdefghij'.to_owned(), 6, &affix, &runs, .end)
	assert end.text == 'abcd…'
	assert *end.runs() == [TextRun{ len: 3, style: 1 }, TextRun{ len: 4, style: 2 }]
	start := wrapper.truncate_line('abcdefghij'.to_owned(), 6, &affix, &runs, .start)
	assert start.text == '…ghij'
	assert *start.runs() == [TextRun{ len: 3, style: 2 }, TextRun{ len: 4, style: 3 }]
}

fn test_width_cache_and_consuming_cache_return() {
	mut wrapper := build_wrapper()
	assert wrapper.width_for_char(`a`) == 1
	assert wrapper.width_for_char(`é`) == 1
	assert wrapper.char_widths.ascii_present[97]
	cache := wrapper.into_char_widths()
	assert cache.other[`é`] == 1
}
