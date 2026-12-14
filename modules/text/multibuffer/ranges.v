// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

pub struct Ranged[T] {
pub:
	range OffsetRange
	value T
}

pub struct Lifted[T] {
pub:
	range         OffsetRange
	value         T
	excerpt_index int
}

pub struct ExcerptOffsetRange {
pub:
	context OffsetRange
	primary OffsetRange
}

pub fn (snapshot &MultiBufferSnapshot) excerpts_for_range(range OffsetRange) []int {
	mut result := []int{}
	mut cursor := snapshot.cursor()
	cursor.seek(range.start)
	for {
		region := cursor.region() or { break }
		if region.range.start > range.end || (region.range.start == range.end && region.range.start > range.start) {
			break
		}
		result << region.excerpt_index
		cursor.next_excerpt_forwards()
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) buffer_ids_for_range(range OffsetRange) []u64 {
	mut result := []u64{}
	for index in snapshot.excerpts_for_range(range) { result << snapshot.excerpts[index].buffer_id }
	return result
}

pub fn (snapshot &MultiBufferSnapshot) range_to_buffer_ranges(range OffsetRange) []BufferRangeResult {
	assert range.end >= range.start
	mut result := []BufferRangeResult{}
	mut cursor := snapshot.cursor()
	cursor.seek(range.start)
	for {
		region := cursor.region() or { break }
		if region.range.start > range.end || (region.range.start == range.end && range.end > range.start) {
			break
		}
		if region.is_main_buffer {
			start := int_min(region.buffer_range.end, region.buffer_range.start + sat_sub(range.start, region.range.start))
			end := int_min(region.buffer_range.end, region.buffer_range.start + sat_sub(range.end, region.range.start))
			excerpt := &snapshot.excerpts[region.excerpt_index]
			if result.len > 0 && result.last().buffer_id == region.buffer_id && result.last().range.end == start && result.last().excerpt_range.context.start == excerpt.range.context.start {
				result[result.len - 1].range.end = end
			} else {
				result << BufferRangeResult{ buffer_id: region.buffer_id, range: OffsetRange{ start: start, end: end }, excerpt_range: excerpt.range, excerpt_index: region.excerpt_index }
			}
		}
		cursor.next()
	}
	if excerpt := cursor.excerpt() {
		if excerpt.text_summary.len == 0 && range.end == snapshot.len() {
			buffer := excerpt.buffer_snapshot(snapshot)
			offset := excerpt.range.context.start.to_offset(buffer)
			if result.len == 0 || result.last().buffer_id != buffer.id || result.last().range.end != offset || result.last().excerpt_range.context.start != excerpt.range.context.start {
				result << BufferRangeResult{ buffer_id: buffer.id, range: OffsetRange{ start: offset, end: offset }, excerpt_range: excerpt.range, excerpt_index: cursor.excerpt_index }
			}
		}
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) range_to_buffer_ranges_with_deleted_hunks(range OffsetRange) []BufferRangeResult {
	mut result := []BufferRangeResult{}
	mut cursor := snapshot.cursor()
	cursor.seek(range.start)
	for {
		region := cursor.region() or {
			if excerpt := cursor.excerpt() {
				if excerpt.text_summary.len == 0 && range.end == snapshot.len() {
					buffer := excerpt.buffer_snapshot(snapshot)
					offset := excerpt.range.context.start.to_offset(buffer)
					result << BufferRangeResult{ buffer_id: buffer.id, range: OffsetRange{ start: offset, end: offset }, excerpt_range: excerpt.range, excerpt_index: cursor.excerpt_index }
					cursor.next_excerpt()
					continue
				}
			}
			break
		}
		if region.range.start > range.end || (region.range.start == range.end && range.start != range.end) {
			break
		}
		start := int_min(region.buffer_range.end, region.buffer_range.start + sat_sub(range.start, region.range.start))
		end := int_min(region.buffer_range.end, region.buffer_range.start + sat_sub(range.end, region.range.start))
		deleted := if region.is_main_buffer {
			?Anchor(none)
		} else {
			?Anchor(snapshot.anchor_before(region.range.start))
		}
		buffer := snapshot.region_buffer(region)
		result << BufferRangeResult{ buffer_id: buffer.id, range: OffsetRange{ start: start, end: end }, excerpt_range: snapshot.excerpts[region.excerpt_index].range, deleted_hunk_anchor: deleted, excerpt_index: region.excerpt_index }
		cursor.next()
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) lift_buffer_metadata[T](query OffsetRange, get_buffer_metadata fn (&BufferSnapshot, OffsetRange) []Ranged[T]) []Lifted[T] {
	mut result := []Lifted[T]{}
	mut cursor := snapshot.cursor()
	cursor.seek(query.end)
	mut end_excerpt := ?int(none)
	mut end_buffer := 0
	for {
		region := cursor.region() or { break }
		if region.is_main_buffer {
			end_excerpt = region.excerpt_index
			end_buffer = region.buffer_range.start + sat_sub(query.end, region.range.start)
			break
		}
		cursor.next()
	}
	cursor.seek(query.start)
	if region := cursor.region() {
		if !region.is_main_buffer && region.range.start > 0 {
			cursor.prev()
		} else if region.is_main_buffer && region.diff_hunk_status != none {
			cursor.prev()
			if previous := cursor.region() {
				if previous.is_main_buffer { cursor.next() }
			} else {
				cursor.next()
			}
		}
	}
	for {
		excerpt := cursor.excerpt() or { break }
		excerpt_index := cursor.excerpt_index
		buffer := excerpt.buffer_snapshot(snapshot)
		region := cursor.region() or { break }
		start := if region.is_main_buffer {
			int_min(region.buffer_range.start + sat_sub(query.start, region.range.start), region.buffer_range.end)
		} else {
			cursor.main_buffer_position() or { break }
		}
		mut end := excerpt.range.context.end.to_offset(buffer)
		if index := end_excerpt {
			if index == excerpt_index { end = int_min(end, end_buffer) }
		}
		mut items := get_buffer_metadata(buffer, OffsetRange{ start: start, end: end })
		for mut item in items {
			if item.range.start > 0 {
				for {
					current := cursor.region() or { break }
					if (current.is_main_buffer && (current.buffer_range.end >= item.range.start || cursor.is_at_end_of_excerpt())) || (!current.is_main_buffer && current.buffer_range.start == item.range.start) {
						break
					}
					cursor.next()
				}
			}
			start_region := cursor.region() or { return result }
			for {
				current := cursor.region() or { break }
				if current.is_main_buffer && (current.buffer_range.end > item.range.end || cursor.is_at_end_of_excerpt()) {
					break
				}
				cursor.next()
			}
			mut output_start := start_region.range.start
			if start_region.is_main_buffer && item.range.start > start_region.buffer_range.start {
				output_start = int_min(output_start + item.range.start - start_region.buffer_range.start, start_region.range.end)
			}
			mut output_end := snapshot.len()
			if current := cursor.region() {
				assert current.is_main_buffer
				output_end = int_min(current.range.start + sat_sub(item.range.end, current.buffer_range.start), current.range.end)
			}
			if output_start <= query.end && output_end >= query.start {
				result << Lifted[T]{ range: OffsetRange{ start: output_start, end: output_end }, value: item.value, excerpt_index: excerpt_index }
			}
		}
		if index := end_excerpt {
			if index == excerpt_index { break }
		}
		cursor.next_excerpt_forwards()
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) map_excerpt_ranges[T](position OffsetRange, callback fn (&BufferSnapshot, ExcerptOffsetRange, OffsetRange) []Ranged[T]) ?[]Ranged[T] {
	mut cursor := snapshot.cursor()
	cursor.seek(position.start)
	start_region := cursor.region()?
	if !start_region.is_main_buffer { return none }
	excerpt_index := cursor.excerpt_index
	excerpt := cursor.excerpt()?
	excerpt_start := snapshot.excerpt_prefix(excerpt_index).len
	input_start := cursor.buffer_position_at(position.start)?
	cursor.seek_forward(position.end)
	end_region := cursor.region()?
	if !end_region.is_main_buffer || cursor.excerpt_index != excerpt_index { return none }
	input_end := cursor.buffer_position_at(position.end)?
	buffer := excerpt.buffer_snapshot(snapshot)
	context := excerpt.range.context.to_offset(buffer)
	primary := excerpt.range.primary.to_offset(buffer)
	mut items := callback(buffer, ExcerptOffsetRange{ context: context, primary: primary }, OffsetRange{ start: input_start, end: input_end })
	mut result := []Ranged[T]{}
	for mut item in items {
		start := clamp_int(item.range.start, context.start, context.end)
		end := clamp_int(item.range.end, start, context.end)
		input_start_offset := excerpt_start + start - context.start
		input_end_offset := excerpt_start + end - context.start
		start_transform := snapshot.transform_seek(DimensionValue{ offset: input_start_offset }, .right, true)
		end_transform := snapshot.transform_seek(DimensionValue{ offset: input_end_offset }, .right, true)
		start_prefix := snapshot.transform_prefix(start_transform)
		end_prefix := snapshot.transform_prefix(end_transform)
		result << Ranged[T]{ range: OffsetRange{ start: start_prefix.output.len + input_start_offset - start_prefix.input.len, end: end_prefix.output.len + input_end_offset - end_prefix.input.len }, value: item.value }
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) range_to_buffer_range(range OffsetRange) ?BufferRangeResult {
	mut cursor := snapshot.cursor()
	cursor.seek(range.start)
	start := cursor.region()?
	for {
		region := cursor.region() or { break }
		if region.range.end >= range.end { break }
		if !region.is_main_buffer { return none }
		cursor.next()
	}
	end := cursor.region()?
	start_buffer := snapshot.region_buffer(start)
	end_buffer := snapshot.region_buffer(end)
	if start_buffer.id != end_buffer.id { return none }
	return BufferRangeResult{ buffer_id: start_buffer.id, range: OffsetRange{ start: start.buffer_range.start + range.start - start.range.start, end: end.buffer_range.start + range.end - end.range.start }, excerpt_index: start.excerpt_index, excerpt_range: snapshot.excerpts[start.excerpt_index].range }
}

pub fn (snapshot &MultiBufferSnapshot) buffer_range_to_excerpt_ranges(range TextAnchorRange) []AnchorRange {
	assert range.start.buffer_id == range.end.buffer_id
	mut result := []AnchorRange{}
	state := snapshot.buffers.snapshots[range.start.buffer_id] or { return result }
	buffer_range := range.to_offset(&state.buffer_snapshot)
	start := anchor_in_buffer(state.path_key_index, range.start).to_offset(snapshot)
	mut cursor := snapshot.cursor()
	cursor.seek(start)
	for {
		for {
			region := cursor.region() or { break }
			if region.is_main_buffer { break }
			cursor.next()
		}
		region := cursor.region() or { break }
		if region.buffer_id != range.start.buffer_id || region.buffer_range.start > buffer_range.end {
			break
		}
		buffer_start := int_max(region.buffer_range.start, buffer_range.start)
		mut buffer_end := int_min(region.buffer_range.end, buffer_range.end)
		cursor.next()
		for {
			current := cursor.region() or { break }
			if !current.is_main_buffer || current.buffer_id != range.start.buffer_id || current.buffer_range.start > buffer_end {
				break
			}
			buffer_end = int_min(int_max(buffer_end, current.buffer_range.end), buffer_range.end)
			cursor.next()
		}
		result << anchor_range_in_buffer(state.path_key_index, TextAnchorRange{ start: state.buffer_snapshot.anchor_after(buffer_start), end: state.buffer_snapshot.anchor_before(buffer_end) })
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) excerpt_edits_for_diff_change(path PathKey, range OffsetRange) []TextEdit {
	mut result := []TextEdit{}
	mut position := 0
	for excerpt in snapshot.excerpts {
		start := position
		position += excerpt.summary().text.len
		if excerpt.path_key != path { continue }
		buffer := excerpt.buffer_snapshot(snapshot)
		context := excerpt.range.context.to_offset(buffer)
		if range.end < context.start || range.start > context.end { continue }
		edit_range := OffsetRange{ start: start + int_min(sat_sub(range.start, context.start), excerpt.text_summary.len), end: start + int_min(sat_sub(range.end, context.start), excerpt.text_summary.len) }
		result << TextEdit{ old: edit_range, new: edit_range }
	}
	return result
}

pub struct BufferWithPath implements IClone {
pub:
	buffer_id u64
	path      PathKey
}

pub fn (snapshot &MultiBufferSnapshot) buffers_with_paths() []BufferWithPath {
	mut result := []BufferWithPath{}
	for id in snapshot.all_buffer_ids() {
		state := snapshot.buffers.snapshots[id] or { continue }
		result << BufferWithPath{ buffer_id: id, path: state.path_key.clone() }
	}
	return result
}
