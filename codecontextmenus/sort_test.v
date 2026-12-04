// SPDX-License-Identifier: GPL-3.0-or-later
module codecontextmenus

import math

fn sort_test_completion(text string, kind int) Completion {
	return Completion{ filter_text: text.clone(), sort_label: text, kind: kind, source_kind: .lsp }
}

fn sort_test_match(id u64, text string, score f64, positions []int) StringMatch {
	return StringMatch{ candidate_id: id, string: text, score: score, positions: positions }
}

fn sorted_ids(values []StringMatch) []u64 {
	defer { drop_owned(values) }
	mut result := []u64{}
	for index in 0 .. values.len { result << values[index].candidate_id }
	return result
}

fn test_completion_sort_exact_snippet_policy_and_filtering() {
	completions := [sort_test_completion('x', 1), sort_test_completion('xyz', 15),
		sort_test_completion('xxx', 1)]
	matches := [sort_test_match(2, 'xxx', 1, [0]), sort_test_match(1, 'xyz', 1, [0]),
		sort_test_match(0, 'x', 1, [0])]
	assert sorted_ids(sort_string_matches(matches.clone(), ['x'.to_owned()], .top, &completions)) == [
		u64(0),
		1,
		2,
	]
	assert sorted_ids(sort_string_matches(matches.clone(), ['x'.to_owned()], .bottom, &completions)) == [
		u64(0),
		2,
		1,
	]
	assert sorted_ids(sort_string_matches(matches.clone(), ['x'.to_owned()], .none, &completions)) == [
		u64(0),
		2,
	]
	assert sorted_ids(sort_string_matches(matches.clone(), ['x'.to_owned()], .inline, &completions)) == [
		u64(0),
		2,
		1,
	]
}

fn test_completion_sort_word_start_tier_and_snippet_exemption() {
	completions := [sort_test_completion('alpha_beta', 1), sort_test_completion('alphabet', 1),
		sort_test_completion('odd', 15)]
	matches := [sort_test_match(1, 'alphabet', 1000, [5]), sort_test_match(0, 'alpha_beta', 1, [6]),
		sort_test_match(2, 'odd', 2000, []int{})]
	assert sorted_ids(sort_string_matches(matches.clone(), ['b'.to_owned()], .inline, &completions)) == [
		u64(2),
		0,
		1,
	]
	assert sorted_ids(sort_string_matches(matches.clone(), []string{}, .inline, &completions)) == [
		u64(2),
		1,
		0,
	]
	// OtherMatch uses score only, preserving source order for equal scores.
	other := [sort_test_match(1, 'alphabet', 1, [5]), sort_test_match(0, 'alphabet', 1, [5])]
	assert sorted_ids(sort_string_matches(other, ['b'.to_owned()], .inline, &completions)) == [
		u64(1),
		0,
	]
}

fn test_completion_sort_positions_case_optional_text_and_stability() {
	completions := [
		Completion{ filter_text: 'Ab', source_kind: .lsp, sort_text: ['z'], sort_label: 'z', kind: 1 },
		Completion{ filter_text: 'ab', source_kind: .lsp, sort_text: ['a'], sort_label: 'a', kind: 1 },
	]
	matches := [sort_test_match(1, 'ab', 1, [0]), sort_test_match(0, 'Ab', 1, [0])]
	assert sorted_ids(sort_string_matches(matches.clone(), ['A'.to_owned()], .inline, &completions)) == [
		u64(0),
		1,
	]
	positions := [sort_test_match(1, 'ab', 1, [0]), sort_test_match(0, 'Ab', 1, []int{})]
	assert sorted_ids(sort_string_matches(positions, []string{}, .inline, &completions)) == [
		u64(0),
		1,
	]
	keys := [
		Completion{ source_kind: .lsp, sort_text: ['a'], sort_kind: 0, sort_label: 'a', kind: 1 },
		Completion{ source_kind: .custom, sort_text: ['ignored'], sort_kind: 99, sort_label: 'z', kind: 1 },
		Completion{ source_kind: .dap, sort_text: [''], sort_kind: 2, sort_label: 'd', kind: 1 },
	]
	equal := [sort_test_match(0, '', 1, []int{}), sort_test_match(2, '', 1, []int{}),
		sort_test_match(1, '', 1, []int{})]
	assert sorted_ids(sort_string_matches(equal, []string{}, .inline, &keys)) == [
		u64(1),
		2,
		0,
	]
	tie := [Completion{ sort_kind: 0, sort_label: 'same', kind: 1 },
		Completion{ sort_kind: 0, sort_label: 'same', kind: 1 }]
	assert sorted_ids(sort_string_matches(matches.clone(), []string{}, .inline, &tie)) == [
		u64(1),
		0,
	]
}

