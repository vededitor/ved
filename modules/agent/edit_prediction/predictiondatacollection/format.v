// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

pub fn exclusive_end_row(point Point) u32 {
	return if point.column == 0 { point.row } else { point.row + 1 }
}

pub fn row_start_or_max(snapshot &BufferSnapshot, row u32) Point {
	maximum := snapshot.max_point()
	return if row >= maximum.row { maximum } else { Point{ row: row, column: 0 } }
}

pub fn compute_cursor_excerpt(snapshot &BufferSnapshot, anchor Anchor, host &Host) (string, uint, PointRange) {
	cursor_offset := host.anchor_to_offset(anchor, snapshot)
	excerpt := host.cursor_excerpt(snapshot, cursor_offset)
	syntax := host.syntax_ranges(snapshot, cursor_offset, &excerpt.offsets)
	text := snapshot.text_for_range(excerpt.points)
	ranges := host.editable_and_context_ranges(&text, excerpt.cursor_offset, &syntax, 100, 50)
	context := text[int(ranges.context.start)..int(ranges.context.end)].clone()
	cursor := if excerpt.cursor_offset >= ranges.context.start {
		excerpt.cursor_offset - ranges.context.start
	} else {
		uint(0)
	}
	return context, cursor, PointRange{
		start: snapshot.offset_to_point(excerpt.offsets.start + ranges.context.start)
		end:   snapshot.offset_to_point(excerpt.offsets.start + ranges.context.end)
	}
}

fn unicode_space(value rune) bool {
	return (value >= 0x09 && value <= 0x0d) || value == 0x20 || value == 0x85 || value == 0xa0
		|| value == 0x1680 || (value >= 0x2000 && value <= 0x200a) || value == 0x2028
		|| value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}

pub fn format_cursor_excerpt(excerpt &string, cursor_offset uint, line_comment_prefix &string) string {
	assert cursor_offset <= uint(excerpt.len)
	assert cursor_offset == uint(excerpt.len) || ((*excerpt)[int(cursor_offset)] & 0xc0) != 0x80
	mut line_start := 0
	for i in 0 .. int(cursor_offset) { if (*excerpt)[i] == `\n` { line_start = i + 1 } }
	mut line_end := excerpt.len
	for i in line_start .. excerpt.len {
		if (*excerpt)[i] == `\n` {
			line_end = i + 1
			break
		}
	}
	line := (*excerpt)[line_start..line_end]
	mut indent_bytes := 0
	for value in line.runes() {
		if !unicode_space(value) { break }
		indent_bytes += value.str().len
	}
	indent := line[..indent_bytes]
	column := int(cursor_offset) - line_start
	mut marker := ''
	if column < line_comment_prefix.len {
		marker += ' '.repeat(column)
		marker += '${*line_comment_prefix} <${cursor_position_marker}'
	} else {
		if column >= indent.len + line_comment_prefix.len { marker += indent }
		marker += *line_comment_prefix
		for marker.len < column { marker += ' ' }
		marker += '^${cursor_position_marker}'
	}
	mut result := (*excerpt)[..line_end].clone()
	if !result.ends_with('\n') { result += '\n' }
	result += marker
	if line_end < excerpt.len {
		result += '\n'
		result += (*excerpt)[line_end..]
	}
	return result
}
