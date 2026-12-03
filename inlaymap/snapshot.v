// SPDX-License-Identifier: GPL-3.0-or-later
module inlaymap

pub fn (snapshot &InlaySnapshot) to_point(offset InlayOffset) InlayPoint {
	tree := snapshot.tree.get()
	index := seek_output_offset(tree, offset.value, .right)
	start := tree.prefix(index)
	if index >= tree.items.len { return snapshot.max_point() }
	overshoot := offset.value - start.output.len
	if tree.items[index].is_inlay {
		return InlayPoint{start.output.lines.add(offset_to_point(&tree.items[index].inlay.text, overshoot))}
	}
	buffer_start := snapshot.buffer.offset_to_point(start.input.len)
	buffer_end := snapshot.buffer.offset_to_point(start.input.len + overshoot)
	return InlayPoint{start.output.lines.add(buffer_end.sub(buffer_start))}
}

pub fn (snapshot &InlaySnapshot) len() InlayOffset {
	return InlayOffset{snapshot.tree.get().summary().output.len}
}

pub fn (snapshot &InlaySnapshot) max_point() InlayPoint {
	return InlayPoint{snapshot.tree.get().summary().output.lines}
}

pub fn (snapshot &InlaySnapshot) to_offset(point InlayPoint) InlayOffset {
	tree := snapshot.tree.get()
	index := seek_output_point(tree, point.point, .right)
	start := tree.prefix(index)
	if index >= tree.items.len { return snapshot.len() }
	overshoot := point.point.sub(start.output.lines)
	if tree.items[index].is_inlay {
		return InlayOffset{start.output.len + point_to_offset(&tree.items[index].inlay.text, overshoot)}
	}
	buffer_start := snapshot.buffer.point_to_offset(start.input.lines)
	buffer_end := snapshot.buffer.point_to_offset(start.input.lines.add(overshoot))
	return InlayOffset{start.output.len + buffer_end - buffer_start}
}

pub fn (snapshot &InlaySnapshot) to_buffer_point(point InlayPoint) Point {
	tree := snapshot.tree.get()
	index := seek_output_point(tree, point.point, .right)
	start := tree.prefix(index)
	if index >= tree.items.len { return snapshot.buffer.max_point() }
	if tree.items[index].is_inlay { return start.input.lines }
	return start.input.lines.add(point.point.sub(start.output.lines))
}

pub fn (snapshot &InlaySnapshot) to_buffer_offset(offset InlayOffset) int {
	tree := snapshot.tree.get()
	index := seek_output_offset(tree, offset.value, .right)
	start := tree.prefix(index)
	if index >= tree.items.len { return snapshot.buffer.len() }
	if tree.items[index].is_inlay { return start.input.len }
	return start.input.len + offset.value - start.output.len
}

pub fn (snapshot &InlaySnapshot) to_inlay_offset(offset int) InlayOffset {
	tree := snapshot.tree.get()
	mut index := seek_input_offset(tree, offset, .left, 0)
	for index < tree.items.len {
		start := tree.prefix(index)
		end := tree.prefix(index + 1)
		if !tree.items[index].is_inlay {
			if offset == end.input.len {
				for index + 1 < tree.items.len && tree.items[index + 1].is_inlay {
					if tree.items[index + 1].inlay.position.bias == .right { break }
					index++
				}
				return InlayOffset{tree.prefix(index + 1).output.len}
			}
			return InlayOffset{start.output.len + offset - start.input.len}
		}
		if tree.items[index].inlay.position.bias == .left {
			index++
		} else {
			return InlayOffset{start.output.len}
		}
	}
	return snapshot.len()
}

pub fn (snapshot &InlaySnapshot) to_inlay_point(point Point) InlayPoint {
	mut cursor := snapshot.inlay_point_cursor()
	return cursor.map(point, .left)
}

pub struct InlayRanges implements Owned {
	snapshot InlaySnapshot
	range    OffsetRange
mut:
	index    int
	finished bool
}

// Only actual buffer text is covered; inserted hints are skipped. With no
// inlays, a nonempty input range produces one identical inlay-space range.
// BEGIN inlay_map adapted L982
// Map a buffer offset range into an iterator of InlayRange values.
// END inlay_map adapted
// BEGIN inlay_map adapted L983
// Cover only actual buffer text, skipping inlay hint text.
// END inlay_map adapted
// BEGIN inlay_map adapted L984
// Without inlays, a nonempty input range yields a single range.
// END inlay_map adapted
// BEGIN inlay_map adapted L985
// That range has the same offsets in inlay coordinate space.
// END inlay_map adapted
pub fn (snapshot &InlaySnapshot) buffer_offset_to_inlay_ranges(range OffsetRange) InlayRanges {
	return InlayRanges{ snapshot: snapshot.clone(), range: range, index: seek_input_offset(snapshot.tree.get(), range.start, .right, 0) }
}

