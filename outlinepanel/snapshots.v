// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

// UTF-8 byte columns are resolved against captured native text. Native CRDT
// identity and excerpt projection remain explicit snapshot contracts.
fn utf8_boundary(text &string, offset int) bool {
	return offset >= 0 && offset <= text.len && (offset == text.len || ((*text)[offset] & 0xc0) != 0x80)
}

fn clip_text_point(text &string, point TextPoint, bias Bias) TextPoint {
	mut row := if point.row < 0 { 0 } else { point.row }
	mut line_start := 0
	mut actual_row := 0
	for i, byte in text.bytes() {
		if actual_row == row { break }
		if byte == 10 {
			line_start = i + 1
			actual_row++
		}
	}
	row = actual_row
	mut line_end := line_start
	for line_end < text.len && (*text)[line_end] != 10 { line_end++ }
	mut column := if point.column < 0 { 0 } else { point.column }
	if column > line_end - line_start { column = line_end - line_start }
	mut offset := line_start + column
	if bias == .left {
		for offset > line_start && !utf8_boundary(text, offset) { offset-- }
	} else {
		for offset < line_end && !utf8_boundary(text, offset) { offset++ }
	}
	return TextPoint{ row: row, column: offset - line_start }
}

fn point_to_offset(text &string, point TextPoint) !int {
	if point.row < 0 || point.column < 0 { return error('negative native text point') }
	mut row := 0
	mut offset := 0
	for row < point.row && offset < text.len {
		if (*text)[offset] == 10 { row++ }
		offset++
	}
	if row != point.row { return error('native text point row outside snapshot') }
	mut end := offset
	for end < text.len && (*text)[end] != 10 { end++ }
	offset += point.column
	if offset > end || !utf8_boundary(text, offset) {
		return error('native text point is not a UTF-8 boundary')
	}
	return offset
}

fn snapshot_text_range(text &string, range OffsetRange) !string {
	if range.start < 0 || range.end < range.start || range.end > text.len
		|| !utf8_boundary(text, range.start) || !utf8_boundary(text, range.end) {
		return error('invalid UTF-8 snapshot range')
	}
	return (*text)[range.start..range.end]
}

pub fn (snapshot &MultiBufferSnapshot) buffer_for_id(id u64) ?BufferSnapshot {
	if buffer := snapshot.buffers[id] { return buffer.clone() }
	return none
}

pub fn (snapshot &MultiBufferSnapshot) anchor_to_buffer_anchor(anchor Anchor) ?Anchor {
	return snapshot.buffer_anchor_projections[anchor.key()] or { none }
}

pub fn (snapshot &MultiBufferSnapshot) anchor_in_buffer(anchor Anchor) ?Anchor {
	return snapshot.multi_anchor_projections[anchor.key()] or { none }
}

pub fn (snapshot &MultiBufferSnapshot) anchor_in_excerpt(anchor Anchor) ?Anchor {
	return snapshot.excerpt_anchor_projections[anchor.key()] or { none }
}

pub fn (snapshot &MultiBufferSnapshot) anchor_range_in_buffer(range AnchorRange) ?AnchorRange {
	return AnchorRange{ start: snapshot.anchor_in_buffer(range.start)?, end: snapshot.anchor_in_buffer(range.end)? }
}

pub fn (snapshot &MultiBufferSnapshot) excerpts_for_buffer(id u64) []ExcerptRange {
	return snapshot.excerpts.filter(it.context.start.buffer_id == id)
}

pub fn (p TextPoint) less_than(other TextPoint) bool {
	return p.row < other.row || (p.row == other.row && p.column < other.column)
}

pub fn (snapshot &BufferSnapshot) anchor_position(anchor Anchor) !AnchorPosition {
	return snapshot.anchor_positions[anchor.key()] or { return error('missing native anchor projection: ' + anchor.key()) }
}

