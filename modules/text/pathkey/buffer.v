// SPDX-License-Identifier: GPL-3.0-or-later
module pathkey

import sync.arc

// Immutable language::Buffer / Entity adapter. The text service supplies anchor
// relocation; shared snapshots and task captures use actual Arc ownership.
pub struct BufferSnapshot implements Owned, IClone {
pub:
	id             u64
	text           string
	file           []PathKey
	revision       u64
	status         BufferStatus
	anchor_offsets map[string]int
	line_offsets   []int
}

pub fn new_buffer(id u64, text string, file []PathKey) arc.Arc[BufferSnapshot] {
	mut offsets := [0]
	for i in 0 .. text.len { if text[i] == `\n` { offsets << i + 1 } }
	return arc.new(BufferSnapshot{ id: id, text: text, file: file, line_offsets: offsets })
}

pub fn for_buffer(buffer &arc.Arc[BufferSnapshot]) PathKey {
	snapshot := buffer.get()
	if snapshot.file.len > 0 { return snapshot.file[0].clone() }
	return new_path_key(none, snapshot.id.str())
}

fn (snapshot &BufferSnapshot) line_len(row u32) u32 {
	index := int(row)
	assert index >= 0 && index < snapshot.line_offsets.len
	end := if index + 1 < snapshot.line_offsets.len {
		snapshot.line_offsets[index + 1] - 1
	} else {
		snapshot.text.len
	}
	return u32(end - snapshot.line_offsets[index])
}

fn (snapshot &BufferSnapshot) max_point() Point {
	row := u32(snapshot.line_offsets.len - 1)
	return Point{ row: row, column: snapshot.line_len(row) }
}

fn (snapshot &BufferSnapshot) point_offset(point Point) int {
	assert point.row < u32(snapshot.line_offsets.len)
	return snapshot.line_offsets[int(point.row)] + int(point.column)
}

fn (snapshot &BufferSnapshot) anchor_offset(anchor TextAnchor) int {
	assert anchor.buffer_id == snapshot.id
	if relocated := snapshot.anchor_offsets['${anchor.generation}:${anchor.offset}:${int(anchor.bias)}'] {
		return relocated
	}
	return anchor.offset
}

fn (snapshot &BufferSnapshot) offset_point(offset int) Point {
	mut row := 0
	for row + 1 < snapshot.line_offsets.len && snapshot.line_offsets[row + 1] <= offset { row++ }
	return Point{ row: u32(row), column: u32(offset - snapshot.line_offsets[row]) }
}

fn to_offset[T](snapshot &BufferSnapshot, value T) int {
	$if T is Point {
		return snapshot.point_offset(value)
	} $else $if T is TextAnchor {
		return snapshot.anchor_offset(value)
	} $else $if T is int {
		return value
	} $else {
		$compile_error('excerpt positions must be Point, TextAnchor or int')
	}
}

fn anchored_range[T](snapshot &BufferSnapshot, range ExcerptRange[T]) ExcerptRange[TextAnchor] {
	return ExcerptRange[TextAnchor]{
		context: Range[TextAnchor]{
			start: TextAnchor{ buffer_id: snapshot.id, offset: to_offset(snapshot, range.context.start), generation: snapshot.revision, bias: .left }
			end:   TextAnchor{ buffer_id: snapshot.id, offset: to_offset(snapshot, range.context.end), generation: snapshot.revision, bias: .right }
		}
		primary: Range[TextAnchor]{
			start: TextAnchor{ buffer_id: snapshot.id, offset: to_offset(snapshot, range.primary.start), generation: snapshot.revision, bias: .left }
			end:   TextAnchor{ buffer_id: snapshot.id, offset: to_offset(snapshot, range.primary.end), generation: snapshot.revision, bias: .right }
		}
	}
}

fn point_range(snapshot &BufferSnapshot, range ExcerptRange[TextAnchor]) ExcerptRange[Point] {
	return ExcerptRange[Point]{
		context: Range[Point]{ start: snapshot.offset_point(snapshot.anchor_offset(range.context.start)), end: snapshot.offset_point(snapshot.anchor_offset(range.context.end)) }
		primary: Range[Point]{ start: snapshot.offset_point(snapshot.anchor_offset(range.primary.start)), end: snapshot.offset_point(snapshot.anchor_offset(range.primary.end)) }
	}
}

fn offset_range(snapshot &BufferSnapshot, range Range[TextAnchor]) Range[int] {
	return Range[int]{ start: snapshot.anchor_offset(range.start), end: snapshot.anchor_offset(range.end) }
}

fn boundary_char_lengths(snapshot &BufferSnapshot, start int, end int) (int, int) {
	if start == end { return 0, 0 }
	byte := snapshot.text[start]
	char_len := if byte < 0x80 {
		1
	} else if byte < 0xe0 {
		2
	} else if byte < 0xf0 {
		3
	} else {
		4
	}
	first := int_min(char_len, end - start)
	mut last_start := end - 1
	for last_start > start && snapshot.text[last_start] & 0xc0 == 0x80 { last_start-- }
	return first, int_min(end - last_start, end - start)
}

// These are executable adapters for sibling build_excerpt_ranges / merge helpers.
fn build_excerpt_ranges(ranges &[]Range[Point], line_count u32, snapshot &BufferSnapshot) []ExcerptRange[Point] {
	mut result := []ExcerptRange[Point]{}
	for range in ranges {
		end_row := u32_min(range.end.row + line_count, snapshot.max_point().row)
		result << ExcerptRange[Point]{
			context: Range[Point]{
				start: Point{ row: sat_sub(range.start.row, line_count) }
				end:   Point{ row: end_row, column: snapshot.line_len(end_row) }
			}
			primary: range
		}
	}
	return result
}

fn merge_excerpt_ranges(ranges &[]ExcerptRange[Point]) []ExcerptRange[Point] {
	mut ordered := ranges.clone()
	ordered.sort_with_compare(fn (a &ExcerptRange[Point], b &ExcerptRange[Point]) int {
		return a.context.start.compare(b.context.start)
	})
	mut result := []ExcerptRange[Point]{}
	for range in ordered {
		if result.len > 0 {
			last := result.len - 1
			if result[last].context.end.compare(range.context.start) >= 0
				|| result[last].context.end.row + 1 == range.context.start.row {
				if result[last].context.end.compare(range.context.end) < 0 {
					result[last].context.end = range.context.end
				}
				continue
			}
		}
		result << range
	}
	drop_owned(ordered)
	return result
}

fn (snapshot &BufferSnapshot) compare_anchors(a TextAnchor, b TextAnchor) int {
	// text::Anchor compares offsets directly when insertion timestamps match.
	// This also permits stale cross-buffer anchors with the same timestamp.
	left := if a.generation == b.generation { a.offset } else { snapshot.anchor_offset(a) }
	right := if a.generation == b.generation { b.offset } else { snapshot.anchor_offset(b) }
	if left < right { return -1 }
	if left > right { return 1 }
	if int(a.bias) < int(b.bias) { return -1 }
	if int(a.bias) > int(b.bias) { return 1 }
	return 0
}