fn test_completion_sort_nan_infinity_and_signed_zero_follow_ordered_float() {
	completions := [sort_test_completion('v', 1), sort_test_completion('v', 1),
		sort_test_completion('v', 1), sort_test_completion('v', 1), sort_test_completion('v', 1)]
	matches := [sort_test_match(0, 'v', -0.0, []int{}), sort_test_match(1, 'v', 0.0, []int{}),
		sort_test_match(2, 'v', -math.inf(1), []int{}), sort_test_match(3, 'v', math.inf(1), []int{}),
		sort_test_match(4, 'v', math.nan(), []int{})]
	assert sorted_ids(sort_string_matches(matches, []string{}, .inline, &completions)) == [
		u64(4),
		3,
		0,
		1,
		2,
	]
}

fn test_completion_split_words_and_unicode_first_lowercase() {
	cases := ['HelloWorld', 'hello_world', '_hello_world_', 'Hello_World', 'helloWOrld', 'helloworld',
		':do_the_thing']
	expected := [['Hello', 'World'], ['hello_', 'world'], ['_', 'hello_', 'world_'],
		['Hello_', 'World'], ['hello', 'WOrld'], ['helloworld'], [':', 'do_', 'the_', 'thing']]
	for index in 0 .. cases.len {
		assert completion_split_words(&cases[index]) == expected[index]
	}
	dotted := 'İstanbul'
	assert sort_first_lowercase(`İ`) == `i`
	assert sort_uppercase(`Ⅰ`) && sort_first_lowercase(`Ⅰ`) == `ⅰ`
	assert sort_alphanumeric(rune(0x345))
	assert sort_first_lowercase(rune(0xa7cb)) == rune(0x264)
	query := 'i'
	assert sort_word_start_matches(&dotted, sort_first_lowercase(`i`))
	empty := ''
	assert completion_split_words(&empty).len == 0
	// Empty query is present and makes an empty filter exact; absent query does not.
	completions := [Completion{ filter_text: '', sort_label: 'z', kind: 1 },
		Completion{ filter_text: 'other', sort_label: 'a', kind: 1 }]
	matches := [sort_test_match(1, '', 0, []int{}), sort_test_match(0, '', 0, []int{})]
	assert sorted_ids(sort_string_matches(matches.clone(), [query[..0]], .inline, &completions)) == [
		u64(0),
		1,
	]
	assert sorted_ids(sort_string_matches(matches, []string{}, .inline, &completions)) == [
		u64(1),
		0,
	]
}

fn test_sort_unicode_tables_match_every_pinned_rust_codepoint() {
	mut digest := u32(2166136261)
	mut uppercase := 0
	mut alphanumeric := 0
	for value in 0 .. 0x110000 {
		upper := sort_uppercase(rune(value))
		alpha := sort_alphanumeric(rune(value))
		if upper { uppercase++ }
		if alpha { alphanumeric++ }
		flags := u32(if upper { 1 } else { 0 }) | (u32(if alpha { 1 } else { 0 }) << 1)
		digest = (digest ^ flags) * u32(16777619)
		lower := u32(sort_first_lowercase(rune(value)))
		for shift in [0, 8, 16, 24] {
			digest = (digest ^ ((lower >> shift) & 0xff)) * u32(16777619)
		}
	}
	assert uppercase == 2026 && alphanumeric == 161939
	assert digest == u32(1385746680)
}

fn test_snippet_sorting_only_treats_lsp_snippet_kind_as_snippet() {
	completions := [
		Completion{ source_kind: .custom, kind: 15, filter_text: 'x', sort_label: 'x' },
		Completion{ source_kind: .dap, kind: 15, filter_text: 'x', sort_label: 'x' },
		Completion{ source_kind: .lsp, kind: 15, filter_text: 'x', sort_label: 'x' },
	]
	assert !completions[0].is_snippet_kind() && !completions[1].is_snippet_kind() && completions[2].is_snippet_kind()
	matches := [sort_test_match(0, 'x', 1, [0]), sort_test_match(1, 'x', 1, [0]),
		sort_test_match(2, 'x', 1, [0])]
	assert sorted_ids(sort_string_matches(matches, ['x'.to_owned()], .none, &completions)) == [
		u64(0),
		1,
	]
}
