// SPDX-License-Identifier: GPL-3.0-or-later
module streamingfuzzymatcher

// Local stand-in for the untranslated language TextBufferSnapshot interface.
// The snapshot owns immutable UTF-8 bytes and a version. All coordinates are
// byte columns, matching Zed; embedding code supplies a fresh version on edits.
pub struct TextBufferSnapshot implements Owned, IClone {
pub:
	text    string
	version u64
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub fn (snapshot &TextBufferSnapshot) max_point() Point {
	return snapshot.offset_to_point(snapshot.text.len)
}

pub fn (snapshot &TextBufferSnapshot) offset_to_point(offset int) Point {
	assert offset >= 0 && offset <= snapshot.text.len
	mut row := u32(0)
	mut column := u32(0)
	for i in 0 .. offset {
		if snapshot.text[i] == u8(10) {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

pub fn (snapshot &TextBufferSnapshot) point_to_offset(point Point) int {
	mut row := u32(0)
	mut start := 0
	for row < point.row {
		assert start < snapshot.text.len
		if snapshot.text[start] == u8(10) { row++ }
		start++
	}
	assert start + int(point.column) <= snapshot.text.len
	return start + int(point.column)
}

pub fn (snapshot &TextBufferSnapshot) line_len(row u32) u32 {
	start := snapshot.point_to_offset(Point{ row: row })
	mut end := start
	for end < snapshot.text.len && snapshot.text[end] != u8(10) { end++ }
	return u32(end - start)
}

pub fn (snapshot &TextBufferSnapshot) contains_str_at(offset int, text &string) bool {
	if offset < 0 || offset + text.len > snapshot.text.len { return false }
	for i in 0 .. text.len { if snapshot.text[offset + i] != (*text)[i] { return false } }
	return true
}
