// SPDX-License-Identifier: GPL-3.0-or-later
module ropechunk

pub fn (slice &ChunkSlice['a]) into_chunk['a]() Chunk {
	return Chunk{
		text:         slice.text.clone()
		char_bits:    slice.char_bits
		utf16_bits:   slice.utf16_bits
		newline_bits: slice.newline_bits
		tab_bits:     slice.tab_bits
	}
}

pub fn (slice &ChunkSlice['a]) is_empty['a]() bool { return slice.text.len == 0 }

pub fn (slice &ChunkSlice['a]) is_char_boundary['a](offset int) bool {
	return slice.char_bits.bit(offset) || offset == slice.text.len
}

pub fn (slice &ChunkSlice['a]) text['a]() &'a string {
	return slice.text
}

pub fn (split &SplitResult['a]) left['a]() ChunkSlice['a] {
	return ChunkSlice['a]{
		owner:        split.owner
		text:         split.left_part.text
		char_bits:    split.left_part.char_bits
		utf16_bits:   split.left_part.utf16_bits
		newline_bits: split.left_part.newline_bits
		tab_bits:     split.left_part.tab_bits
	}
}

pub fn (split &SplitResult['a]) right['a]() ChunkSlice['a] {
	return ChunkSlice['a]{
		owner:        split.owner
		text:         split.right_part.text
		char_bits:    split.right_part.char_bits
		utf16_bits:   split.right_part.utf16_bits
		newline_bits: split.right_part.newline_bits
		tab_bits:     split.right_part.tab_bits
	}
}

pub fn (slice &ChunkSlice['a]) split_at['a](mid int) SplitResult['a] {
	if mid == max_base {
		return SplitResult['a]{
			owner:      slice.owner
			left_part:  ChunkSlice['a]{ owner: slice.owner, text: slice.text, char_bits: slice.char_bits, utf16_bits: slice.utf16_bits, newline_bits: slice.newline_bits, tab_bits: slice.tab_bits }
			right_part: ChunkSlice['a]{ owner: slice.owner, text: &slice.text[slice.text.len..] }
		}
	}
	assert mid >= 0 && mid <= slice.text.len
	slice.assert_char_boundary(mid, true)
	mask := saturating_shl_mask(u32(mid))
	return SplitResult['a]{
		owner:      slice.owner
		left_part:  ChunkSlice['a]{
			owner:        slice.owner
			char_bits:    slice.char_bits.and_bits(mask)
			utf16_bits:   slice.utf16_bits.and_bits(mask)
			newline_bits: slice.newline_bits.and_bits(mask)
			tab_bits:     slice.tab_bits.and_bits(mask)
			text:         &slice.text[..mid]
		}
		right_part: ChunkSlice['a]{
			owner:        slice.owner
			char_bits:    slice.char_bits.shr(u32(mid))
			utf16_bits:   slice.utf16_bits.shr(u32(mid))
			newline_bits: slice.newline_bits.shr(u32(mid))
			tab_bits:     slice.tab_bits.shr(u32(mid))
			text:         &slice.text[mid..]
		}
	}
}

pub fn (slice &ChunkSlice['a]) slice['a](range ByteRange) ChunkSlice['a] {
	if range.start == max_base {
		return ChunkSlice['a]{ owner: slice.owner, text: &slice.text[slice.text.len..] }
	}
	mut start := range.start
	mut end := range.end
	if !slice.assert_char_boundary(start, false) { start = ceil_boundary(slice.text, start) }
	if !slice.assert_char_boundary(end, false) {
		end = if end < start { start } else { floor_boundary(slice.text, end) }
	}
	assert start >= 0 && start <= end && end <= slice.text.len
	mask := saturating_shl_mask(u32(end))
	return ChunkSlice['a]{
		owner:        slice.owner
		char_bits:    slice.char_bits.and_bits(mask).shr(u32(start))
		utf16_bits:   slice.utf16_bits.and_bits(mask).shr(u32(start))
		newline_bits: slice.newline_bits.and_bits(mask).shr(u32(start))
		tab_bits:     slice.tab_bits.and_bits(mask).shr(u32(start))
		text:         &slice.text[start..end]
	}
}

pub fn (slice &ChunkSlice['a]) text_summary['a]() TextSummary {
	mut chars := CharacterCount{}
	row, row_chars := slice.longest_row(mut chars)
	return TextSummary{
		len:                 slice.len()
		chars:               chars.value
		len_utf16:           slice.len_utf16()
		lines:               slice.lines()
		first_line_chars:    slice.first_line_chars()
		last_line_chars:     slice.last_line_chars()
		last_line_len_utf16: slice.last_line_len_utf16()
		longest_row:         row
		longest_row_chars:   row_chars
	}
}

pub fn (slice &ChunkSlice['a]) len['a]() int { return slice.text.len }

pub fn (slice &ChunkSlice['a]) len_utf16['a]() OffsetUtf16 {
	return OffsetUtf16{ value: int(slice.utf16_bits.count_ones()) }
}

pub fn (slice &ChunkSlice['a]) lines['a]() Point {
	return Point{
		row:    slice.newline_bits.count_ones()
		column: slice.newline_bits.leading_zeros() - u32(mask_bits - slice.text.len)
	}
}

pub fn (slice &ChunkSlice['a]) first_line_chars['a]() u32 {
	return slice.char_bits.and_bits(saturating_shl_mask(slice.newline_bits.trailing_zeros())).count_ones()
}

pub fn (slice &ChunkSlice['a]) last_line_chars['a]() u32 {
	return slice.char_bits.and_bits(saturating_shr_mask(slice.newline_bits.leading_zeros())).count_ones()
}

pub fn (slice &ChunkSlice['a]) last_line_len_utf16['a]() u32 {
	return slice.utf16_bits.and_bits(saturating_shr_mask(slice.newline_bits.leading_zeros())).count_ones()
}

pub fn (slice &ChunkSlice['a]) longest_row['a](mut total_chars CharacterCount) (u32, u32) {
	mut chars := slice.char_bits
	mut newlines := slice.newline_bits
	total_chars.value = 0
	mut row := u32(0)
	mut longest_row := u32(0)
	mut longest_chars := u32(0)
	for newlines != Bitmap{} {
		index := newlines.trailing_zeros()
		row_chars := chars.and_bits(saturating_shl_mask(index)).count_ones()
		total_chars.value += int(row_chars)
		if row_chars > longest_chars {
			longest_row = row
			longest_chars = row_chars
		}
		newlines = newlines.shr(index).shr(1)
		chars = chars.shr(index).shr(1)
		row++
		total_chars.value++
	}
	row_chars := chars.count_ones()
	total_chars.value += int(row_chars)
	return if row_chars > longest_chars { row } else { longest_row }, if row_chars > longest_chars {
		row_chars
	} else {
		longest_chars
	}
}

pub fn (slice &ChunkSlice['a]) offset_to_point['a](offset int) Point {
	mask := saturating_shl_mask(u32(offset))
	newlines := slice.newline_bits.and_bits(mask)
	newline_index := mask_bits - int(newlines.leading_zeros())
	return Point{ row: newlines.count_ones(), column: u32(offset - newline_index) }
}

pub fn (slice &ChunkSlice['a]) point_to_offset['a](point Point) int {
	if point.row > slice.lines().row {
		debug_coordinate_error('point ${point} extends beyond rows for string ${debug_text(slice.text)}')
		return slice.len()
	}
	row := slice.offset_range_for_row(point.row)
	if point.column > u32(row.end - row.start) {
		debug_coordinate_error('point ${point} extends beyond row for string ${debug_text(slice.text)}')
		return row.end
	}
	return row.start + int(point.column)
}

pub fn (slice &ChunkSlice['a]) assert_char_boundary['a](offset int, always_panic bool) bool {
	if slice.is_char_boundary(offset) { return true }
	if always_panic { panic_char_boundary(slice.text, offset) }
	log_err_char_boundary(slice.text, offset)
	return false
}

pub fn (slice &ChunkSlice['a]) floor_char_boundary['a](index int) int {
	return floor_boundary(slice.text, index)
}

pub fn (slice &ChunkSlice['a]) point_to_offset_utf16['a](point Point) OffsetUtf16 {
	if point.row > slice.lines().row {
		debug_coordinate_error('point ${point} extends beyond rows for string ${debug_text(slice.text)}')
		return slice.len_utf16()
	}
	return slice.offset_to_offset_utf16(slice.point_to_offset(point))
}

pub fn (slice &ChunkSlice['a]) offset_to_offset_utf16['a](offset int) OffsetUtf16 {
	return OffsetUtf16{ value: int(slice.utf16_bits.and_bits(saturating_shl_mask(u32(offset))).count_ones()) }
}

pub fn (slice &ChunkSlice['a]) offset_utf16_to_offset['a](target OffsetUtf16) int {
	if target.value == 0 { return 0 }
	index := nth_set_bit(slice.utf16_bits, target.value) + 1
	if index == max_base { return max_base }
	additional := int_min(int(slice.utf16_bits.shr(u32(index)).trailing_zeros()), slice.text.len - index)
	return index + additional
}

pub fn (slice &ChunkSlice['a]) offset_to_point_utf16['a](offset int) PointUtf16 {
	mask := saturating_shl_mask(u32(offset))
	newlines := slice.newline_bits.and_bits(mask)
	index := u32(mask_bits) - newlines.leading_zeros()
	column := if index == u32(max_base) {
		u32(0)
	} else {
		slice.utf16_bits.and_bits(mask).shr(index).count_ones()
	}
	return PointUtf16{ row: newlines.count_ones(), column: column }
}

pub fn (slice &ChunkSlice['a]) point_to_point_utf16['a](point Point) PointUtf16 {
	return slice.offset_to_point_utf16(slice.point_to_offset(point))
}

pub fn (slice &ChunkSlice['a]) point_utf16_to_offset['a](point PointUtf16, clip bool) int {
	if point.row > slice.lines().row {
		if !clip {
			debug_coordinate_error("point ${point} is beyond this chunk's extent ${debug_text(slice.text)}")
		}
		return slice.len()
	}
	row := slice.offset_range_for_row(point.row)
	line := slice.slice(row)
	if point.column > line.last_line_len_utf16() {
		if !clip {
			debug_coordinate_error('point ${point} is beyond the end of the line in chunk ${debug_text(slice.text)}')
		}
		return row.end
	}
	mut offset := row.start
	if point.column > 0 {
		offset += line.offset_utf16_to_offset(OffsetUtf16{ value: int(point.column) })
		if !is_boundary(slice.text, offset) {
			offset--
			for !is_boundary(slice.text, offset) { offset-- }
			if !clip {
				debug_coordinate_error('point ${point} is within character in chunk ${debug_text(slice.text)}')
			}
		}
	}
	return offset
}

pub fn (slice &ChunkSlice['a]) unclipped_point_utf16_to_point['a](point Unclipped[PointUtf16]) Point {
	max_point := slice.lines()
	if point.value.row > max_point.row { return max_point }
	line := slice.slice(slice.offset_range_for_row(point.value.row))
	if point.value.column == 0 { return Point{ row: point.value.row } }
	if point.value.column >= u32(line.len_utf16().value) {
		return Point{ row: point.value.row, column: u32(line.len()) }
	}
	mut column := line.offset_utf16_to_offset(OffsetUtf16{ value: int(point.value.column) })
	for !is_boundary(line.text, column) { column-- }
	return Point{ row: point.value.row, column: u32(column) }
}

pub fn (slice &ChunkSlice['a]) clip_point['a](point Point, bias Bias) Point {
	return slice.clip_point_with_boundary(point, bias, v_grapheme_boundary)
}

// The unicode-segmentation service can provide its exact boundary predicate.
pub fn (slice &ChunkSlice['a]) clip_point_with_boundary['a](point Point, bias Bias, boundary GraphemeBoundary) Point {
	max_point := slice.lines()
	if point.row > max_point.row { return max_point }
	line := slice.slice(slice.offset_range_for_row(point.row))
	if point.column == 0 { return point }
	if point.column >= u32(line.len()) { return Point{ row: point.row, column: u32(line.len()) } }
	mut column := int(point.column)
	if (*line.text)[column - 1] < 128 && (*line.text)[column] < 128 {
		return Point{ row: point.row, column: u32(column) }
	}
	for {
		if line.is_char_boundary(column) && boundary(line.text, column) { break }
		if bias == .left { column-- } else { column++ }
	}
	return Point{ row: point.row, column: u32(column) }
}

pub fn (slice &ChunkSlice['a]) clip_point_utf16['a](point Unclipped[PointUtf16], bias Bias) PointUtf16 {
	max_point := slice.lines()
	if point.value.row > max_point.row {
		return PointUtf16{ row: max_point.row, column: slice.last_line_len_utf16() }
	}
	line := slice.slice(slice.offset_range_for_row(point.value.row))
	column := line.clip_offset_utf16(OffsetUtf16{ value: int(point.value.column) }, bias)
	return PointUtf16{ row: point.value.row, column: u32(column.value) }
}

pub fn (slice &ChunkSlice['a]) clip_offset_utf16['a](target OffsetUtf16, bias Bias) OffsetUtf16 {
	if target.value == 0 { return OffsetUtf16{} }
	if target.value >= slice.len_utf16().value { return slice.len_utf16() }
	mut offset := slice.offset_utf16_to_offset(target)
	for !is_boundary(slice.text, offset) {
		if bias == .left { offset-- } else { offset++ }
	}
	return slice.offset_to_offset_utf16(offset)
}

fn (slice &ChunkSlice['a]) offset_range_for_row['a](row u32) ByteRange {
	start := if row > 0 { nth_set_bit(slice.newline_bits, int(row)) + 1 } else { 0 }
	length := if start == max_base {
		0
	} else {
		int_min(int(slice.newline_bits.shr(u32(start)).trailing_zeros()), slice.text.len - start)
	}
	return ByteRange{ start: start, end: start + length }
}

pub fn (slice &ChunkSlice['a]) tabs['a]() Tabs {
	return Tabs{ tab_bits: slice.tab_bits, char_bits: slice.char_bits }
}

pub fn (mut tabs Tabs) next() ?TabPosition {
	if tabs.tab_bits == Bitmap{} { return none }
	index := tabs.tab_bits.trailing_zeros()
	chars_mask := saturating_shl_mask(index)
	position := TabPosition{ byte_offset: int(index), char_offset: int(tabs.char_bits.and_bits(chars_mask).count_ones()) }
	// Tabs occupy one byte, so the tab and byte offsets coincide.
	tabs.tab_bits = tabs.tab_bits.xor_bits(Bitmap{ low: 1 }.shl(index))
	return position
}
