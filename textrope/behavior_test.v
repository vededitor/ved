// SPDX-License-Identifier: GPL-3.0-or-later
module textrope

import strconv
import math

fn fixture_rope(text string) Rope { return rope_from_str(&text) }

fn sizes(rope &Rope) []int {
	mut result := []int{}
	for chunk in rope.owner.get().chunks { result << chunk.text.len }
	return result
}

fn collect_lines(mut lines Lines) []string {
	mut result := []string{}
	for {
		value := lines.next() or { break }
		result << value
	}
	return result
}

fn test_summaries_preserve_bytes_scalars_utf16_and_first_tie() {
	text := 'aé🧘\nβ\tz\n'
	summary := summary_from_text(&text)
	assert summary.len == 13 && summary.chars == 8 && summary.len_utf16.value == 9
	assert summary.lines == Point{2, 0}
	assert summary.first_line_chars == 3 && summary.last_line_chars == 0
	assert summary.longest_row == 0 && summary.longest_row_chars == 3
	mut combined := zero_summary()
	for part in ['a', 'é🧘', '\nβ\t', 'z\n'] {
		next := summary_from_text(&part)
		combined.add_assign(&next)
	}
	assert combined == summary
	newline := '\n'
	assert newline_summary() == summary_from_text(&newline)
	mut chunk_summary := zero_chunk_summary()
	chunk_summary.add_summary(&ChunkSummary{ text: summary })
	assert chunk_summary.text == summary
}

fn test_exact_production_chunk_partition_and_append_underflow() {
	mut left := fixture_rope('a'.repeat(64))
	defer { left.drop() }
	left.append(fixture_rope('b'.repeat(64)))
	assert sizes(&left) == [64, 64]
	mut split := fixture_rope('a'.repeat(128))
	defer { split.drop() }
	b := 'b'.repeat(60)
	split.push(&b)
	split.append(fixture_rope('c'.repeat(100)))
	assert sizes(&split) == [128, 64, 96]
	assert split.str() == 'a'.repeat(128) + b + 'c'.repeat(100)
	mut unicode := fixture_rope('x'.repeat(127) + '🧘' + 'é'.repeat(70))
	defer { unicode.drop() }
	assert sizes(&unicode) == [127, 128, 16]
	unicode.check_invariants()
}

fn test_large_push_front_replace_and_cursor_slices() {
	original := '🧘'.repeat(600) + '\n' + 'abc'.repeat(200)
	mut rope := fixture_rope(original.clone())
	defer { rope.drop() }
	assert rope.str() == original
	assert sizes(&rope).len > 20
	for width in sizes(&rope) {
		assert width <= 128
	}
	prefix := 'é:'
	rope.push_front(&prefix)
	assert rope.str() == prefix + original
	insert := 'INSERT'
	rope.replace(ByteRange{3, 11}, &insert)
	expected := prefix + insert + original[8..]
	assert rope.str() == expected
	mut cursor := rope.cursor(0)
	defer { cursor.drop() }
	mut first := cursor.slice(9)
	assert first.str() == expected[..9]
	first.drop()
	cursor.seek_forward(13)
	mut last := cursor.slice(rope.len())
	assert last.str() == expected[13..]
	last.drop()
	assert cursor.offset() == rope.len()
}

