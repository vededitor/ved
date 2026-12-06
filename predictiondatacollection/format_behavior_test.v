// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

import sync.arc

fn format_snapshot_is_alive(weak &arc.Weak[SnapshotData]) bool {
	mut owner := weak.upgrade() or { return false }
	owner.drop()
	return true
}

fn test_row_end_boundaries_byte_points_and_snapshot_owner() {
	mut value := snapshot('ab\né中\r\nlast'.to_owned(), 42, u64(7))
	weak := value.data.downgrade()
	assert value.max_point() == Point{ row: 2, column: 4 }
	assert value.offset_to_point(8) == Point{ row: 1, column: 5 }
	assert value.point_to_offset(Point{ row: 1, column: 5 }) == 8
	assert value.text_for_range(PointRange{ start: Point{ row: 1 }, end: Point{ row: 1, column: 5 } }) == 'é中'
	assert row_start_or_max(&value, 0) == Point{}
	assert row_start_or_max(&value, 1) == Point{ row: 1 }
	assert row_start_or_max(&value, 2) == value.max_point()
	assert row_start_or_max(&value, ~u32(0)) == value.max_point()
	assert exclusive_end_row(Point{ row: 3 }) == 3
	assert exclusive_end_row(Point{ row: 3, column: 1 }) == 4
	mut retained := value.clone()
	value.drop()
	assert format_snapshot_is_alive(&weak)
	assert *retained.text() == 'ab\né中\r\nlast'
	retained.drop()
	assert !format_snapshot_is_alive(&weak)
	mut empty := snapshot(''.to_owned(), 0, none)
	defer { empty.drop() }
	assert row_start_or_max(&empty, 0) == Point{}
	assert row_start_or_max(&empty, 1) == Point{}
}

fn test_cursor_marker_indentation_unicode_and_multibyte_prefix() {
	text := 'a\n    call()\nb'
	prefix := '//'
	assert format_cursor_excerpt(&text, 6, &prefix) == 'a\n    call()\n//  ^[CURSOR_POSITION]\nb'
	assert format_cursor_excerpt(&text, 8, &prefix) == 'a\n    call()\n    //^[CURSOR_POSITION]\nb'
	unicode_text := 'é中z'
	assert format_cursor_excerpt(&unicode_text, 5, &prefix) == 'é中z\n//   ^[CURSOR_POSITION]'
	unicode_indent := '\u00a0\tvalue'
	hash_prefix := '#'
	assert format_cursor_excerpt(&unicode_indent, 3, &hash_prefix) == '\u00a0\tvalue\n#  ^[CURSOR_POSITION]'
	assert format_cursor_excerpt(&unicode_indent, 4, &hash_prefix) == '\u00a0\tvalue\n\u00a0\t#^[CURSOR_POSITION]'
	ascii_text := 'abcde'
	unicode_prefix := '💬'
	assert format_cursor_excerpt(&ascii_text, 3, &unicode_prefix) == 'abcde\n   💬 <[CURSOR_POSITION]'
	assert format_cursor_excerpt(&ascii_text, 4, &unicode_prefix) == 'abcde\n💬^[CURSOR_POSITION]'
}

fn test_cursor_marker_preserves_existing_lines_and_crlf() {
	text := 'one\ntwo\n'
	prefix := '//'
	assert format_cursor_excerpt(&text, 3, &prefix) == 'one\n// ^[CURSOR_POSITION]\ntwo\n'
	assert format_cursor_excerpt(&text, 4, &prefix) == 'one\ntwo\n// <[CURSOR_POSITION]'
	assert format_cursor_excerpt(&text, 8, &prefix) == 'one\ntwo\n// <[CURSOR_POSITION]'
	crlf := 'x\r\ny'
	assert format_cursor_excerpt(&crlf, 1, &prefix) == 'x\r\n // <[CURSOR_POSITION]\ny'
	assert format_cursor_excerpt(&crlf, 3, &prefix) == 'x\r\ny\n// <[CURSOR_POSITION]'
}

fn test_cursor_marker_empty_and_short_byte_columns() {
	text := 'abc'
	empty := ''
	prefix := '//'
	assert format_cursor_excerpt(&empty, 0, &prefix) == '\n// <[CURSOR_POSITION]'
	assert format_cursor_excerpt(&text, 0, &prefix) == 'abc\n// <[CURSOR_POSITION]'
	assert format_cursor_excerpt(&text, 1, &prefix) == 'abc\n // <[CURSOR_POSITION]'
	assert format_cursor_excerpt(&text, 2, &prefix) == 'abc\n//^[CURSOR_POSITION]'
	assert format_cursor_excerpt(&text, 3, &prefix) == 'abc\n// ^[CURSOR_POSITION]'
	assert format_cursor_excerpt(&empty, 0, &empty) == '\n^[CURSOR_POSITION]'
}
