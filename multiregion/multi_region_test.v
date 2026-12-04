// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module multiregion

import strings

fn test_block_sizing_unicode_and_structural_tails() {
	small := 'aaa\nbbb\nccc\n'.to_owned()
	assert compute_marker_offsets(&small) == [0, small.len]
	assert small == 'aaa\nbbb\nccc\n'
	empty := ''
	assert compute_marker_offsets(&empty) == [0, 0]
	text := 'aaa\nbbb\nccc\n\nddd\neee\nfff\n'
	assert compute_marker_offsets(&text) == [0, 13, text.len]
	unicode := 'aaa\nbbb\nccc\n\u2003\nddd\neee\nfff\n'
	assert 16 in compute_marker_offsets(&unicode)
	for tail in ['}', ']);', 'return;', 'continue;;', 'end', ''] {
		assert !is_good_block_start(&tail)
	}
	for head in ['return value;', 'breakfast', '// comment', 'fn foo()'] {
		assert is_good_block_start(&head)
	}
	larger := 'l1\nl2\nl3\n\nl5\nl6\nl7\nl8\nl9\nl10\nl11\nl12\nl13\n'
	assert compute_marker_offsets_v0318(&larger).len < compute_marker_offsets(&larger).len
	long := 'x\n'.repeat(80)
	assert compute_marker_offsets_v0618(&long) == [0, 64, 128, 160]
}

fn test_hard_cap_nudge_window_and_blank_precedence() {
	short := 'a1\na2\na3\na4\na5\na6\na7\na8\n}\ncase x:\nbody\n'
	offsets := compute_marker_offsets(&short)
	assert (short.index('case x:') or { panic('missing') }) in offsets
	long := 'a1\na2\na3\na4\na5\na6\na7\na8\n}\n}\n}\n}\n}\ncase x:\nbody\n'
	assert (long.index('case x:') or { panic('missing') }) !in compute_marker_offsets(&long)
	blank := 'a1\na2\na3\na4\na5\na6\na7\na8\nreturn;\n\ndef next(\nself,\narg,\n):\nbody\n'
	boundaries := compute_marker_offsets(&blank)
	assert (blank.index('def next(') or { panic('missing') }) in boundaries
	assert (blank.index('self,') or { panic('missing') }) !in boundaries
	for i in 1 .. boundaries.len {
		assert boundaries[i - 1] <= boundaries[i]
	}
}

fn test_candidate_trimming_utf8_and_saturating_budget() {
	text := 'x\n'.repeat(80)
	candidate := grow_v0327_candidate_range(&text, 40, 20)
	actual := compute_v0327_editable_range(&text, 40, 20)
	window := text[candidate.start..candidate.end]
	offsets := compute_marker_offsets_v0318(&window)
	assert actual.start - candidate.start in offsets
	assert actual.end - candidate.start in offsets
	assert actual.start <= 40 && actual.end >= 40
	assert actual.start > candidate.start || actual.end < candidate.end
	unicode := 'αβ\n😀z\nlast'
	assert line_start_at_or_before(&unicode, 6) == 5
	assert line_end_at_or_after(&unicode, 6) == 11
	assert snap_to_line_start(&unicode, 6) == 5
	assert snap_to_line_start(&unicode, 9) == 11
	assert compute_v0327_editable_range(&unicode, 6, u64(-1)) == ByteRange{ start: 0, end: unicode.len }
	assert compute_v0327_editable_range(&unicode, unicode.len, 0) == ByteRange{ start: 11, end: unicode.len }
}

fn test_legacy_writing_extraction_and_newline_normalization() {
	text := 'hello\nworld'
	cursor := '<C>'
	mut builder := strings.new_builder(80)
	builder.write_string('prefix')
	write_editable_with_markers(mut builder, &text, 5, &cursor)
	assert builder.str() == 'prefix\n<|marker_1|>\nhello<C>\nworld\n<|marker_2|>'
	output := 'noise<|marker_1|>\nnew\n\n<|marker_2|>tail'
	start, end, content := extract_marker_span(&output) or { panic(err) }
	assert start == 1 && end == 2 && content == 'new\n\n'
	old_newline := 'old\n'
	assert apply_marker_span(&old_newline, &output) or { panic(err) } == 'new\n\n'
	old_plain := 'old'
	assert apply_marker_span(&old_plain, &output) or { panic(err) } == 'new\n'
	missing_newline := '<|marker_1|>\nnew<|marker_2|>'
	assert apply_marker_span(&old_newline, &missing_newline) or { panic(err) } == 'new\n'
	remove := '<|marker_1|><|marker_2|>'
	assert apply_marker_span(&old_newline, &remove) or { panic(err) } == ''
}

