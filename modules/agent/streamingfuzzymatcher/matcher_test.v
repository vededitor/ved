// vtest vflags: -ownership
module streamingfuzzymatcher

fn test_exact_overlap_and_trailing_line_ending() {
	mut matcher := new_matcher(TextBufferSnapshot{ text: 'aaaaa' })
	query := 'aaaa'
	assert matcher.push(&query, none) == none
	result := matcher.finish()
	assert result.kind == .exact && result.matches.len == 2
	assert result.matches[0].range == ByteRange{ start: 0, end: 4 }
	assert result.matches[1].range == ByteRange{ start: 1, end: 5 }
	mut newline := new_matcher(TextBufferSnapshot{ text: 'a\nb' })
	q := '\n'
	_ = newline.push(&q, none)
	n := newline.finish()
	assert n.kind == .exact && n.matches[0].range == ByteRange{ start: 1, end: 1 }
}

fn test_exact_crlf_disambiguation() {
	mut matcher := new_matcher(TextBufferSnapshot{ text: 'word prefix\r\nword\r\n' })
	query := 'word\r\n'
	_ = matcher.push(&query, none)
	result := matcher.finish()
	assert result.kind == .exact && result.matches.len == 1
	assert result.matches[0].range == ByteRange{ start: 13, end: 17 }
}

fn test_incremental_lines_and_query_snapshot() {
	text := 'Line 1\nLine 2\nLine 3\nLine 4\nLine 5'
	mut matcher := new_matcher(TextBufferSnapshot{ text: text.clone() })
	first := 'Lin'
	assert matcher.push(&first, none) == none
	second := 'e 3\n'
	range := matcher.push(&second, none) or { panic('missing match') }
	assert text[range.start..range.end] == 'Line 3'
	third := 'Line 4'
	_ = matcher.push(&third, none)
	result := matcher.finish()
	assert result.kind == .exact && result.matches.len == 1
	assert text[result.matches[0].range.start..result.matches[0].range.end] == 'Line 3\nLine 4'
	lines := matcher.query_lines()
	assert lines.len == 2 && lines[0] == 'Line 3' && lines[1] == 'Line 4'
}

fn test_fuzzy_typo_and_alignment() {
	text := 'before\nfn example() {\n    let value = 10;\n}\nafter'
	mut matcher := new_matcher(TextBufferSnapshot{ text: text.clone() })
	query := 'fn exampel() {\n let value = 10;\n}'
	_ = matcher.push(&query, none)
	result := matcher.finish()
	assert result.kind == .fuzzy && result.matches.len == 1
	assert text[result.matches[0].range.start..result.matches[0].range.end] == 'fn example() {\n    let value = 10;\n}'
	assert result.matches[0].line_pairs == [LinePair{ query_row: 0, buffer_row: 1 },
		LinePair{ query_row: 1, buffer_row: 2 }, LinePair{ query_row: 2, buffer_row: 3 }]
}

fn test_line_hint_and_refresh() {
	mut matcher := new_matcher(TextBufferSnapshot{ text: 'duplicate\nother\nduplicate', version: 1 })
	query := 'duplicate\n'
	_ = matcher.push(&query, none)
	assert matcher.select_best_match() == none
	empty := ''
	selected := matcher.push(&empty, u32(2)) or { panic('missing hinted match') }
	assert selected.start == 16
	matcher.refresh(TextBufferSnapshot{ text: 'changed', version: 1 })
	assert matcher.snapshot.text == 'duplicate\nother\nduplicate'
	matcher.refresh(TextBufferSnapshot{ text: 'other\nduplicate', version: 2 })
	assert matcher.snapshot.version == 2
	assert matcher.query_lines.len == 1
	best := matcher.select_best_match() or { panic('missing refreshed match') }
	assert best.start == 6
}

fn test_myers_matches_scalar_distance_across_words() {
	for length in [1, 4, 10, 63, 64, 65, 127, 128, 130] {
		base := 'abca'.repeat((length + 3) / 4)
		text := base[..length].clone()
		mut query := new_query_line(&text)
		assert query.levenshtein(&text, length + 10) == 0
		for delta in [0, 1, 3, 10] {
			other := text + 'x'.repeat(delta)
			assert query.levenshtein(&other, length + 20) == delta
			assert query.fuzzy_eq(&other) == (normalized_levenshtein(&text, &other) >= 0.8)
		}
		for index in 0 .. length {
			mut bytes := text.bytes()
			bytes[index] = u8(122)
			other := bytes.bytestr()
			assert query.levenshtein(&other, length + 10) == 1
		}
	}
}

fn test_unicode_fallback_and_whitespace() {
	a := 'é😀word'
	b := 'é😀ward'
	mut query := new_query_line(&a)
	assert query.fuzzy_eq(&b) == (normalized_levenshtein(&a, &b) >= 0.8)
	empty := ''
	mut empty_query := new_query_line(&empty)
	assert empty_query.fuzzy_eq(&empty)
	whitespace := ' \t café \u00a0'
	assert trim_unicode_space(&whitespace) == 'café'
}

fn test_empty_and_unmatched_queries() {
	mut empty_matcher := new_matcher(TextBufferSnapshot{ text: '' })
	assert empty_matcher.finish().matches.len == 0
	mut matcher := new_matcher(TextBufferSnapshot{ text: 'aaa\nbbb\nccc' })
	q := 'completely unrelated content\nno resemblance'
	_ = matcher.push(&q, none)
	assert matcher.finish().matches.len == 0
}

fn query_snapshot_after_matcher_drops() []string {
	mut matcher := new_matcher(TextBufferSnapshot{ text: 'a\nb' })
	query := 'a\n'
	_ = matcher.push(&query, none)
	return matcher.query_lines()
}

fn test_retained_query_snapshot_survives_update_and_drop() {
	mut matcher := new_matcher(TextBufferSnapshot{ text: 'a\nb' })
	first := 'a\n'
	_ = matcher.push(&first, none)
	lines := matcher.query_lines()
	second := 'b\n'
	_ = matcher.push(&second, none)
	assert lines == ['a']
	assert matcher.query_lines() == ['a', 'b']
	assert query_snapshot_after_matcher_drops() == ['a']
}