pub fn (mut ranges InlayRanges) next() ?InlayRange {
	if ranges.finished { return none }
	tree := ranges.snapshot.tree.get()
	for ranges.index < tree.items.len {
		index := ranges.index
		ranges.index++
		if tree.items[index].is_inlay { continue }
		start := tree.prefix(index)
		end := tree.prefix(index + 1)
		overlap_start := max(ranges.range.start, start.input.len)
		overlap_end := min(ranges.range.end, end.input.len)
		if overlap_start < overlap_end {
			return InlayRange{InlayOffset{start.output.len + overlap_start - start.input.len}, InlayOffset{start.output.len + overlap_end - start.input.len}}
		}
		if end.input.len >= ranges.range.end {
			ranges.finished = true
			return none
		}
	}
	ranges.finished = true
	return none
}

pub fn (snapshot &InlaySnapshot) buffer_offset_to_inlay_point_cursor() BufferOffsetToInlayPointCursor {
	return BufferOffsetToInlayPointCursor{ snapshot: snapshot.clone() }
}

pub fn (snapshot &InlaySnapshot) inlay_point_cursor() InlayPointCursor {
	return InlayPointCursor{ snapshot: snapshot.clone() }
}

pub fn (snapshot &InlaySnapshot) clip_point(value InlayPoint, initial_bias Bias) InlayPoint {
	tree := snapshot.tree.get()
	mut point := value.point
	mut bias := initial_bias
	mut index := seek_output_point(tree, point, .left)
	for {
		start := tree.prefix(index)
		end := tree.prefix(index + 1)
		if index >= 0 && index < tree.items.len {
			if !tree.items[index].is_inlay {
				if point == start.output.lines {
					if index > 0 && tree.items[index - 1].is_inlay {
						if tree.items[index - 1].inlay.position.bias == .left {
							return InlayPoint{point}
						}
						if bias == .left {
							index--
						} else if tree.items[index].isomorphic.first_line_chars == 0 {
							point = point.add(Point{1, 0})
						} else {
							point = point.add(Point{0, 1})
						}
					} else {
						return InlayPoint{point}
					}
				} else if point == end.output.lines {
					if index + 1 < tree.items.len && tree.items[index + 1].is_inlay {
						if tree.items[index + 1].inlay.position.bias == .right {
							return InlayPoint{point}
						}
						if bias == .right {
							index++
						} else if point.column == 0 {
							point = Point{point.row - 1, snapshot.line_len(point.row - 1)}
						} else {
							point = Point{point.row, point.column - 1}
						}
					} else {
						return InlayPoint{point}
					}
				} else {
					overshoot := point.sub(start.output.lines)
					buffer_point := start.input.lines.add(overshoot)
					clipped := snapshot.buffer.clip_point(buffer_point, bias)
					clipped_point := start.output.lines.add(clipped.sub(start.input.lines))
					if clipped_point == point { return InlayPoint{clipped_point} }
					point = clipped_point
				}
			} else {
				if point == start.output.lines && tree.items[index].inlay.position.bias == .right {
					if index <= 0 || !tree.items[index - 1].is_inlay || tree.items[index - 1].inlay.position.bias == .left {
						return InlayPoint{point}
					}
				} else if point == end.output.lines && tree.items[index].inlay.position.bias == .left {
					if index + 1 >= tree.items.len || !tree.items[index + 1].is_inlay || tree.items[index + 1].inlay.position.bias == .right {
						return InlayPoint{point}
					}
				}
				if bias == .left {
					point = start.output.lines
					index--
				} else {
					index++
					point = tree.prefix(index).output.lines
				}
			}
		} else {
			bias = bias.invert()
			if bias == .left {
				point = start.output.lines
				index--
			} else {
				index++
				point = tree.prefix(index).output.lines
			}
		}
	}
	return InlayPoint{point}
}

pub fn (snapshot &InlaySnapshot) inlay_bias_at_point(point InlayPoint) ?Bias {
	tree := snapshot.tree.get()
	index := seek_output_point(tree, point.point, .left)
	if index < tree.items.len && tree.items[index].is_inlay {
		return tree.items[index].inlay.position.bias
	}
	return none
}