pub fn (snapshot &BufferSnapshot) anchor_offset(anchor Anchor) !int {
	return snapshot.anchor_position(anchor)!.offset
}

pub fn (snapshot &BufferSnapshot) anchor_point(anchor Anchor) !TextPoint {
	return snapshot.anchor_position(anchor)!.point
}

pub fn (snapshot &BufferSnapshot) cmp_anchors(a Anchor, b Anchor) !int {
	if a == b { return 0 }
	left := snapshot.anchor_position(a)!.order
	right := snapshot.anchor_position(b)!.order
	return if left < right {
		-1
	} else if left > right {
		1
	} else {
		0
	}
}

pub fn (snapshot &BufferSnapshot) clip_point(point TextPoint, bias Bias) TextPoint {
	return clip_text_point(&snapshot.text, point, bias)
}

pub fn (snapshot &BufferSnapshot) point_offset(point TextPoint) !int {
	return point_to_offset(&snapshot.text, point)
}

pub fn (snapshot &BufferSnapshot) anchor_at_offset(offset int, bias Bias) !Anchor {
	if offset < 0 || offset > snapshot.text.len {
		return error('native anchor offset outside snapshot')
	}
	if bias == .left {
		return snapshot.anchors_before[offset] or { return error('missing native anchor-before result') }
	}
	return snapshot.anchors_after[offset] or { return error('missing native anchor-after result') }
}

pub fn (snapshot &BufferSnapshot) text_range(range OffsetRange) !string {
	return snapshot_text_range(&snapshot.text, range)
}

pub fn (snapshot &BufferSnapshot) chunks(range OffsetRange) ![]TextChunk {
	key := range.start.str() + ':' + range.end.str()
	if chunks := snapshot.chunks_by_range[key] { return chunks.clone() }
	return error('missing native syntax/diagnostic chunks')
}

pub fn (snapshot &MultiBufferSnapshot) anchor_position(anchor Anchor) !AnchorPosition {
	return snapshot.anchor_positions[anchor.key()] or { return error('missing native anchor projection: ' + anchor.key()) }
}

pub fn (snapshot &MultiBufferSnapshot) anchor_offset(anchor Anchor) !int {
	return snapshot.anchor_position(anchor)!.offset
}

pub fn (snapshot &MultiBufferSnapshot) anchor_point(anchor Anchor) !TextPoint {
	return snapshot.anchor_position(anchor)!.point
}

pub fn (snapshot &MultiBufferSnapshot) cmp_anchors(a Anchor, b Anchor) !int {
	if a == b { return 0 }
	left := snapshot.anchor_position(a)!.order
	right := snapshot.anchor_position(b)!.order
	return if left < right {
		-1
	} else if left > right {
		1
	} else {
		0
	}
}

pub fn (snapshot &MultiBufferSnapshot) clip_point(point TextPoint, bias Bias) TextPoint {
	return clip_text_point(&snapshot.text, point, bias)
}

pub fn (snapshot &MultiBufferSnapshot) point_offset(point TextPoint) !int {
	return point_to_offset(&snapshot.text, point)
}

pub fn (snapshot &MultiBufferSnapshot) anchor_at_offset(offset int, bias Bias) !Anchor {
	if offset < 0 || offset > snapshot.text.len {
		return error('native anchor offset outside snapshot')
	}
	if bias == .left {
		return snapshot.anchors_before[offset] or { return error('missing native anchor-before result') }
	}
	return snapshot.anchors_after[offset] or { return error('missing native anchor-after result') }
}

pub fn (snapshot &MultiBufferSnapshot) text_range(range OffsetRange) !string {
	return snapshot_text_range(&snapshot.text, range)
}

pub fn (snapshot &MultiBufferSnapshot) chunks(range OffsetRange) ![]TextChunk {
	key := range.start.str() + ':' + range.end.str()
	if chunks := snapshot.chunks_by_range[key] { return chunks.clone() }
	return error('missing native syntax/diagnostic chunks')
}
