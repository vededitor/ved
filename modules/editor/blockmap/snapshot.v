// SPDX-License-Identifier: GPL-3.0-or-later
module blockmap

import modules.text.multibuffer

pub fn (snapshot &'a BlockSnapshot) wrap['a]() &'a WrapSnapshot { return &snapshot.wrap_snapshot }

pub fn (reader &'a BlockMapReader['b]) read_snapshot['a, 'b]() &'a BlockSnapshot {
	return &reader.snapshot
}

pub fn (snapshot &BlockSnapshot) has_replacement_blocks() bool {
	return transform_summary(&snapshot.transforms).has_replacement_blocks
}

pub fn (snapshot &BlockSnapshot) max_point() BlockPoint {
	row := max(0, transform_summary(&snapshot.transforms).output_rows - 1)
	return BlockPoint{ row: row, column: snapshot.line_len(row) }
}

pub fn (snapshot &BlockSnapshot) longest_row() int {
	return transform_summary(&snapshot.transforms).longest_row
}

pub fn (snapshot &BlockSnapshot) longest_row_in_range(range RowRange) int {
	mut longest := range.start
	mut longest_chars := 0
	mut cursor := locate(&snapshot.transforms, range.start, false, .right)
	for cursor.index < snapshot.transforms.len && cursor.output < range.end {
		if snapshot.transforms[cursor.index].block == none {
			start := max(range.start, cursor.output)
			end := min(range.end, cursor.output_end)
			summary := snapshot.wrap_snapshot.text_summary_for_range(RowRange{ start: cursor.input + start - cursor.output, end: cursor.input + end - cursor.output })
			if summary.longest_row_chars > longest_chars {
				longest = start + summary.longest_row
				longest_chars = summary.longest_row_chars
			}
		}
		cursor = location_at(&snapshot.transforms, cursor.index + 1)
	}
	return longest
}

pub fn (snapshot &BlockSnapshot) line_len(row int) int {
	location := locate(&snapshot.transforms, row, false, .right)
	if location.index < snapshot.transforms.len {
		if snapshot.transforms[location.index].block != none { return 0 }
		return snapshot.wrap_snapshot.line_len(location.input + row - location.output)
	}
	if row == 0 { return 0 }
	panic('row out of range')
}

pub fn (snapshot &BlockSnapshot) is_block_line(row int) bool {
	index := locate(&snapshot.transforms, row, false, .right).index
	return index < snapshot.transforms.len && snapshot.transforms[index].block != none
}

pub fn (snapshot &BlockSnapshot) is_folded_buffer_header(row int) bool {
	index := locate(&snapshot.transforms, row, false, .right).index
	if index < snapshot.transforms.len {
		if block := snapshot.transforms[index].block { return block.kind == .folded_buffer }
	}
	return false
}

pub fn (snapshot &BlockSnapshot) is_line_replaced(row int) bool {
	wrap_point := snapshot.wrap_snapshot.make_wrap_point(multibuffer.Point{ row: row }, .left)
	return snapshot.replacement_block_input_range(wrap_point.row) != none
}

pub fn (snapshot &BlockSnapshot) clip_point(point BlockPoint, bias multibuffer.Bias) BlockPoint {
	mut cursor := locate(&snapshot.transforms, point.row, false, .right)
	max_input_row := transform_summary(&snapshot.transforms).input_rows
	mut search_left := (bias == .left && cursor.input > 0) || cursor.input_end == max_input_row
	mut reversed := false
	for {
		if cursor.index >= 0 && cursor.index < snapshot.transforms.len {
			output_start := multibuffer.Point{ row: cursor.output }
			input_start := multibuffer.Point{ row: cursor.input }
			input_end := multibuffer.Point{ row: cursor.input_end }
			if block := snapshot.transforms[cursor.index].block {
				if block.is_replacement() && (((bias == .left || search_left) && point_cmp(output_start, point.point()) <= 0) || (!search_left && point_cmp(output_start, point.point()) >= 0)) {
					return BlockPoint{ row: cursor.output }
				}
			} else {
				mut input_point := WrapPoint{}
				if point.row >= cursor.output_end {
					row := cursor.input_end - 1
					input_point = snapshot.wrap_snapshot.clip_point(WrapPoint{ row: row, column: snapshot.wrap_snapshot.line_len(row) }, bias)
				} else {
					value := point_add(input_start, point_sub(point.point(), output_start))
					input_point = snapshot.wrap_snapshot.clip_point(WrapPoint{ row: value.row, column: value.column }, bias)
				}
				value := multibuffer.Point{ row: input_point.row, column: input_point.column }
				if point_cmp(value, input_start) >= 0 && point_cmp(value, input_end) < 0 {
					mapped := point_add(output_start, point_sub(value, input_start))
					return BlockPoint{ row: mapped.row, column: mapped.column }
				}
			}
			cursor = location_at(&snapshot.transforms, cursor.index + if search_left {
				-1
			} else {
				1
			})
		} else if reversed {
			return snapshot.max_point()
		} else {
			reversed = true
			search_left = !search_left
			cursor = locate(&snapshot.transforms, point.row, false, .right)
		}
	}
	return snapshot.max_point()
}

