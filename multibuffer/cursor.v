// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

pub enum DimensionKind {
	offset
	offset_utf16
	point
	point_utf16
}

pub struct DimensionValue {
pub:
	kind   DimensionKind
	offset int
	point  Point
}

pub struct DimensionPair {
pub mut:
	key   DimensionValue
	value ?DimensionValue
}

pub struct DiffTransforms {
pub mut:
	output_dimension  DimensionValue
	excerpt_dimension DimensionValue
}

pub fn dimension_from_summary(summary MBTextSummary, kind DimensionKind) DimensionValue {
	return match kind {
		.offset { DimensionValue{ kind: kind, offset: summary.len } }
		.offset_utf16 { DimensionValue{ kind: kind, offset: summary.len_utf16 } }
		.point { DimensionValue{ kind: kind, point: summary.lines } }
		.point_utf16 { DimensionValue{ kind: kind, point: summary.lines_utf16().point() } }
	}
}

pub fn (a DimensionValue) cmp(b DimensionValue) int {
	assert a.kind == b.kind
	return if a.kind in [.point, .point_utf16] {
		a.point.cmp(b.point)
	} else {
		compare_int(a.offset, b.offset)
	}
}

pub fn (a DimensionValue) add(b DimensionValue) DimensionValue {
	assert a.kind == b.kind
	return DimensionValue{ kind: a.kind, offset: a.offset + b.offset, point: a.point.add(b.point) }
}

pub fn (a DimensionValue) sub(b DimensionValue) DimensionValue {
	assert a.kind == b.kind
	return DimensionValue{ kind: a.kind, offset: a.offset - b.offset, point: a.point.sub(b.point) }
}

pub fn (a DimensionValue) saturating_sub(b DimensionValue) DimensionValue {
	return if a.cmp(b) > 0 { a.sub(b) } else { DimensionValue{ kind: a.kind } }
}

pub fn (a DimensionValue) add_text_dim(b DimensionValue) DimensionValue { return a.add(b) }

pub fn (a DimensionValue) add_mb_text_summary(summary MBTextSummary) DimensionValue {
	return a.add(dimension_from_summary(summary, a.kind))
}

pub fn dimension_pair_from_summary(summary MBTextSummary, key DimensionKind, value DimensionKind) DimensionPair {
	return DimensionPair{ key: dimension_from_summary(summary, key), value: dimension_from_summary(summary, value) }
}

pub fn (mut pair DimensionPair) add_text_dim(other DimensionPair) {
	pair.key = pair.key.add(other.key)
	if current := pair.value {
		if value := other.value { pair.value = current.add(value) }
	}
}

pub fn (mut pair DimensionPair) add_mb_text_summary(summary MBTextSummary) {
	pair.key = pair.key.add_mb_text_summary(summary)
	if value := pair.value { pair.value = value.add_mb_text_summary(summary) }
}

pub fn (mut dimensions DiffTransforms) add_summary(summary DiffTransformSummary) {
	dimensions.output_dimension = dimensions.output_dimension.add_mb_text_summary(summary.output)
	dimensions.excerpt_dimension = dimensions.excerpt_dimension.add_mb_text_summary(summary.input)
}

fn (snapshot &MultiBufferSnapshot) transform_prefix(index int) DiffTransformSummary {
	mut result := DiffTransformSummary{}
	for i in 0 .. clamp_int(index, 0, snapshot.diff_transforms.len) {
		result.add_summary(snapshot.diff_transforms[i].summary())
	}
	return result
}

fn (snapshot &MultiBufferSnapshot) excerpt_prefix(index int) MBTextSummary {
	mut result := MBTextSummary{}
	for i in 0 .. clamp_int(index, 0, snapshot.excerpts.len) {
		result.add_assign(snapshot.excerpts[i].summary().text)
	}
	return result
}

