// SPDX-License-Identifier: GPL-3.0-or-later
module streamingdiff

// The rope sibling contract uses owned UTF-8 storage in this stand-in. Point
// columns and operation lengths count bytes; rune iteration handles characters.
pub struct Rope implements Owned, IClone {
pub:
	text string
}

pub struct Point {
pub:
	row    u32
	column u32
}

fn text_extent(text &string) Point {
	mut row := u32(0)
	mut column := u32(0)
	for i in 0 .. text.len {
		if (*text)[i] == u8(10) {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

fn point_add(a Point, b Point) Point {
	return Point{ row: a.row + b.row, column: if b.row > 0 { b.column } else { a.column + b.column } }
}

fn point_sub(a Point, b Point) Point {
	assert a.row > b.row || (a.row == b.row && a.column >= b.column)
	return Point{ row: a.row - b.row, column: if a.row > b.row {
		a.column
	} else {
		a.column - b.column
	} }
}

fn point_less(a Point, b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

pub fn (rope &Rope) max_point() Point { return text_extent(&rope.text) }

pub fn (rope &Rope) offset_to_point(offset int) Point {
	assert offset >= 0 && offset <= rope.text.len
	prefix := rope.text[..offset].clone()
	return text_extent(&prefix)
}

pub fn (rope &Rope) point_to_offset(point Point) int {
	mut row := u32(0)
	mut start := 0
	for row < point.row {
		assert start < rope.text.len
		if rope.text[start] == u8(10) { row++ }
		start++
	}
	assert start + int(point.column) <= rope.text.len
	return start + int(point.column)
}

pub fn (rope &Rope) line_len(row u32) u32 {
	start := rope.point_to_offset(Point{ row: row })
	mut end := start
	for end < rope.text.len && rope.text[end] != u8(10) { end++ }
	return u32(end - start)
}