fn test_strip_extract_malformed_and_integer_limits() {
	multi := 'pre<|marker_1|>\na\n<|marker_2|>\nb\n\n<|marker_3|>post'
	assert strip_marker_tags(&multi) == 'prea\nb\n\npost'
	assert extract_editable_region_from_markers(&multi) or { panic('missing') } == 'a\nb'
	malformed := 'a<|marker_broken'
	assert strip_marker_tags(&malformed) == malformed
	assert extract_editable_region_from_markers(&malformed) == none
	valid := 'bad<|marker_abc|>x<|marker_+1|>good<|marker_18446744073709551615|>'
	tags := collect_marker_tags(&valid)
	assert tags.len == 2 && tags[0].value == 1 && tags[1].value == -1
	relative := '<|marker--1|><|marker-0|><|marker+2|><|marker-9223372036854775808|><|marker9223372036854775808|>'
	rel := collect_relative_marker_tags(&relative)
	assert rel.len == 3 && rel[0].value == 0 && rel[1].value == 2
	assert rel[2].value == i64(-9_223_372_036_854_775_807) - 1
	for invalid in ['', '-1', '++1', ' 1', '18446744073709551616'] {
		assert parse_unsigned(&invalid) == none
	}
	one := '<|marker_1|>only'
	if _, _, _ := extract_marker_span(&one) {
		assert false
	}
}

fn test_byte_exact_writers_and_cursor_anchor() {
	text := 'one\ntwo\nthree\n\nfour\nfive\nsix\n'
	cursor := '<C>'
	offsets := compute_marker_offsets(&text)
	assert offsets.len == 3
	mut absolute := strings.new_builder(100)
	write_editable_with_markers_v0316(mut absolute, &text, offsets[1], &cursor)
	assert absolute.str() == '<|marker_1|>one\ntwo\nthree\n\n<C><|marker_2|>four\nfive\nsix\n<|marker_3|>'
	mut relative := strings.new_builder(100)
	write_editable_with_markers_v0317(mut relative, &text, offsets[1], &cursor)
	assert relative.str() == '<|marker-1|>one\ntwo\nthree\n\n<C><|marker-0|>four\nfive\nsix\n<|marker+1|>'
	mut larger := strings.new_builder(100)
	write_editable_with_markers_v0318(mut larger, &text, 0, &cursor)
	assert larger.str() == '<|marker_1|><C>' + text + '<|marker_2|>'
	assert marker_tag_relative(0) == '<|marker-0|>'
	assert nearest_marker_number(5, &[0, 10]) == 1
	assert nearest_marker_number(none, &[]int{}) == 1
	assert cursor_block_index(text.len, &offsets) == 1
}

fn test_byte_exact_apply_outer_boundaries_and_best_effort() {
	old := 'one\ntwo\nthree\n\nfour\nfive\nsix\n'
	result := '<|marker_1|>A<|marker_999|>B<|marker_3|>'
	assert apply_marker_span_v0316(&old, &result) or { panic(err) } == 'AB'
	noedit := '<|marker_999|>ignored<|marker_999|>'
	assert apply_marker_span_v0316(&old, &noedit) or { panic(err) } == old
	relative := '<|marker-1|>R<|marker+1|>'
	assert apply_marker_span_v0317(&old, &relative, 20) or { panic(err) } == 'R'
	literal := '<|marker_1|>\nreplacement\n\n<|marker_2|>'
	short := 'old'
	assert apply_marker_span_v0318(&short, &literal) or { panic(err) } == '\nreplacement\n\n'
	for invalid in ['none', '<|marker_1|>', '<|marker_0|>x<|marker_2|>', '<|marker_3|>x<|marker_2|>', '<|marker_1|>x<|marker_99|>'] {
		if _ := apply_marker_span_v0316(&old, &invalid) {
			assert false
		}
	}
	negative := '<|marker-2|>x<|marker-0|>'
	if _ := apply_marker_span_v0317(&old, &negative, 0) {
		assert false
	}
}

