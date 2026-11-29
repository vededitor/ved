// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

fn test_indent_delta_kind_changes_and_tab_stop_boundaries() {
	assert IndentSize.spaces(0).with_delta(.greater, IndentSize.tab()) == IndentSize.tab()
	assert IndentSize.spaces(3).with_delta(.greater, IndentSize.tab()) == IndentSize.spaces(3)
	assert IndentSize.spaces(3).with_delta(.less, IndentSize.spaces(4)) == IndentSize.spaces(3)
	assert IndentSize.spaces(3).with_delta(.less, IndentSize.spaces(2)) == IndentSize.spaces(1)
	assert IndentSize.tab().with_delta(.less, IndentSize.spaces(1)) == IndentSize.tab()
	assert IndentSize.spaces(3).with_delta(.equal, IndentSize.spaces(8)) == IndentSize.spaces(3)
	assert IndentSize.spaces(0).outdent_len(4) == 0
	assert IndentSize.spaces(3).outdent_len(4) == 3
	assert IndentSize.spaces(8).outdent_len(4) == 4
	assert IndentSize.tab().outdent_len(8) == 1
	assert IndentSize{len: 3, kind: .tab}.len_with_expanded_tabs(8) == 24
	assert IndentSize{len: 0xffffffff, kind: .tab}.len_with_expanded_tabs(0xffffffff)
		== u64(18446744065119617025)
	assert IndentSize.spaces(3).chars() == [rune(32), rune(32), rune(32)]
	assert IndentSize.tab().chars() == [rune(9)]
}

fn test_contiguous_row_ranges_preserve_input_order_duplicates_and_limits() {
	values := [u32(2), 3, 4, 4, 1, 8, 9]
	assert contiguous_ranges(&values, 2) == [
		RowRange{start: 2, end: 4},
		RowRange{start: 4, end: 5},
		RowRange{start: 4, end: 5},
		RowRange{start: 1, end: 2},
		RowRange{start: 8, end: 10},
	]
	assert contiguous_ranges(&[u32(4), 5], 0) == [
		RowRange{start: 4, end: 5},
		RowRange{start: 5, end: 6},
	]
	empty := []u32{}
	assert contiguous_ranges(&empty, 10).len == 0
}

fn test_trailing_whitespace_spans_chunks_and_uses_utf8_byte_offsets() {
	chunks := ['α ', '\t', '\nβ  ', '\n', 'tail\t ']
	assert trailing_whitespace_ranges(&chunks, none) == [
		OffsetRange{start: 2, end: 4},
		OffsetRange{start: 7, end: 9},
		OffsetRange{start: 14, end: 16},
	]
	selected := [RowRange{start: 2, end: 3}, RowRange{start: 0, end: 1}, RowRange{start: 0, end: 1}]
	assert trailing_whitespace_ranges(&chunks, &selected) == [
		OffsetRange{start: 2, end: 4},
		OffsetRange{start: 14, end: 16},
	]
	no_rows := []RowRange{}
	assert trailing_whitespace_ranges(&chunks, &no_rows).len == 0
}

fn test_trailing_whitespace_does_not_trim_carriage_return_or_nbsp() {
	chunks := ['a  \r', '\nx\t', ' ']
	assert trailing_whitespace_ranges(&chunks, none) == [OffsetRange{start: 6, end: 8}]
	non_ascii := ['x \u00a0', '\n\u00a0 ']
	assert trailing_whitespace_ranges(&non_ascii, none) == [OffsetRange{start: 7, end: 8}]
	empty_parts := ['', '   ', '']
	assert trailing_whitespace_ranges(&empty_parts, none) == [OffsetRange{start: 0, end: 3}]
	no_parts := []string{}
	assert trailing_whitespace_ranges(&no_parts, none).len == 0
}

