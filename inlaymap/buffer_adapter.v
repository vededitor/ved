// SPDX-License-Identifier: GPL-3.0-or-later
module inlaymap

import sync.arc

// ResolvedAnchor is supplied by the future MultiBuffer/CRDT integration. The host
// must preserve anchor ordering across snapshots, including invalid anchors.
pub struct ResolvedAnchor {
pub:
	offset int
	valid  bool = true
}

pub struct RowInfo {
pub:
	buffer_row       ?int
	buffer_id        u64
	excerpt_id       u64
	is_excerpt_start bool
	is_excerpt_end   bool
}

pub struct BufferData {
pub:
	text                          string
	edit_count                    u64
	non_text_state_update_count   u64
	trailing_excerpt_update_count u64
	anchors                       map[u64]ResolvedAnchor
	rows                          []RowInfo
	styled_spans                  []StyledSpan
}

pub struct BufferSnapshot implements Drop {
mut:
	data arc.Arc[BufferData]
}

// BufferSnapshot owns an Arc to the materialized host snapshot. The construction
// consumes the host data; cloning retains the exact immutable snapshot.
pub fn buffer_snapshot(data BufferData) BufferSnapshot { return BufferSnapshot{arc.new(data)} }

pub fn (buffer &BufferSnapshot) clone() BufferSnapshot {
	return BufferSnapshot{buffer.data.clone()}
}

fn (buffer &'a BufferSnapshot) data['a]() &'a BufferData { return buffer.data.get() }

pub fn (buffer &BufferSnapshot) len() int { return buffer.data.get().text.len }

pub fn (buffer &BufferSnapshot) text_summary() TextSummary {
	return summarize(&buffer.data.get().text)
}

pub fn (buffer &BufferSnapshot) max_point() Point { return buffer.text_summary().lines }

pub fn (buffer &BufferSnapshot) text_summary_for_range(range OffsetRange) TextSummary {
	assert range.start >= 0 && range.end >= range.start && range.end <= buffer.len()
	return summarize_range(&buffer.data.get().text, range)
}

pub fn (buffer &BufferSnapshot) offset_to_point(offset int) Point {
	return offset_to_point(&buffer.data.get().text, offset)
}

pub fn (buffer &BufferSnapshot) point_to_offset(point Point) int {
	return point_to_offset(&buffer.data.get().text, point)
}

pub fn (buffer &BufferSnapshot) clip_point(point Point, bias Bias) Point {
	return clip_text_point(&buffer.data.get().text, point, bias)
}

pub fn (buffer &BufferSnapshot) row_info(row int) RowInfo {
	if row < buffer.data.get().rows.len { return buffer.data.get().rows[row] }
	return RowInfo{ buffer_row: row }
}

pub fn (buffer &BufferSnapshot) resolve(anchor Anchor) ResolvedAnchor {
	if anchor.id == 0 {
		return ResolvedAnchor{min(max(anchor.offset, 0), buffer.len()), anchor.valid}
	}
	return buffer.data.get().anchors[anchor.id] or { ResolvedAnchor{min(max(anchor.offset, 0), buffer.len()), false} }
}

fn summarize(text &string) TextSummary { return summarize_range(text, OffsetRange{0, text.len}) }

fn summarize_range(text &string, range OffsetRange) TextSummary {
	mut row := 0
	mut column := 0
	mut chars := 0
	mut total_chars := 0
	mut utf16 := 0
	mut column_utf16 := 0
	mut first := 0
	mut longest_row := 0
	mut longest_chars := 0
	for i in range.start .. range.end {
		if (*text)[i] & 0xc0 != 0x80 {
			total_chars++
			width := if (*text)[i] >= 0xf0 { 2 } else { 1 }
			utf16 += width
			column_utf16 += width
		}
		if (*text)[i] == `\n` {
			if row == 0 { first = chars }
			if chars > longest_chars {
				longest_row = row
				longest_chars = chars
			}
			row++
			column = 0
			chars = 0
			column_utf16 = 0
		} else {
			column++
			if (*text)[i] & 0xc0 != 0x80 { chars++ }
		}
	}
	if row == 0 { first = chars }
	if chars > longest_chars {
		longest_row = row
		longest_chars = chars
	}
	return TextSummary{ len: range.end - range.start, chars: total_chars, len_utf16: utf16, lines: Point{row, column}, first_line_chars: first, last_line_chars: chars, last_line_len_utf16: column_utf16, longest_row: longest_row, longest_row_chars: longest_chars }
}

fn offset_to_point(text &string, offset int) Point {
	assert offset >= 0 && offset <= text.len
	mut row := 0
	mut column := 0
	for i in 0 .. offset {
		if (*text)[i] == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{row, column}
}

fn point_to_offset(text &string, point Point) int {
	mut row := 0
	mut start := 0
	for i in 0 .. text.len {
		if row == point.row {
			mut end := i
			for end < text.len && (*text)[end] != `\n` { end++ }
			return min(i + max(0, point.column), end)
		}
		if (*text)[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return if row == point.row { min(start + max(0, point.column), text.len) } else { text.len }
}

fn ceil_char_boundary(text &string, offset int) int {
	mut result := min(max(offset, 0), text.len)
	for result < text.len && (*text)[result] & 0xc0 == 0x80 { result++ }
	return result
}

fn floor_char_boundary(text &string, offset int) int {
	mut result := min(max(offset, 0), text.len)
	for result > 0 && result < text.len && (*text)[result] & 0xc0 == 0x80 { result-- }
	return result
}

fn clip_text_point(text &string, point Point, bias Bias) Point {
	mut offset := point_to_offset(text, point)
	offset = if bias == .left {
		floor_char_boundary(text, offset)
	} else {
		ceil_char_boundary(text, offset)
	}
	return offset_to_point(text, offset)
}

fn anchor_compare(buffer &BufferSnapshot, first Anchor, second Anchor) int {
	a := buffer.resolve(first).offset
	b := buffer.resolve(second).offset
	if a != b { return if a < b { -1 } else { 1 } }
	return if first.bias == second.bias {
		0
	} else if first.bias == .left {
		-1
	} else {
		1
	}
}

@[markused]
pub fn (mut buffer BufferSnapshot) drop() { buffer.data.drop() }