pub fn (snapshot &InlaySnapshot) text_summary() TextSummary {
	return snapshot.tree.get().summary().output
}

pub fn (snapshot &InlaySnapshot) text_summary_for_range(range InlayRange) TextSummary {
	assert range.start.value >= 0 && range.end.value >= range.start.value && range.end.value <= snapshot.len().value
	tree := snapshot.tree.get()
	mut result := TextSummary{}
	mut index := seek_output_offset(tree, range.start.value, .right)
	for index < tree.items.len {
		start := tree.prefix(index)
		end := tree.prefix(index + 1)
		if start.output.len >= range.end.value { break }
		first := max(range.start.value, start.output.len) - start.output.len
		last := min(range.end.value, end.output.len) - start.output.len
		if first == 0 && last == end.output.len - start.output.len {
			result = result.add(tree.items[index].summary().output)
		} else if tree.items[index].is_inlay {
			result = result.add(summarize_range(&tree.items[index].inlay.text, OffsetRange{first, last}))
		} else {
			result = result.add(snapshot.buffer.text_summary_for_range(OffsetRange{start.input.len + first, start.input.len + last}))
		}
		index++
	}
	return result
}

pub fn (snapshot &InlaySnapshot) row_infos(row int) InlayBufferRows {
	mut rows := InlayBufferRows{ snapshot: snapshot.clone() }
	rows.seek(row)
	return rows
}

pub fn (snapshot &InlaySnapshot) line_len(row int) int {
	start := snapshot.to_offset(new_inlay_point(row, 0)).value
	end := if row >= snapshot.max_point().row() {
		snapshot.len().value
	} else {
		snapshot.to_offset(new_inlay_point(row + 1, 0)).value - 1
	}
	return end - start
}

pub fn (snapshot &InlaySnapshot) inlay_offset_range(id InlayId, position Anchor) ?InlayRange {
	offset := snapshot.buffer.resolve(position).offset
	tree := snapshot.tree.get()
	mut index := seek_input_offset(tree, offset, .left, 0)
	for index < tree.items.len {
		start := tree.prefix(index)
		if start.input.len > offset { break }
		if tree.items[index].is_inlay && tree.items[index].inlay.id == id {
			return InlayRange{InlayOffset{start.output.len}, InlayOffset{tree.prefix(index + 1).output.len}}
		}
		index++
	}
	return none
}

pub fn (snapshot &InlaySnapshot) inlay_hint_at_offset(offset InlayOffset) ?InlayHintAtOffset {
	tree := snapshot.tree.get()
	index := seek_output_offset(tree, offset.value, .right)
	if index < tree.items.len && tree.items[index].is_inlay && tree.items[index].inlay.id.kind == .hint {
		return InlayHintAtOffset{ inlay: tree.items[index].inlay.clone(), offset: offset.value - tree.prefix(index).output.len }
	}
	return none
}

pub fn (mut cursor InlayPointCursor) map(point Point, bias Bias) InlayPoint {
	tree := cursor.snapshot.tree.get()
	if cursor.did_seek {
		assert point_compare(point, tree.prefix(cursor.index).input.lines) >= 0
	}
	cursor.index = seek_input_point(tree, point, .left, if cursor.did_seek {
		cursor.index
	} else {
		0
	})
	cursor.did_seek = true
	for cursor.index < tree.items.len {
		index := cursor.index
		start := tree.prefix(index)
		end := tree.prefix(index + 1)
		if !tree.items[index].is_inlay {
			if point == end.input.lines {
				for cursor.index + 1 < tree.items.len && tree.items[cursor.index + 1].is_inlay {
					if bias == .left && tree.items[cursor.index + 1].inlay.position.bias == .right {
						break
					}
					cursor.index++
				}
				return InlayPoint{tree.prefix(cursor.index + 1).output.lines}
			}
			return InlayPoint{start.output.lines.add(point.sub(start.input.lines))}
		}
		if tree.items[index].inlay.position.bias == .left || bias == .right {
			cursor.index++
		} else {
			return InlayPoint{start.output.lines}
		}
	}
	return InlayPoint{tree.summary().output.lines}
}

// Reset releases the streaming position so a later map can seek backward.
// BEGIN inlay_map adapted L1415
// Reset the cursor to the start to allow a later backward seek.
// END inlay_map adapted
pub fn (mut cursor BufferOffsetToInlayPointCursor) reset() {
	cursor.index = 0
	cursor.did_seek = false
}