pub fn (snapshot &'a BlockSnapshot) block_point_cursor['a]() BlockPointCursor['a] {
	return BlockPointCursor['a]{ snapshot: snapshot }
}

pub fn (mut cursor BlockPointCursor['a]) reset['a]() {
	cursor.index = 0
	cursor.input_start = 0
	cursor.output_start = 0
	cursor.did_seek = false
}

pub fn (mut cursor BlockPointCursor['a]) map['a](point WrapPoint) BlockPoint {
	// The caller promises nondecreasing wrap points between resets.
	for cursor.index < cursor.snapshot.transforms.len {
		transform := &cursor.snapshot.transforms[cursor.index]
		end := cursor.input_start + transform.summary_data.input_rows
		if point.row < end { break }
		cursor.input_start = end
		cursor.output_start += transform.summary_data.output_rows
		cursor.index++
	}
	cursor.did_seek = true
	if cursor.index == cursor.snapshot.transforms.len { return cursor.snapshot.max_point() }
	if cursor.snapshot.transforms[cursor.index].block != none {
		return BlockPoint{ row: cursor.output_start }
	}
	return BlockPoint{ row: cursor.output_start + point.row - cursor.input_start, column: point.column }
}

pub fn (snapshot &BlockSnapshot) to_block_point(point WrapPoint) BlockPoint {
	location := locate(&snapshot.transforms, point.row, true, .right)
	if location.index == snapshot.transforms.len { return snapshot.max_point() }
	if snapshot.transforms[location.index].block != none {
		return BlockPoint{ row: location.output }
	}
	return BlockPoint{ row: location.output + point.row - location.input, column: point.column }
}

pub fn (snapshot &BlockSnapshot) to_wrap_point(point BlockPoint, bias multibuffer.Bias) WrapPoint {
	location := locate(&snapshot.transforms, point.row, false, .right)
	if location.index == snapshot.transforms.len { return snapshot.wrap_snapshot.max_point() }
	if block := snapshot.transforms[location.index].block {
		if block.place_below() {
			row := location.input - 1
			return WrapPoint{ row: row, column: snapshot.wrap_snapshot.line_len(row) }
		}
		if block.place_above() || bias == .left { return WrapPoint{ row: location.input } }
		row := location.input_end - 1
		return WrapPoint{ row: row, column: snapshot.wrap_snapshot.line_len(row) }
	}
	return WrapPoint{ row: location.input + point.row - location.output, column: point.column }
}

pub fn (snapshot &BlockSnapshot) replacement_block_input_range(row int) ?RowRange {
	location := locate(&snapshot.transforms, row, true, .right)
	if location.index == snapshot.transforms.len { return none }
	block := snapshot.transforms[location.index].block or { return none }
	if block.is_replacement() { return RowRange{ start: location.input, end: location.input_end } }
	return none
}

pub fn (reader &BlockMapReader['a]) row_for_block['a](id u64) ?int {
	return reader.snapshot.row_for_block(id)
}

pub fn (snapshot &BlockSnapshot) row_for_block(id u64) ?int {
	owner := snapshot.custom_blocks_by_id[id] or { return none }
	buffer_row := owner.get().start().to_point(&snapshot.wrap_snapshot.buffer).row
	wrap_row := snapshot.wrap_snapshot.make_wrap_point(multibuffer.Point{ row: buffer_row }, .left).row
	start := snapshot.wrap_snapshot.prev_row_boundary(WrapPoint{ row: wrap_row })
	end := snapshot.wrap_snapshot.next_row_boundary(WrapPoint{ row: wrap_row }) or { snapshot.wrap_snapshot.max_point().row + 1 }
	mut cursor := locate(&snapshot.transforms, start, true, .left)
	for cursor.index < snapshot.transforms.len && cursor.input <= end {
		if block := snapshot.transforms[cursor.index].block {
			if block.kind == .custom && block.id().value == id { return cursor.output }
		}
		cursor = location_at(&snapshot.transforms, cursor.index + 1)
	}
	return none
}

pub fn (snapshot &'a BlockSnapshot) blocks_in_range['a](range RowRange) []LocatedBlock['a] {
	mut cursor := locate(&snapshot.transforms, range.start, false, .left)
	for cursor.index < snapshot.transforms.len && cursor.output < range.start && cursor.output_end <= range.start {
		cursor = location_at(&snapshot.transforms, cursor.index + 1)
	}
	mut result := []LocatedBlock['a]{}
	for cursor.index < snapshot.transforms.len {
		if cursor.output > range.end { break }
		if block := snapshot.transforms[cursor.index].block {
			if cursor.output == range.end && block.height() > 0 { break }
			result << LocatedBlock['a]{ row: cursor.output, transform: &snapshot.transforms[cursor.index] }
		}
		cursor = location_at(&snapshot.transforms, cursor.index + 1)
	}
	return result
}

pub fn (located &LocatedBlock['a]) block['a]() Block {
	return (located.transform.block or { panic('missing located block') }).clone()
}

pub fn (snapshot &'a BlockSnapshot) sticky_header_excerpt['a](position f64) ?StickyHeaderExcerpt['a] {
	mut cursor := locate(&snapshot.transforms, max(0, int(position)), false, .right)
	for cursor.index >= 0 && cursor.index < snapshot.transforms.len {
		if block := snapshot.transforms[cursor.index].block {
			if block.kind in [.excerpt_boundary, .buffer_header] {
				return StickyHeaderExcerpt['a]{ transform: &snapshot.transforms[cursor.index] }
			}
			if block.is_buffer_header() { return none }
		}
		cursor = location_at(&snapshot.transforms, cursor.index - 1)
	}
	return none
}

pub fn (header &StickyHeaderExcerpt['a]) excerpt['a]() multibuffer.ExcerptBoundaryInfo {
	return (header.transform.block or { panic('missing sticky header') }).excerpt
}

pub fn (snapshot &BlockSnapshot) block_for_id(id BlockId) ?Block {
	if id.kind == .custom {
		owner := snapshot.custom_blocks_by_id[id.value] or { return none }
		return Block{ kind: .custom, custom: owner.clone() }
	}
	if id.kind == .spacer { return none }
	mut point := multibuffer.Point{}
	if id.kind == .excerpt_boundary {
		point = id.anchor.to_point(&snapshot.wrap_snapshot.buffer)
	} else {
		mut found := false
		for excerpt in snapshot.wrap_snapshot.buffer.excerpts {
			if excerpt.buffer_id == id.value {
				anchor := snapshot.wrap_snapshot.buffer.anchor_in_excerpt(excerpt.range.context.start) or { return none }
				point = anchor.to_point(&snapshot.wrap_snapshot.buffer)
				found = true
				break
			}
		}
		if !found { return none }
	}
	row := snapshot.wrap_snapshot.make_wrap_point(point, .left).row
	mut cursor := locate(&snapshot.transforms, row, true, .left)
	for cursor.index < snapshot.transforms.len {
		if block := snapshot.transforms[cursor.index].block {
			if block.id() == id { return block.clone() }
		} else if cursor.input > row {
			break
		}
		cursor = location_at(&snapshot.transforms, cursor.index + 1)
	}
	return none
}

pub fn (snapshot &'a BlockSnapshot) row_infos['a](start_row int) BlockRows['a] {
	return BlockRows['a]{ snapshot: snapshot, output_row: start_row }
}

pub fn (mut rows BlockRows['a]) next['a]() ?multibuffer.RowInfo {
	location := locate(&rows.snapshot.transforms, rows.output_row, false, .right)
	if location.index == rows.snapshot.transforms.len { return none }
	row := rows.output_row
	rows.output_row++
	if block := rows.snapshot.transforms[location.index].block_copy() {
		if !block.is_replacement() || location.output != row || block.kind == .folded_buffer {
			return multibuffer.RowInfo{}
		}
	}
	input_row := location.input + if rows.snapshot.transforms[location.index].block == none {
		row - location.output
	} else {
		0
	}
	if input_row < rows.snapshot.wrap_snapshot.lines.len {
		return rows.snapshot.wrap_snapshot.lines[input_row].info
	}
	return none
}

// Count bytes before the target row, or return the total extent if absent.
pub fn offset_for_row(text &string, target int) (int, int) {
	mut row := 0
	mut offset := 0
	for index, line in text.split('\n') {
		if index > 0 {
			row++
			offset++
		}
		if row >= target { break }
		offset += line.len
	}
	return row, offset
}