fn helper_scoped_classifier() CharClassifier {
	return CharClassifier.new(LanguageScope{
		language: language(LanguageData{
			name: 'helpers'
			word_characters: [rune(45), rune(9)]
			completion_word_characters: [rune(46)]
			linked_word_characters: [rune(58)]
		})
	})
}

fn test_char_classifier_context_precedence_and_unicode_properties() {
	classifier := helper_scoped_classifier()
	assert classifier.kind(rune(45)) == .word
	assert classifier.kind(rune(9)) == .word
	assert classifier.kind(rune(46)) == .punctuation
	completion := classifier.clone().scope_context(CharScopeContext.completion)
	assert completion.kind(rune(46)) == .word
	assert completion.kind(rune(45)) == .punctuation
	linked := classifier.clone().scope_context(CharScopeContext.linked_edit)
	assert linked.kind(rune(58)) == .word
	assert linked.kind(rune(46)) == .punctuation
	plain := CharClassifier.new(none)
	assert plain.is_word(rune(0x0345))
	assert plain.is_word(rune(0x00b2))
	assert plain.is_word(rune(95))
	assert plain.is_punctuation(rune(0x0301))
	assert plain.is_punctuation(rune(0x200b))
	assert plain.is_whitespace(rune(0x2029))
	ignore := plain.clone().ignore_punctuation(true)
	assert ignore.kind(rune(45)) == .word
	assert ignore.kind(rune(9)) == .whitespace
	assert !rust_is_whitespace(rune(0xfeff))
}

__global helper_classifier_release_count int

fn helper_classifier_release(id u64) {
	assert id == 817
	helper_classifier_release_count++
}

fn helper_check_classifier_owner_scope() {
	classifier := CharClassifier.new(LanguageScope{
		language: language(LanguageData{
			resource: shared_resource(817, helper_classifier_release)
			name: 'retained language'
			word_characters: [rune(45)]
		})
	})
	copy := classifier.clone().scope_context(none)
	assert classifier.kind(rune(45)) == .word
	assert copy.kind(rune(45)) == .word
	assert helper_classifier_release_count == 0
}

fn test_classifier_clone_retains_language_until_final_scope_exit() {
	helper_classifier_release_count = 0
	helper_check_classifier_owner_scope()
	assert helper_classifier_release_count == 1
}

fn test_rust_unicode_classification_matches_all_scalar_slots() {
	// Golden counts and digest come from independently evaluating Rust's compressed
	// skip-list and cascading tables, not from V's binary-search implementation.
	mut digest := u32(2166136261)
	mut alphanumeric_count := 0
	mut whitespace_count := 0
	for value in 0 .. 0x110000 {
		alpha := rust_is_alphanumeric(rune(value))
		space := rust_is_whitespace(rune(value))
		alphanumeric_count += int(alpha)
		whitespace_count += int(space)
		flags := u32(alpha) | (u32(space) << 1)
		digest = (digest ^ flags) * u32(16777619)
	}
	assert alphanumeric_count == 161939
	assert whitespace_count == 25
	assert digest == u32(3526324194)
}

fn test_rust_lowercase_matches_all_valid_scalars_and_expansion() {
	assert rust_lowercase(rune(0x0130)) == 'i\u0307'
	assert rust_lowercase(rune(0x1e9e)) == 'ß'
	assert rust_lowercase(rune(0x03a3)) == 'σ'
	assert rust_lowercase(rune(0x10400)) == '\U00010428'
	// Hash UTF-8 output plus an impossible UTF-8 byte delimiter for each scalar.
	// The reference hash comes from Rust's two-level delta/expansion tables.
	mut digest := u32(2166136261)
	for value in 0 .. 0x110000 {
		if value >= 0xd800 && value <= 0xdfff {
			continue
		}
		lower := rust_lowercase(rune(value))
		for byte in lower {
			digest = (digest ^ u32(byte)) * u32(16777619)
		}
		digest = (digest ^ u32(255)) * u32(16777619)
	}
	assert digest == u32(1114695796)
}
