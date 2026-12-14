// vtest vflags: -ownership
module projectsearchquery

import sync.arc

fn released_regex_weak_reference() arc.Weak[NativeRegex] {
	pattern := '(?<capture>value)'
	compiled := compile_regex(&pattern, true) or { panic(err) }
	weak := compiled.downgrade()
	{
		cloned := compiled.clone()
		assert cloned.strong_count() == 2
		assert cloned.get().names.len == 1
	}
	assert compiled.strong_count() == 1
	return weak
}

fn test_native_regex_drop_releases_descendants_and_weak_expires() {
	pattern := '(value)'
	mut error_code := 0
	mut error_offset := uint(0)
	code := unsafe { C.pcre2_compile_8(pattern.str, uint(pattern.len), 0, &error_code, &error_offset, nil) }
	assert code != unsafe { nil }
	mut native := NativeCode{handle: code}
	native.drop()
	assert native.handle == unsafe { nil }
	native.drop()
	weak := released_regex_weak_reference()
	assert weak.upgrade() == none
}

fn test_text_case_whole_word_and_unicode_fallback() {
	query_case_1 := text('cat'.to_owned(), QueryOptions{ whole_word: true, case_sensitive: false }) or { panic(err) }
	content := 'Cat scatter cat_cat cat!'
	assert query_case_1.search_str(&content) == [ByteRange{0, 3}, ByteRange{20, 23}]
	unicode_query := text('Étage'.to_owned(), QueryOptions{}) or { panic(err) }
	unicode_text := 'étage ÉTAGE'
	assert unicode_query.is_regex()
	assert unicode_query.search_str(&unicode_text) == [ByteRange{0, 6}, ByteRange{7, 13}]
	assert !unicode_query.replacement_requires_context()
}

fn test_case_modifiers_and_line_ending_normalization() {
	pattern := r'a\cB\C\\c'
	override := case_sensitive_from_pattern(&pattern) or { panic('no override') }
	assert override.case_sensitive
	assert override.pattern == r'aB\\c'
	plain := r'\\c'
	assert case_sensitive_from_pattern(&plain) == none
	query_case_2 := text('one\r\ntwo\rthree'.to_owned(), QueryOptions{ case_sensitive: true }) or { panic(err) }
	assert *query_case_2.as_str() == 'one\ntwo\nthree'
	content := 'one\ntwo\nthree'
	assert query_case_2.search_str(&content) == [ByteRange{0, 13}]
}

fn first_replacement(pattern string, replacement string, line &string) ?string {
	query_case_3 := regex(pattern, QueryOptions{ case_sensitive: true }) or { panic(err) }
	replaced := query_case_3.with_replacement(replacement)
	hits := replaced.search_str(line)
	if hits.len == 0 { return none }
	return replaced.replacement_for(line, hits[0])
}

fn test_non_ascii_capture_delimiters_and_lookbehind_context() {
	line := '2e étage'
	for template in [r'$1ème', r'${1}ème'] {
		assert first_replacement(r'(\d+)e', template.clone(), &line) or { panic('missing') } == '2ème'
	}
	assert first_replacement(r'(?<number>\d+)e', r'$numberème', &line) or { panic('missing') } == '2ème'
	query_case_4 := regex(r'(?<!x)(\d+)e', QueryOptions{ case_sensitive: true }) or { panic(err) }
	replaced := query_case_4.with_replacement(r'$1ème')
	fallback_line := 'x2e'
	assert replaced.replacement_for(&fallback_line, ByteRange{1, 3}) or { panic('missing') } == '2ème'
}

fn test_numeric_unicode_and_literal_capture_syntax() {
	patterns := [r'(?<2>a)b', r'(?<02>a)(b)', r'(a)', r'(a)', r'(a)', r'(?<1ème>a)(b)', r'(?<aé>x)?(y)',
		r'(?<数>\d+)', r'old_(\w+)', r'old_(\w+)']
	replacements := [r'${2}', r'${02}', r'${x:-default}', r'${${${', r'$$1ème', r'$1ème', r'[$aé]',
		r'$数', r'$1_old', r'${1}_old']
	inputs := ['ab', 'ab', 'a', 'a', 'a', 'ab', 'y', '12', 'old_name', 'old_name']
	expected := ['a', 'a', r'${x:-default}', r'${${${', r'$1ème', 'a', '[]', '12', '', 'name_old']
	for index in 0 .. patterns.len {
		assert first_replacement(patterns[index].clone(), replacements[index].clone(), &inputs[index]) or { panic('missing') } == expected[index]
	}
}

fn test_replacement_template_repreparation_and_escaped_queries() {
	query_case_6 := regex(r'(\d+)e', QueryOptions{ case_sensitive: true }) or { panic(err) }
	first := query_case_6.with_replacement(r'$1ème')
	if true {
		stored := first.replacement() or { panic('missing') }
		assert *stored == r'$1ème'
	}
	second := first.with_replacement(r'$1è\t')
	line := '2e'
	assert second.replacement_for(&line, ByteRange{0, 2}) or { panic('missing') } == '2è\t'
	escaped := escaped_regex('a.b'.to_owned(), QueryOptions{ case_sensitive: true }) or { panic(err) }
	literal := escaped.with_replacement(r'$1\n')
	literal_line := 'a.b'
	assert literal.replacement_for(&literal_line, ByteRange{0, 3}) or { panic('missing') } == r'$1\n'
}