// BEGIN inlay_map adapted L1401
// This forward-only cursor maps buffer-offset ranges to inlay-point ranges.
// END inlay_map adapted
// BEGIN inlay_map adapted L1402
// The ranges cover actual buffer text and omit inserted inlay text.
// END inlay_map adapted
// BEGIN inlay_map adapted L1403
// The cursor reuses its transform position across calls.
// END inlay_map adapted
// BEGIN inlay_map adapted L1404
// The next paragraph states its composition and input-order contract.
// END inlay_map adapted
// BEGIN inlay_map adapted L1405
// This is the streaming equivalent of composing two snapshot operations:
// END inlay_map adapted
// BEGIN inlay_map adapted L1406
// buffer_offset_to_inlay_ranges maps the buffer ranges,
// END inlay_map adapted
// BEGIN inlay_map adapted L1407
// then to_point maps their endpoints; this cursor seeks only forward.
// END inlay_map adapted
// BEGIN inlay_map adapted L1408
// Callers must supply ranges with nondecreasing starting offsets.
// END inlay_map adapted
// BEGIN inlay_map adapted L1453
// Keep the cursor on the transform containing range.end.
// END inlay_map adapted
// BEGIN inlay_map adapted L1454
// Do not advance beyond it: the next call may have a larger start
// END inlay_map adapted
// BEGIN inlay_map adapted L1455
// that still falls inside the same transform, and therefore must not
// END inlay_map adapted
// BEGIN inlay_map adapted L1456
// require the forward-only cursor to seek backward.
// END inlay_map adapted
pub fn (mut cursor BufferOffsetToInlayPointCursor) map(range OffsetRange) []InlayPointRange {
	tree := cursor.snapshot.tree.get()
	if cursor.did_seek {
		assert range.start >= tree.prefix(cursor.index).input.len
	}
	cursor.index = seek_input_offset(tree, range.start, .right, if cursor.did_seek {
		cursor.index
	} else {
		0
	})
	cursor.did_seek = true
	mut result := []InlayPointRange{}
	for cursor.index < tree.items.len {
		index := cursor.index
		if tree.items[index].is_inlay {
			cursor.index++
			continue
		}
		start := tree.prefix(index)
		end := tree.prefix(index + 1)
		overlap_start := max(range.start, start.input.len)
		overlap_end := min(range.end, end.input.len)
		if overlap_start < overlap_end {
			segment_point := cursor.snapshot.buffer.offset_to_point(start.input.len)
			first := start.output.lines.add(cursor.snapshot.buffer.offset_to_point(overlap_start).sub(segment_point))
			last := start.output.lines.add(cursor.snapshot.buffer.offset_to_point(overlap_end).sub(segment_point))
			result << InlayPointRange{InlayPoint{first}, InlayPoint{last}}
		}
		// Keep the transform containing range.end: a later larger start may
		// remain in this transform and must not seek backward.
		if end.input.len >= range.end { break }
		cursor.index++
	}
	return result
}

pub fn (mut rows InlayBufferRows) seek(row int) {
	point := Point{row, 0}
	tree := rows.snapshot.tree.get()
	rows.index = seek_output_point(tree, point, .left)
	start := tree.prefix(rows.index)
	rows.inlay_row = row
	if row == 0 {
		rows.buffer_row = 0
	} else if rows.index < tree.items.len && !tree.items[rows.index].is_inlay {
		rows.buffer_row = start.input.lines.add(point.sub(start.output.lines)).row
	} else {
		rows.buffer_row = min(start.input.lines.row + 1, rows.snapshot.buffer.max_point().row)
	}
}

pub fn (mut rows InlayBufferRows) next() ?RowInfo {
	tree := rows.snapshot.tree.get()
	mut info := RowInfo{}
	if rows.inlay_row == 0 {
		info = rows.snapshot.buffer.row_info(rows.buffer_row)
		rows.buffer_row++
	} else {
		if rows.index >= tree.items.len { return none }
		if !tree.items[rows.index].is_inlay {
			info = rows.snapshot.buffer.row_info(rows.buffer_row)
			rows.buffer_row++
		}
	}
	rows.inlay_row++
	rows.index = seek_output_point(tree, Point{rows.inlay_row, 0}, .left)
	return info
}

pub fn (rows &InlayBufferRows) clone() InlayBufferRows {
	return InlayBufferRows{ snapshot: rows.snapshot.clone(), index: rows.index, inlay_row: rows.inlay_row, buffer_row: rows.buffer_row }
}