fn check_versioned_roundtrips(old &string, new &string, cursor ?int) {
	cursor_marker := '<C>'
	end_marker := '<END>'
	absolute := encode_from_old_and_new_v0316(old, new, cursor, &cursor_marker, &end_marker) or { panic(err) }
	absolute_core := absolute[..absolute.len - end_marker.len].replace(cursor_marker, '')
	assert apply_marker_span_v0316(old, &absolute_core) or { panic(err) } == *new
	relative := encode_from_old_and_new_v0317(old, new, cursor, &cursor_marker, &end_marker) or { panic(err) }
	relative_core := relative[..relative.len - end_marker.len].replace(cursor_marker, '')
	assert apply_marker_span_v0317(old, &relative_core, cursor) or { panic(err) } == *new
	larger := encode_from_old_and_new_v0318(old, new, cursor, &cursor_marker, &end_marker) or { panic(err) }
	larger_core := larger[..larger.len - end_marker.len].replace(cursor_marker, '')
	assert apply_marker_span_v0318(old, &larger_core) or { panic(err) } == *new
}

fn test_versioned_roundtrips_insert_delete_and_cursor() {
	old := 'line1\nline2\nline3\n\nline5\nline6\nline7\nline8\nline9\nline10\n'
	for new in [
		'line1\nLINE2\nline3\n\nline5\nline6\nline7\nline8\nline9\nline10\n',
		'line1\nline2\nline3\n\nINSERT\nline5\nline6\nline7\nline8\nline9\nline10\n',
		'line1\nline2\nline3\n\nline5\nline6\nline7\nline8\nline9\nline10\nAPPEND\n',
		'line1\nline2\nline3\n\nline5\n',
		'',
	] {
		check_versioned_roundtrips(&old, &new, none)
	}
	changed := 'line1\nLINE2\nline3\n\nline5\nline6\nline7\nline8\nline9\nline10\n'
	check_versioned_roundtrips(&old, &changed, 10)
	short := 'line1\nline2\nline3\n'
	appended := short + 'line4\n'
	check_versioned_roundtrips(&short, &appended, none)
}

fn test_no_edits_legacy_roundtrip_and_boundary_mapping() {
	old := 'one\ntwo\nthree\n\nfour\nfive\nsix\n'
	cursor := '<C>'
	end := '<END>'
	no_edit := '<NO>'
	assert encode_from_old_and_new(&old, &old, none, &cursor, &end, &no_edit) or { panic(err) } == '<NO><END>'
	assert encode_from_old_and_new_v0316(&old, &old, none, &cursor, &end) or { panic(err) } == '<|marker_1|><|marker_1|><END>'
	assert encode_from_old_and_new_v0317(&old, &old, 20, &cursor, &end) or { panic(err) } == '<|marker-0|><|marker-0|><END>'
	new := 'one\nTWO\nthree\n\nfour\nfive\nsix\n'
	encoded := encode_from_old_and_new(&old, &new, none, &cursor, &end, &no_edit) or { panic(err) }
	core := encoded[..encoded.len - end.len]
	assert apply_marker_span(&old, &core) or { panic(err) } == new
	assert map_boundary_offset(2, 10, 14, 3, 2) == 2
	assert map_boundary_offset(9, 10, 14, 3, 2) == 13
	assert map_boundary_offset(5, 10, 14, 3, 2) == 6
}

fn test_boundary_mapping_uses_unsigned_native_intermediate() {
	if sizeof(uint) < 8 { return }
	// These are coordinates only: no multi-gigabyte allocation is needed.
	// The product is 14e18, above i64::MAX and within native u64::MAX.
	old_rel := int(u64(3_500_000_000))
	span_len := int(u64(4_000_000_000))
	assert map_boundary_offset(old_rel, span_len, span_len, 0, 0) == old_rel
}