fn test_proto_legacy_paths_and_opened_only() {
	message := ProtoSearchQuery{ query: 'needle', files_to_include_legacy: ' src/**, **/*.v , ', files_to_exclude: ['**/vendor/**'], match_full_paths: true, case_sensitive: true }
	query_case_7 := from_proto(message, .posix) or { panic(err) }
	allowed := 'src/main.v'
	excluded := 'src/vendor/lib.v'
	other := 'docs/readme.md'
	assert query_case_7.match_path(&allowed)
	assert !query_case_7.match_path(&excluded)
	assert !query_case_7.match_path(&other)
	serialized := query_case_7.to_proto()
	assert serialized.files_to_include == ['src/**', '**/*.v']
	assert serialized.files_to_include_legacy == 'src/**,**/*.v'
	assert query_case_7.filters_path() && query_case_7.match_full_paths() && !query_case_7.is_opened_only()
	only := text('x'.to_owned(), QueryOptions{ buffers: [BufferHandle{1}] }) or { panic(err) }
	assert only.is_opened_only()
	assert (only.buffers() or { panic('none') }).len == 1
}

fn test_buffer_subrange_one_match_per_line_and_classifier() {
	query_case_8 := regex('a'.to_owned(), QueryOptions{ case_sensitive: true, one_match_per_line: true }) or { panic(err) }
	buffer := BufferSnapshot{ text: 'pre\na a\na a\na a' }
	assert query_case_8.search(&buffer, ByteRange{8, 15}) == [ByteRange{0, 1}, ByteRange{4, 5}]
	punctuation := text('--'.to_owned(), QueryOptions{ whole_word: true, case_sensitive: true }) or { panic(err) }
	punctuation_buffer := BufferSnapshot{ text: 'a--b' }
	assert punctuation.search(&punctuation_buffer, none) == [ByteRange{1, 3}]
	assert punctuation.search_str(&punctuation_buffer.text) == []ByteRange{}
}

fn test_streaming_detection_spans_chunks_and_counts_lines() {
	pattern := 'needle'
	mut reader := BytesReader{ bytes: ('one\ntwo\n' + 'x'.repeat(65528) + 'needle\nrest').bytes(), max_chunk: 7 }
	result := detect_single_line(&pattern, true, mut reader) or { panic(err) }
	hint := result.hint or { panic('missing') }
	assert hint.kind == .line && hint.value == 2
	assert reader.yields > 0
}

fn test_utf8_validation_carries_partial_codepoints_and_rejects_invalid() {
	query_case_10 := text('café'.to_owned(), QueryOptions{ case_sensitive: true }) or { panic(err) }
	mut good := BytesReader{ bytes: 'start café\nrest'.bytes(), max_chunk: 1 }
	result := query_case_10.detect(mut good) or { panic(err) }
	assert (result.hint or { panic('missing') }).value == 0
	mut invalid := BytesReader{ bytes: [u8(0xff), `x`, `\n`], max_chunk: 1 }
	missing := 'none'
	if _ := detect_single_line(&missing, true, mut invalid) {
		assert false
	} else {
		assert err.msg().contains('InvalidData')
	}
	mut incomplete := BytesReader{ bytes: [u8(0xe2), 0x82], max_chunk: 1 }
	if _ := read_to_string(mut incomplete) {
		assert false
	} else {
		assert err.msg().contains('InvalidData')
	}
}

fn test_matching_line_precedes_later_read_error_and_invalid_bytes() {
	pattern := 'found'
	mut reader := BytesReader{ bytes: [...'found\n'.bytes(), u8(0xff)], max_chunk: 7, fail_after: 7 }
	result := detect_single_line(&pattern, true, mut reader) or { panic(err) }
	assert (result.hint or { panic('missing') }).value == 0
	mut missing := BytesReader{ bytes: 'none'.bytes(), max_chunk: 4, fail_after: 4 }
	if _ := detect_single_line(&pattern, true, mut missing) {
		assert false
	} else {
		assert err.msg() == 'reader failed'
	}
}

fn test_regex_detection_offsets_errors_and_empty_query() {
	query_case_12 := regex('é+'.to_owned(), QueryOptions{ case_sensitive: true }) or { panic(err) }
	mut reader := BytesReader{ bytes: 'xéé'.bytes(), max_chunk: 1 }
	result := query_case_12.detect(mut reader) or { panic(err) }
	assert (result.hint or { panic('missing') }) == MatchPositionHint{.byte_offset, 1}
	if _ := regex('('.to_owned(), QueryOptions{}) {
		assert false
	} else {
		assert err.msg().contains('regex')
	}
	empty := text(''.to_owned(), QueryOptions{}) or { panic(err) }
	mut failed := BytesReader{ fail_after: 0 }
	assert (empty.detect(mut failed) or { panic(err) }).hint == none
}