fn (snapshot &MultiBufferSnapshot) transform_seek(position DimensionValue, bias Bias, input bool) int {
	mut summary := DiffTransformSummary{}
	for i, t in snapshot.diff_transforms {
		summary.add_summary(t.summary())
		end := dimension_from_summary(if input { summary.input } else { summary.output }, position.kind)
		comparison := position.cmp(end)
		if comparison < 0 || (comparison == 0 && bias == .left) { return i }
	}
	return snapshot.diff_transforms.len
}

fn (snapshot &MultiBufferSnapshot) excerpt_seek(position DimensionValue, bias Bias) int {
	mut summary := MBTextSummary{}
	for i, excerpt in snapshot.excerpts {
		summary.add_assign(excerpt.summary().text)
		end := dimension_from_summary(summary, position.kind)
		comparison := position.cmp(end)
		if comparison < 0 || (comparison == 0 && bias == .left) { return i }
	}
	return snapshot.excerpts.len
}

pub fn (snapshot &'a MultiBufferSnapshot) cursor['a]() MultiBufferCursor['a] {
	return MultiBufferCursor['a]{ snapshot: snapshot, excerpt_index: -1, transform_index: -1 }
}

pub fn (mut cursor MultiBufferCursor['a]) seek['a](position int) {
	cursor.seek_dimension(DimensionValue{ offset: position })
}

pub fn (mut cursor MultiBufferCursor['a]) seek_point['a](point Point) {
	cursor.seek_dimension(DimensionValue{ kind: .point, point: point })
}

pub fn (mut cursor MultiBufferCursor['a]) seek_dimension['a](position DimensionValue) {
	cursor.cached_region = none
	cursor.transform_index = cursor.snapshot.transform_seek(position, .right, false)
	mut transform_start := cursor.snapshot.transform_prefix(cursor.transform_index)
	if cursor.transform_index == cursor.snapshot.diff_transforms.len && dimension_from_summary(transform_start.output, position.kind).cmp(position) == 0 {
		cursor.transform_index--
		transform_start = cursor.snapshot.transform_prefix(cursor.transform_index)
	}
	mut excerpt_position := dimension_from_summary(transform_start.input, position.kind)
	if cursor.transform_index >= 0 && cursor.transform_index < cursor.snapshot.diff_transforms.len && cursor.snapshot.diff_transforms[cursor.transform_index].kind == .buffer_content {
		excerpt_position = excerpt_position.add(position.sub(dimension_from_summary(transform_start.output, position.kind)))
	}
	cursor.excerpt_index = cursor.snapshot.excerpt_seek(excerpt_position, .right)
	if cursor.excerpt_index == cursor.snapshot.excerpts.len && dimension_from_summary(cursor.snapshot.excerpt_prefix(cursor.excerpt_index), position.kind).cmp(excerpt_position) == 0 {
		cursor.excerpt_index--
	}
}

pub fn (mut cursor MultiBufferCursor['a]) seek_forward['a](position int) { cursor.seek(position) }

pub fn (mut cursor MultiBufferCursor['a]) next_excerpt['a]() {
	cursor.excerpt_index++
	cursor.seek_to_start_of_current_excerpt()
}

pub fn (mut cursor MultiBufferCursor['a]) prev_excerpt['a]() {
	cursor.excerpt_index--
	cursor.seek_to_start_of_current_excerpt()
}

pub fn (mut cursor MultiBufferCursor['a]) seek_to_start_of_current_excerpt['a]() {
	cursor.cached_region = none
	position := cursor.snapshot.excerpt_prefix(cursor.excerpt_index).len
	cursor.transform_index = cursor.snapshot.transform_seek(DimensionValue{ offset: position }, .left, true)
	if cursor.snapshot.transform_prefix(cursor.transform_index).input.len < position && cursor.transform_index + 1 < cursor.snapshot.diff_transforms.len {
		cursor.transform_index++
	}
}

pub fn (mut cursor MultiBufferCursor['a]) next_excerpt_forwards['a]() { cursor.next_excerpt() }

pub fn (mut cursor MultiBufferCursor['a]) seek_to_start_of_current_excerpt_forward['a]() {
	cursor.seek_to_start_of_current_excerpt()
}

pub fn (mut cursor MultiBufferCursor['a]) next['a]() {
	cursor.cached_region = none
	tend := cursor.snapshot.transform_prefix(cursor.transform_index + 1).input.len
	eend := cursor.snapshot.excerpt_prefix(cursor.excerpt_index + 1).len
	if tend < eend {
		cursor.transform_index++
	} else if tend > eend {
		cursor.excerpt_index++
	} else {
		cursor.transform_index++
		if cursor.transform_index >= cursor.snapshot.diff_transforms.len || cursor.snapshot.transform_prefix(cursor.transform_index + 1).input.len > eend {
			cursor.excerpt_index++
		} else if cursor.transform_index >= 0 {
			transform := cursor.snapshot.diff_transforms[cursor.transform_index]
			if transform.kind == .deleted_hunk && cursor.excerpt_index >= 0 && cursor.excerpt_index < cursor.snapshot.excerpts.len && cursor.snapshot.excerpts[cursor.excerpt_index].end_anchor() != transform.deleted_hunk_info.excerpt_end {
				cursor.excerpt_index++
			}
		}
	}
}

pub fn (mut cursor MultiBufferCursor['a]) prev['a]() {
	cursor.cached_region = none
	tstart := cursor.snapshot.transform_prefix(cursor.transform_index).input.len
	estart := cursor.snapshot.excerpt_prefix(cursor.excerpt_index).len
	if tstart < estart {
		cursor.excerpt_index--
	} else if tstart > estart {
		cursor.transform_index--
	} else {
		cursor.transform_index--
		if cursor.transform_index < 0 || cursor.snapshot.transform_prefix(cursor.transform_index).input.len < estart {
			cursor.excerpt_index--
		}
	}
}

pub fn (cursor &MultiBufferCursor['a]) region['a]() ?MultiBufferRegion { return cursor.build_region() }

pub fn (cursor &MultiBufferCursor['a]) is_at_start_of_excerpt['a]() bool {
	tstart := cursor.snapshot.transform_prefix(cursor.transform_index).input.len
	estart := cursor.snapshot.excerpt_prefix(cursor.excerpt_index).len
	if tstart > estart { return false }
	if tstart < estart { return true }
	return cursor.transform_index <= 0 || cursor.snapshot.diff_transforms[cursor.transform_index - 1].kind == .buffer_content
}

pub fn (cursor &MultiBufferCursor['a]) is_at_end_of_excerpt['a]() bool {
	tend := cursor.snapshot.transform_prefix(cursor.transform_index + 1).input.len
	eend := cursor.snapshot.excerpt_prefix(cursor.excerpt_index + 1).len
	if tend < eend { return false }
	if tend > eend || cursor.transform_index < 0 || cursor.transform_index >= cursor.snapshot.diff_transforms.len {
		return true
	}
	if cursor.transform_index + 1 >= cursor.snapshot.diff_transforms.len { return true }
	next := cursor.snapshot.diff_transforms[cursor.transform_index + 1]
	if next.kind == .buffer_content { return true }
	if excerpt := cursor.excerpt() {
		return excerpt.end_anchor() != next.deleted_hunk_info.excerpt_end
	}
	return false
}

pub fn (cursor &MultiBufferCursor['a]) main_buffer_position['a]() ?int {
	excerpt := cursor.excerpt()?
	buffer := excerpt.buffer_snapshot(cursor.snapshot)
	return excerpt.range.context.start.to_offset(buffer) + cursor.snapshot.transform_prefix(cursor.transform_index + 1).input.len - cursor.snapshot.excerpt_prefix(cursor.excerpt_index).len
}

pub fn (cursor &MultiBufferCursor['a]) buffer_position_at['a](position int) ?int {
	excerpt := cursor.excerpt()?
	buffer := excerpt.buffer_snapshot(cursor.snapshot)
	start := cursor.snapshot.transform_prefix(cursor.transform_index)
	mut offset := start.input.len
	if cursor.transform_index >= 0 && cursor.transform_index < cursor.snapshot.diff_transforms.len && cursor.snapshot.diff_transforms[cursor.transform_index].kind == .buffer_content {
		offset += position - start.output.len
	}
	return excerpt.range.context.start.to_offset(buffer) + offset - cursor.snapshot.excerpt_prefix(cursor.excerpt_index).len
}

pub fn (cursor &MultiBufferCursor['a]) build_region['a]() ?MultiBufferRegion {
	excerpt := cursor.excerpt()?
	if cursor.transform_index < 0 || cursor.transform_index >= cursor.snapshot.diff_transforms.len {
		return none
	}
	transform := cursor.snapshot.diff_transforms[cursor.transform_index]
	start := cursor.snapshot.transform_prefix(cursor.transform_index)
	end := cursor.snapshot.transform_prefix(cursor.transform_index + 1)
	if transform.kind == .deleted_hunk {
		if find_diff_state(cursor.snapshot.diffs, transform.buffer_id) == none { return none }
		return MultiBufferRegion{ buffer_id: transform.buffer_id, excerpt_index: cursor.excerpt_index, transform_index: cursor.transform_index, is_main_buffer: false, diff_hunk_status: DiffHunkStatus{ kind: .deleted, secondary: transform.deleted_hunk_info.hunk_secondary_status }, buffer_range: transform.base_text_byte_range, range: OffsetRange{ start: start.output.len, end: end.output.len }, has_trailing_newline: transform.has_trailing_newline }
	}
	buffer := excerpt.buffer_snapshot(cursor.snapshot)
	context_start := excerpt.range.context.start.to_offset(buffer)
	excerpt_start := cursor.snapshot.excerpt_prefix(cursor.excerpt_index).len
	excerpt_end := cursor.snapshot.excerpt_prefix(cursor.excerpt_index + 1).len
	mut output_start := start.output.len
	mut buffer_start := context_start
	if start.input.len < excerpt_start {
		output_start += excerpt_start - start.input.len
	} else {
		buffer_start += start.input.len - excerpt_start
	}
	mut output_end := 0
	mut buffer_end := 0
	mut trailing := false
	if end.input.len < excerpt_end {
		output_end = end.output.len
		buffer_end = context_start + end.input.len - excerpt_start
	} else {
		output_end = start.output.len + excerpt_end - start.input.len
		buffer_end = excerpt.range.context.end.to_offset(buffer)
		trailing = excerpt.has_trailing_newline
	}
	mut status := ?DiffHunkStatus(none)
	if info := transform.inserted_hunk_info {
		status = DiffHunkStatus{ kind: if info.is_logically_deleted { .deleted } else { .added }, secondary: info.hunk_secondary_status }
	}
	return MultiBufferRegion{ buffer_id: buffer.id, excerpt_index: cursor.excerpt_index, transform_index: cursor.transform_index, is_main_buffer: true, diff_hunk_status: status, buffer_range: OffsetRange{ start: buffer_start, end: buffer_end }, range: OffsetRange{ start: output_start, end: output_end }, has_trailing_newline: trailing }
}

pub fn (cursor &MultiBufferCursor['a]) fetch_excerpt_with_range['a]() ?ExcerptWithRange {
	region := cursor.region()?
	return ExcerptWithRange{ excerpt_index: region.excerpt_index, range: region.range }
}

pub struct ExcerptWithRange {
pub:
	excerpt_index int
	range         OffsetRange
}

pub fn (cursor &MultiBufferCursor['a]) excerpt['a]() ?&'a Excerpt {
	if cursor.excerpt_index < 0 || cursor.excerpt_index >= cursor.snapshot.excerpts.len {
		return none
	}
	return &cursor.snapshot.excerpts[cursor.excerpt_index]
}

pub fn (snapshot &MultiBufferSnapshot) region_buffer(region MultiBufferRegion) &BufferSnapshot {
	if region.is_main_buffer {
		return snapshot.buffer_for_id(region.buffer_id) or { panic('missing region buffer') }
	}
	index := find_diff_state(snapshot.diffs, region.buffer_id) or { panic('missing deleted hunk diff') }
	return &snapshot.diffs[index].diff.base_text
}

pub fn (snapshot &MultiBufferSnapshot) text_summary() MBTextSummary {
	return snapshot.transform_prefix(snapshot.diff_transforms.len).output
}

pub fn (snapshot &MultiBufferSnapshot) text_summary_for_excerpt_offset_range(range OffsetRange) MBTextSummary {
	mut result := MBTextSummary{}
	mut start := 0
	for excerpt in snapshot.excerpts {
		content_end := start + excerpt.text_summary.len
		end := content_end + int(excerpt.has_trailing_newline)
		if range.start >= end {
			start = end
			continue
		}
		if start >= range.end { break }
		buffer := excerpt.buffer_snapshot(snapshot)
		base := excerpt.range.context.start.to_offset(buffer)
		local_start := clamp_int(range.start - start, 0, excerpt.text_summary.len)
		local_end := clamp_int(range.end - start, 0, excerpt.text_summary.len)
		if local_end > local_start {
			result.add_assign(buffer.text_summary_for_range(OffsetRange{ start: base + local_start, end: base + local_end }))
		}
		if excerpt.has_trailing_newline && range.start <= content_end && range.end > content_end {
			result.add_assign(text_summary('\n'))
		}
		start = end
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) text_summary_for_range(range OffsetRange) MBTextSummary {
	mut result := MBTextSummary{}
	mut input := 0
	mut output := 0
	for transform in snapshot.diff_transforms {
		end := output + transform.text_summary.len
		if range.start < end && range.end > output {
			start_delta := int_max(range.start - output, 0)
			end_delta := int_min(range.end - output, transform.text_summary.len)
			if transform.kind == .buffer_content {
				result.add_assign(snapshot.text_summary_for_excerpt_offset_range(OffsetRange{ start: input + start_delta, end: input + end_delta }))
			} else {
				index := find_diff_state(snapshot.diffs, transform.buffer_id) or { panic('non-existent deleted hunk') }
				buffer := &snapshot.diffs[index].diff.base_text
				base := transform.base_text_byte_range
				start := int_min(base.start + start_delta, base.end)
				finish := int_min(base.start + end_delta, base.end)
				result.add_assign(buffer.text_summary_for_range(OffsetRange{ start: start, end: finish }))
				if transform.has_trailing_newline && range.end >= end && range.start < end {
					result.add_assign(text_summary('\n'))
				}
			}
		}
		if transform.kind == .buffer_content { input += transform.text_summary.len }
		output = end
		if output >= range.end { break }
	}
	return result
}

fn (buffer &BufferSnapshot) dimension_at(offset int, kind DimensionKind) DimensionValue {
	return dimension_from_summary(buffer.text_summary_for_range(OffsetRange{ end: offset }), kind)
}

fn (buffer &BufferSnapshot) dimension_offset(value DimensionValue) int {
	return match value.kind {
		.offset { value.offset }
		.offset_utf16 { buffer.offset_utf16_to_offset(value.offset) }
		.point { buffer.point_to_offset(value.point) }
		.point_utf16 {
			buffer.point_utf16_to_offset(PointUtf16{ row: value.point.row, column: value.point.column })
		}
	}
}

pub fn (snapshot &MultiBufferSnapshot) max_position(kind DimensionKind) DimensionValue {
	return dimension_from_summary(snapshot.text_summary(), kind)
}

pub fn (snapshot &MultiBufferSnapshot) convert_dimension(key DimensionValue, target DimensionKind) DimensionValue {
	mut cursor := snapshot.cursor()
	cursor.seek_dimension(key)
	region := cursor.region() or { return snapshot.max_position(target) }
	start_summary := snapshot.text_summary_for_range(OffsetRange{ end: region.range.start })
	end_summary := snapshot.text_summary_for_range(OffsetRange{ end: region.range.end })
	start_key := dimension_from_summary(start_summary, key.kind)
	end_key := dimension_from_summary(end_summary, key.kind)
	if key.cmp(end_key) >= 0 { return dimension_from_summary(end_summary, target) }
	buffer := snapshot.region_buffer(region)
	buffer_start_key := buffer.dimension_at(region.buffer_range.start, key.kind)
	buffer_start_value := buffer.dimension_at(region.buffer_range.start, target)
	buffer_key := buffer_start_key.add(key.sub(start_key))
	buffer_value := buffer.dimension_at(buffer.dimension_offset(buffer_key), target)
	return dimension_from_summary(start_summary, target).add(buffer_value.sub(buffer_start_value))
}

pub fn (snapshot &MultiBufferSnapshot) clip_dimension(position DimensionValue, bias Bias) DimensionValue {
	mut cursor := snapshot.cursor()
	cursor.seek_dimension(position)
	region := cursor.region() or { return snapshot.max_position(position.kind) }
	start := dimension_from_summary(snapshot.text_summary_for_range(OffsetRange{ end: region.range.start }), position.kind)
	end := dimension_from_summary(snapshot.text_summary_for_range(OffsetRange{ end: region.range.end }), position.kind)
	if position.cmp(end) >= 0 { return end }
	buffer := snapshot.region_buffer(region)
	buffer_start := buffer.dimension_at(region.buffer_range.start, position.kind)
	buffer_position := buffer_start.add(position.sub(start))
	clipped := match position.kind {
		.offset { DimensionValue{ offset: buffer.clip_offset(buffer_position.offset, bias) } }
		.offset_utf16 {
			DimensionValue{ kind: .offset_utf16, offset: buffer.clip_offset_utf16(buffer_position.offset, bias) }
		}
		.point {
			DimensionValue{ kind: .point, point: buffer.clip_point(buffer_position.point, bias) }
		}
		.point_utf16 {
			DimensionValue{ kind: .point_utf16, point: buffer.clip_point_utf16(PointUtf16{ row: buffer_position.point.row, column: buffer_position.point.column }, bias).point() }
		}
	}
	return start.add(clipped.sub(buffer_start))
}

pub fn (snapshot &MultiBufferSnapshot) clip_offset(offset int, bias Bias) int {
	return snapshot.clip_dimension(DimensionValue{ offset: offset }, bias).offset
}

pub fn (snapshot &MultiBufferSnapshot) clip_offset_utf16(offset int, bias Bias) int {
	return snapshot.clip_dimension(DimensionValue{ kind: .offset_utf16, offset: offset }, bias).offset
}

pub fn (snapshot &MultiBufferSnapshot) clip_point(point Point, bias Bias) Point {
	return snapshot.clip_dimension(DimensionValue{ kind: .point, point: point }, bias).point
}

pub fn (snapshot &MultiBufferSnapshot) clip_point_utf16(point PointUtf16, bias Bias) PointUtf16 {
	value := snapshot.clip_dimension(DimensionValue{ kind: .point_utf16, point: point.point() }, bias).point
	return PointUtf16{ row: value.row, column: value.column }
}

pub fn (snapshot &MultiBufferSnapshot) offset_to_point(offset int) Point {
	return snapshot.convert_dimension(DimensionValue{ offset: offset }, .point).point
}

pub fn (snapshot &MultiBufferSnapshot) offset_to_point_utf16(offset int) PointUtf16 {
	p := snapshot.convert_dimension(DimensionValue{ offset: offset }, .point_utf16).point
	return PointUtf16{ row: p.row, column: p.column }
}

pub fn (snapshot &MultiBufferSnapshot) point_to_point_utf16(point Point) PointUtf16 {
	p := snapshot.convert_dimension(DimensionValue{ kind: .point, point: point }, .point_utf16).point
	return PointUtf16{ row: p.row, column: p.column }
}

pub fn (snapshot &MultiBufferSnapshot) point_utf16_to_point(point PointUtf16) Point {
	return snapshot.convert_dimension(DimensionValue{ kind: .point_utf16, point: point.point() }, .point).point
}

pub fn (snapshot &MultiBufferSnapshot) point_to_offset(point Point) int {
	return snapshot.convert_dimension(DimensionValue{ kind: .point, point: point }, .offset).offset
}

pub fn (snapshot &MultiBufferSnapshot) point_to_offset_utf16(point Point) int {
	return snapshot.convert_dimension(DimensionValue{ kind: .point, point: point }, .offset_utf16).offset
}

pub fn (snapshot &MultiBufferSnapshot) offset_utf16_to_offset(offset int) int {
	return snapshot.convert_dimension(DimensionValue{ kind: .offset_utf16, offset: offset }, .offset).offset
}

pub fn (snapshot &MultiBufferSnapshot) offset_to_offset_utf16(offset int) int {
	return snapshot.convert_dimension(DimensionValue{ offset: offset }, .offset_utf16).offset
}

pub fn (snapshot &MultiBufferSnapshot) point_utf16_to_offset(point PointUtf16) int {
	return snapshot.convert_dimension(DimensionValue{ kind: .point_utf16, point: point.point() }, .offset).offset
}

pub fn (snapshot &MultiBufferSnapshot) point_utf16_to_offset_utf16(point PointUtf16) int {
	return snapshot.convert_dimension(DimensionValue{ kind: .point_utf16, point: point.point() }, .offset_utf16).offset
}

pub fn (snapshot &MultiBufferSnapshot) len() int { return snapshot.text_summary().len }

pub fn (snapshot &MultiBufferSnapshot) is_empty() bool { return snapshot.len() == 0 }

pub fn (snapshot &MultiBufferSnapshot) all_buffer_ids() []u64 {
	mut ids := snapshot.buffers.snapshots.keys()
	ids.sort()
	return ids
}

pub fn (snapshot &MultiBufferSnapshot) is_singleton() bool { return snapshot.singleton }

pub fn (snapshot &MultiBufferSnapshot) as_singleton() ?&BufferSnapshot {
	if !snapshot.singleton || snapshot.excerpts.len == 0 { return none }
	return snapshot.excerpts[0].buffer_snapshot(snapshot)
}

pub fn (snapshot &MultiBufferSnapshot) widest_line_number() int {
	mut row := 0
	for excerpt in snapshot.excerpts { row = int_max(row, excerpt.max_buffer_row) }
	return row + 1
}

pub fn (snapshot &MultiBufferSnapshot) point_to_buffer_offset(offset int) ?BufferPosition {
	mut cursor := snapshot.cursor()
	cursor.seek(offset)
	region := cursor.region()?
	buffer := snapshot.region_buffer(region)
	value := region.buffer_range.start + offset - region.range.start
	if value == buffer.len() + 1 && region.has_trailing_newline && !region.is_main_buffer {
		return BufferPosition{ buffer_id: snapshot.excerpts[region.excerpt_index].buffer_id, offset: cursor.main_buffer_position()? }
	}
	if value > buffer.len() { return none }
	return BufferPosition{ buffer_id: buffer.id, offset: value }
}

pub fn (snapshot &MultiBufferSnapshot) point_to_buffer_point(point Point) ?BufferPoint {
	mut cursor := snapshot.cursor()
	cursor.seek_point(point)
	region := cursor.region()?
	buffer := snapshot.region_buffer(region)
	value := buffer.offset_to_point(region.buffer_range.start).add(point.sub(snapshot.offset_to_point(region.range.start)))
	if value == buffer.max_point().add(Point{ row: 1 }) && region.has_trailing_newline && !region.is_main_buffer {
		excerpt := &snapshot.excerpts[region.excerpt_index]
		main := excerpt.buffer_snapshot(snapshot)
		return BufferPoint{ buffer_id: main.id, point: main.offset_to_point(cursor.main_buffer_position()?) }
	}
	if value.cmp(buffer.max_point()) > 0 { return none }
	return BufferPoint{ buffer_id: buffer.id, point: value }
}
