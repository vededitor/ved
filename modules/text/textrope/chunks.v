// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete sibling chunk operations required by rope.rs; production u128 masks.
module textrope

import encoding.utf8

pub const max_base = 128
pub const min_base = 64

pub struct Bitmap implements Copy {
pub mut:
	low  u64
	high u64
}

pub fn (bits &Bitmap) bit(index int) bool {
	if index < 0 || index >= 128 { return false }
	return if index < 64 {
		bits.low & (u64(1) << index) != 0
	} else {
		bits.high & (u64(1) << (index - 64)) != 0
	}
}

fn (mut bits Bitmap) set(index int) {
	assert index >= 0 && index < 128
	if index < 64 { bits.low |= u64(1) << index } else { bits.high |= u64(1) << (index - 64) }
}

pub fn (bits &Bitmap) shifted_right(shift int) Bitmap {
	assert shift >= 0
	if shift >= 128 { return Bitmap{} }
	if shift >= 64 { return Bitmap{ low: bits.high >> (shift - 64) } }
	if shift == 0 { return *bits }
	return Bitmap{ low: (bits.low >> shift) | (bits.high << (64 - shift)), high: bits.high >> shift }
}

pub struct Chunk implements Owned, IClone, Drop {
pub:
	text        string
	chars       Bitmap
	chars_utf16 Bitmap
	tabs        Bitmap
	newlines    Bitmap
}

pub fn new_chunk(text &string) Chunk {
	assert text.len <= max_base
	assert utf8.validate_str(*text), 'textrope requires valid UTF-8, as Rust str does'
	mut chars := Bitmap{}
	mut units := Bitmap{}
	mut tabs := Bitmap{}
	mut newlines := Bitmap{}
	for i, b in text.bytes() {
		if b & 0xc0 != 0x80 {
			chars.set(i)
			units.set(i)
		}
		if b >= 240 { units.set(i + 1) }
		if b == `\t` { tabs.set(i) }
		if b == `\n` { newlines.set(i) }
	}
	return Chunk{ text: text.clone(), chars: chars, chars_utf16: units, tabs: tabs, newlines: newlines }
}

@[markused]
pub fn (mut chunk Chunk) drop() {
	unsafe { chunk.text.free() }
}

pub fn (chunk &'a Chunk) borrowed_text['a]() &'a string { return &chunk.text }

pub fn (chunk &Chunk) is_char_boundary(offset int) bool { return boundary(&chunk.text, offset) }

pub fn (chunk &Chunk) slice(range ByteRange) Chunk {
	if range.start == max_base {
		empty := ''
		return new_chunk(&empty)
	}
	mut start := range.start
	mut end := range.end
	if !boundary(&chunk.text, start) {
		boundary_error(&chunk.text, start, false)
		start = ceil_boundary(&chunk.text, start)
	}
	if !boundary(&chunk.text, end) {
		boundary_error(&chunk.text, end, false)
		end = if end < start { start } else { floor_boundary(&chunk.text, end) }
	}
	assert start <= end
	text := chunk.text[start..end]
	return new_chunk(&text)
}

fn boundary(text &string, offset int) bool {
	return offset >= 0 && offset <= text.len && (offset == text.len || (*text)[offset] & 0xc0 != 0x80)
}

fn floor_boundary(text &string, offset int) int {
	mut index := minimum(maximum(offset, 0), text.len)
	for !boundary(text, index) { index-- }
	return index
}

fn ceil_boundary(text &string, offset int) int {
	mut index := minimum(maximum(offset, 0), text.len)
	for !boundary(text, index) { index++ }
	return index
}

fn boundary_error(text &string, offset int, should_panic bool) {
	message := if offset < 0 || offset > text.len {
		'byte index ${offset} is out of bounds of string (length: ${text.len})'
	} else {
		'byte index ${offset} is not a char boundary'
	}
	if should_panic { panic(message) } else { eprintln(message) }
}

fn coordinate_error(message string) {
	$if debug {
		panic(message)
	} $else {
		eprintln(message)
	}
}

fn (chunk &Chunk) offset_to_utf16(offset int) OffsetUtf16 {
	mut count := 0
	for i in 0 .. minimum(offset, max_base) { if chunk.chars_utf16.bit(i) { count++ } }
	return OffsetUtf16{count}
}