fn test_byte_utf16_offsets_include_mid_surrogate_positions() {
	mut rope := fixture_rope('aé🧘\nβ\tz\n')
	defer { rope.drop() }
	for byte, expected in [0, 1, 2, 2, 3, 4, 4, 4, 5, 6, 6, 7, 8, 9] {
		assert rope.offset_to_offset_utf16(byte).value == expected
	}
	for unit, expected in [0, 1, 3, 4, 7, 8, 10, 11, 12, 13] {
		assert rope.offset_utf16_to_offset(OffsetUtf16{unit}) == expected
	}
	assert rope.clip_offset_utf16(OffsetUtf16{3}, .left).value == 2
	assert rope.clip_offset_utf16(OffsetUtf16{3}, .right).value == 4
	assert rope.offset_to_point(4) == Point{0, 4}
	assert rope.offset_to_point_utf16(4) == PointUtf16{0, 3}
	assert rope.point_to_offset_utf16(Point{0, 3}) == OffsetUtf16{2}
	assert rope.point_to_point_utf16(Point{0, 3}) == PointUtf16{0, 2}
	assert rope.unclipped_point_utf16_to_offset(UnclippedPointUtf16{PointUtf16{0, 3}}) == 3
	assert rope.unclipped_point_utf16_to_point(UnclippedPointUtf16{PointUtf16{0, 3}}) == Point{0, 3}
	assert rope.clip_point_utf16(UnclippedPointUtf16{PointUtf16{0, 3}}, .left) == PointUtf16{0, 2}
	assert rope.clip_point_utf16(UnclippedPointUtf16{PointUtf16{0, 3}}, .right) == PointUtf16{0, 4}
	for byte in [0, 1, 3, 7, 8, 10, 11, 12, 13] {
		point := rope.offset_to_point(byte)
		utf16 := rope.offset_to_point_utf16(byte)
		assert rope.point_to_offset(point) == byte
		assert rope.point_utf16_to_offset(utf16) == byte
		assert rope.point_utf16_to_point(utf16) == point
		assert rope.point_utf16_to_offset_utf16(utf16) == rope.offset_to_offset_utf16(byte)
	}
	assert rope.line_len(0) == 7 && rope.line_len(1) == 4 && rope.line_len(100) == 0
	assert rope.offset_utf16_to_offset(OffsetUtf16{100}) == rope.len()
}

fn test_scalar_clipping_and_chunk_local_grapheme_clipping() {
	mut rope := fixture_rope('e\u0301🧑\u200d💻🇺🇸x')
	defer { rope.drop() }
	assert rope.clip_offset(1, .left) == 1
	assert rope.clip_point(Point{0, 1}, .left) == Point{0, 0}
	assert rope.clip_point(Point{0, 1}, .right) == Point{0, 3}
	assert rope.clip_offset(2, .left) == 1 && rope.clip_offset(2, .right) == 3
	assert rope.clip_point(Point{0, 7}, .left).column == 3
	assert rope.clip_point(Point{0, 7}, .right).column == 14
	assert rope.clip_point(Point{0, 18}, .left).column == 14
	assert rope.clip_point(Point{0, 18}, .right).column == 22
	mut chunk_edge := fixture_rope('x'.repeat(127) + 'e' + '\u0301')
	defer { chunk_edge.drop() }
	assert sizes(&chunk_edge) == [128, 2]
	// Source's right-biased chunk lookup deliberately restarts grapheme context.
	assert chunk_edge.clip_point(Point{0, 128}, .left).column == 128
}

fn test_all_pinned_unicode17_extended_grapheme_vectors() {
	fixture := $embed_file('unicode_data/grapheme_cases.txt').to_string()
	mut count := 0
	for record in fixture.split_into_lines() {
		if record.len == 0 { continue }
		parts := record.split('|')
		mut text := ''.to_owned()
		for codepoint in parts[0].split(' ') {
			value := strconv.parse_uint(codepoint, 16, 32) or { panic(err) }
			text += rune(value).str()
		}
		mut expected := [0]
		for ending in parts[1].split(' ') { expected << ending.int() }
		assert grapheme_boundaries(&text) == expected, record
		count++
	}
	assert count == 766
}

fn test_chunks_seek_reverse_equality_and_unmasked_bitmaps() {
	mut rope := fixture_rope('a\té\nz\t')
	defer { rope.drop() }
	mut chunks := rope.chunks_in_range(ByteRange{1, 4})
	defer { chunks.drop() }
	assert chunks.peek() or { panic('missing') } == '\té'
	mut bits := chunks.peek_with_bitmaps() or { panic('missing bitmaps') }
	assert bits.tabs.bit(0) && bits.tabs.bit(5)
	assert bits.newlines.bit(3)
	bits.drop()
	chunks.seek(3)
	assert chunks.peek_bytes() or { panic('missing bytes') } == [u8(0xa9)]
	chunks.seek(999)
	assert chunks.offset() == 4
	assert chunks.peek() == none
	chunks.seek(-999)
	assert chunks.offset() == 1
	expected := '\té'
	assert chunks.equals_str(&expected)
	mut reversed := rope.reversed_chunks_in_range(ByteRange{1, 4})
	defer { reversed.drop() }
	assert reversed.equals_str(&expected)
	assert reversed.next() or { panic('missing reverse') } == expected
	reversed.set_range(ByteRange{0, 7})
	assert reversed.next() == none
	mut with_masks := chunk_with_bitmaps(rope.chunks())
	mut masked := with_masks.next() or { panic('missing masks') }
	assert masked.text == rope.str()
	masked.drop()
	with_masks.drop()
}