fn (chunk &Chunk) utf16_to_offset(target OffsetUtf16) int {
	if target.value == 0 { return 0 }
	mut count := 0
	for i in 0 .. chunk.text.len {
		if chunk.chars_utf16.bit(i) {
			count++
			if count == target.value {
				mut result := i + 1
				for result < chunk.text.len && !chunk.chars_utf16.bit(result) { result++ }
				return result
			}
		}
	}
	return chunk.text.len
}

fn (chunk &Chunk) offset_to_point(offset int) Point {
	mut row := u32(0)
	mut line_start := 0
	for i in 0 .. minimum(offset, chunk.text.len) {
		if chunk.newlines.bit(i) {
			row++
			line_start = i + 1
		}
	}
	return Point{row, u32(offset - line_start)}
}

fn (chunk &Chunk) offset_to_point_utf16(offset int) PointUtf16 {
	p := chunk.offset_to_point(offset)
	before := chunk.offset_to_utf16(offset - int(p.column)).value
	return PointUtf16{p.row, u32(chunk.offset_to_utf16(offset).value - before)}
}

fn (chunk &Chunk) row_range(row u32) ByteRange {
	mut current := u32(0)
	mut start := 0
	for i, b in chunk.text.bytes() {
		if b != `\n` { continue }
		if current == row { return ByteRange{start, i} }
		current++
		start = i + 1
	}
	return ByteRange{start, chunk.text.len}
}

fn (chunk &Chunk) point_to_offset(p Point) int {
	max_point := chunk.summary().text.lines
	if p.row > max_point.row {
		coordinate_error('point extends beyond chunk rows')
		return chunk.text.len
	}
	range := chunk.row_range(p.row)
	if p.column > u32(range.end - range.start) {
		coordinate_error('point extends beyond chunk row')
		return range.end
	}
	return range.start + int(p.column)
}

fn (chunk &Chunk) utf16_point_to_offset(p PointUtf16, clip bool) int {
	if p.row > chunk.summary().text.lines.row {
		if !clip { coordinate_error('UTF-16 point extends beyond chunk rows') }
		return chunk.text.len
	}
	range := chunk.row_range(p.row)
	mut line := chunk.slice(range)
	defer { line.drop() }
	if p.column > u32(line.summary().text.len_utf16.value) {
		if !clip { coordinate_error('UTF-16 point extends beyond chunk row') }
		return range.end
	}
	mut offset := range.start + line.utf16_to_offset(OffsetUtf16{int(p.column)})
	if !boundary(&chunk.text, offset) {
		offset = floor_boundary(&chunk.text, offset)
		if !clip { coordinate_error('UTF-16 point is within a character') }
	}
	return offset
}

fn (chunk &Chunk) clip_point(p Point, bias Bias) Point {
	max_point := chunk.summary().text.lines
	if p.row > max_point.row { return max_point }
	range := chunk.row_range(p.row)
	text := chunk.text[range.start..range.end]
	if p.column == 0 { return p }
	if p.column >= u32(text.len) { return Point{p.row, u32(text.len)} }
	column := int(p.column)
	if text[column - 1] < 128 && text[column] < 128 { return p }
	boundaries := grapheme_boundaries(&text)
	mut previous := 0
	for next in boundaries {
		if next == column { return p }
		if next > column { return Point{p.row, u32(if bias == .left { previous } else { next })} }
		previous = next
	}
	return Point{p.row, u32(text.len)}
}

fn (chunk &Chunk) clip_utf16(target OffsetUtf16, bias Bias) OffsetUtf16 {
	length := chunk.summary().text.len_utf16
	if target.value <= 0 { return OffsetUtf16{} }
	if target.value >= length.value { return length }
	offset := chunk.utf16_to_offset(target)
	clipped := if bias == .left {
		floor_boundary(&chunk.text, offset)
	} else {
		ceil_boundary(&chunk.text, offset)
	}
	return chunk.offset_to_utf16(clipped)
}

fn (chunk &Chunk) clip_point_utf16(p PointUtf16, bias Bias) PointUtf16 {
	max_point := chunk.summary().text.lines_utf16()
	if p.row > max_point.row { return max_point }
	mut line := chunk.slice(chunk.row_range(p.row))
	defer { line.drop() }
	column := line.clip_utf16(OffsetUtf16{int(p.column)}, bias)
	return PointUtf16{p.row, u32(column.value)}
}