fn test_byte_iterator_reads_reverse_partial_and_empty_ranges() {
	mut rope := fixture_rope('aé🧘z')
	defer { rope.drop() }
	mut forward := rope.bytes_in_range(ByteRange{2, 6})
	defer { forward.drop() }
	mut buffer := []u8{len: 2}
	assert forward.read(mut buffer) or { panic(err) } == 2
	assert buffer == [u8(0xa9), 0xf0]
	assert forward.read(mut buffer) or { panic(err) } == 2
	assert buffer == [u8(0x9f), 0xa7]
	assert forward.read(mut buffer) or { panic(err) } == 0
	mut backward := rope.reversed_bytes_in_range(ByteRange{2, 6})
	defer { backward.drop() }
	assert backward.peek() or { panic('missing') } == [u8(0xa9), 0xf0, 0x9f, 0xa7]
	assert backward.read(mut buffer) or { panic(err) } == 2
	assert buffer == [u8(0xa7), 0x9f]
	assert backward.next() or { panic('missing') } == [u8(0xa9), 0xf0]
	mut empty := rope.bytes_in_range(ByteRange{2, 2})
	defer { empty.drop() }
	assert empty.peek() or { panic('expected empty interior chunk') } == []u8{}
	mut zero := []u8{}
	assert empty.read(mut zero) or { panic(err) } == 0
	assert empty.peek() == none
}

fn test_lines_preserve_trailing_empty_reverse_and_seek_state() {
	mut rope := fixture_rope('one\né\n')
	defer { rope.drop() }
	mut lines := rope.chunks().lines()
	defer { lines.drop() }
	assert collect_lines(mut lines) == ['one', 'é', '']
	assert lines.offset() == rope.len()
	lines.seek(4)
	assert collect_lines(mut lines) == ['é', '']
	mut backwards := rope.reversed_chunks_in_range(ByteRange{0, rope.len()}).lines()
	defer { backwards.drop() }
	assert collect_lines(mut backwards) == ['', 'é', 'one']
	mut empty := new_rope()
	mut empty_lines := empty.chunks().lines()
	assert collect_lines(mut empty_lines) == ['']
	empty_lines.drop()
	empty.drop()
	mut chunks := rope.chunks()
	defer { chunks.drop() }
	assert chunks.next_line() && chunks.offset() == 4
	assert chunks.next_line() && chunks.offset() == 7
	assert !chunks.next_line()
	assert chunks.prev_line() && chunks.offset() == 4
	assert chunks.prev_line() && chunks.offset() == 0
	assert !chunks.prev_line()
	chunks.set_range(ByteRange{2, 5})
	assert chunks.next_line() && chunks.offset() == 4
	assert !chunks.prev_line() && chunks.offset() == 2
}

fn test_character_iterators_and_row_slices() {
	mut rope := fixture_rope('aé🧘\nx\ny')
	defer { rope.drop() }
	mut forward := rope.chars_at(1)
	defer { forward.drop() }
	mut actual := []rune{}
	for {
		character := forward.next() or { break }
		actual << character
	}
	assert actual == 'é🧘\nx\ny'.runes()
	mut reverse := rope.reversed_chars_at(7)
	defer { reverse.drop() }
	actual.clear()
	for {
		character := reverse.next() or { break }
		actual << character
	}
	assert actual == '🧘éa'.runes()
	mut row := rope.slice_rows(RowRange{1, 2})
	assert row.str() == 'x\n'
	row.drop()
	prefix := 'aé🧘'
	suffix := '\ny'
	assert rope.starts_with(&prefix) && rope.ends_with(&suffix)
}

fn test_generic_dimensions_and_key_only_optional_pairs() {
	mut rope := fixture_rope('ab\né🧘')
	defer { rope.drop() }
	mut cursor := rope.cursor(0)
	defer { cursor.drop() }
	summary := cursor.summary[TextSummary](rope.len())
	assert summary == rope.summary()
	mut a := rope.cursor(0)
	defer { a.drop() }
	assert a.summary[int](rope.len()) == rope.len()
	mut b := rope.cursor(0)
	defer { b.drop() }
	pair := b.summary[Dimensions[Point, OffsetUtf16]](rope.len())
	assert pair.first == Point{1, 6} && pair.second == OffsetUtf16{6}
	mut c := rope.cursor(0)
	defer { c.drop() }
	mut dimensions := c.summary[DimensionPair[PointUtf16, int]](rope.len())
	assert dimensions.key == PointUtf16{1, 3}
	assert dimensions.value or { -1 } == 9
	other := DimensionPair[PointUtf16, int]{ key: PointUtf16{1, 3}, value: 999 }
	assert dimensions.eq(&other) && dimensions.cmp(&other) == 0
	missing := DimensionPair[PointUtf16, int]{ key: PointUtf16{0, 1} }
	dimensions.add_assign(&missing)
	assert dimensions.key == PointUtf16{1, 4} && dimensions.value == none
	zero := zero_dimension_pair[Point, int]()
	assert zero.key == Point{} && zero.value or { -1 } == 0
	defaulted := default_dimension_pair[Point, int]()
	assert defaulted.value or { -1 } == 0
	mut left := DimensionPair[int, int]{ key: 9, value: 20 }
	right := DimensionPair[int, int]{ key: 2, value: 3 }
	difference := left.sub(&right)
	assert difference.key == 7 && difference.value or { -1 } == 17
	left.add_summary(&ChunkSummary{ text: newline_summary() })
	assert left.key == 10 && left.value or { -1 } == 21
	nan := DimensionPair[f64, int]{ key: math.nan() }
	assert nan.partial_cmp(&nan) == none
	mut point := Point{0, 2}
	point_add_pair[int](mut point, &DimensionPair[Point, int]{ key: Point{1, 3} })
	assert point == Point{1, 3}
}

fn test_retained_owners_release_and_mutation_isolation() {
	mut rope := fixture_rope('retained\nbytes')
	mut weak := rope.owner.downgrade()
	defer { weak.drop() }
	assert rope.strong_count() == 1
	mut copy := rope.clone()
	assert rope.strong_count() == 2
	mut cursor := rope.cursor(0)
	assert rope.strong_count() == 3
	mut chunks := rope.chunks()
	assert rope.strong_count() == 4
	mut bytes := rope.bytes_in_range(ByteRange{0, rope.len()})
	assert rope.strong_count() == 5
	more := '!'
	rope.push(&more)
	assert rope.strong_count() == 1 && copy.strong_count() == 4
	rope.drop()
	copy.drop()
	assert *cursor.text() == 'retained\nbytes'
	owned_text := chunks.next() or { panic('missing') }
	chunks.drop()
	assert cursor.rope.strong_count() == 2
	assert bytes.next() or { panic('missing') } == 'retained\nbytes'.bytes()
	bytes.drop()
	assert cursor.rope.strong_count() == 1
	cursor.drop()
	assert weak.upgrade() == none
	assert owned_text == 'retained\nbytes'
}

fn test_edit_sequence_and_debug_escaping_against_independent_text() {
	mut reference := 'initial\né🧘'.to_owned()
	mut rope := rope_from_str(&reference)
	defer { rope.drop() }
	for index in 0 .. 48 {
		start := floor_boundary(&reference, (index * 17) % (reference.len + 1))
		end := ceil_boundary(&reference, minimum(start + index % 9, reference.len))
		insert := if index % 3 == 0 {
			'🧘\n'
		} else if index % 3 == 1 {
			'é'
		} else {
			'ABC'
		}
		rope.replace(ByteRange{start, end}, &insert)
		reference = reference[..start] + insert + reference[end..]
		assert rope.str() == reference
		assert rope.summary() == summary_from_text(&reference)
		rope.check_invariants()
	}
	mut escaped := fixture_rope('a\n\r\t\0"\\\u200d🧘')
	assert escaped.debug_string() == '"a\\n\\r\\t\\0\\"\\\\\\u{200d}🧘"'
	escaped.drop()
}
