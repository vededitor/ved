// SPDX-License-Identifier: GPL-3.0-or-later
module editormovement

pub fn left(display &DisplaySnapshot, start DisplayPoint) DisplayPoint {
	mut point := start
	if point.column > 0 {
		point.column--
	} else if point.row > 0 {
		point.row--
		point.column = display.owner.get().api.line_len(point.row)
	}
	return display.owner.get().api.clip_point(point, .left)
}

pub fn saturating_left(display &DisplaySnapshot, start DisplayPoint) DisplayPoint {
	mut point := start
	if point.column > 0 {
		point.column--
	} else if point.column == 0 {
		// If the current sofr_wrap mode is used, the column corresponding to the display is 0,
		//  which does not necessarily mean that the actual beginning of a paragraph
		if display.owner.get().api.display_point_to_fold_column(point, .left) > 0 {
			return left(display, point)
		}
	}
	return display.owner.get().api.clip_point(point, .left)
}

pub fn right(display &DisplaySnapshot, start DisplayPoint) DisplayPoint {
	mut point := start
	if point.column < display.owner.get().api.line_len(point.row) {
		point.column++
	} else if point.row < display.owner.get().api.max_point().row {
		point.row++
		point.column = 0
	}
	return display.owner.get().api.clip_point(point, .right)
}

pub fn saturating_right(display &DisplaySnapshot, start DisplayPoint) DisplayPoint {
	mut point := start
	point.column++
	return display.owner.get().api.clip_point(point, .right)
}

pub fn up(display &DisplaySnapshot, start DisplayPoint, goal SelectionGoal, preserve_column_at_start bool, details &TextLayoutDetails) (DisplayPoint, SelectionGoal) {
	return up_by_rows(display, start, 1, goal, preserve_column_at_start, details)
}

pub fn down(display &DisplaySnapshot, start DisplayPoint, goal SelectionGoal, preserve_column_at_end bool, details &TextLayoutDetails) (DisplayPoint, SelectionGoal) {
	return down_by_rows(display, start, 1, goal, preserve_column_at_end, details)
}

fn goal_x(display &DisplaySnapshot, start DisplayPoint, goal SelectionGoal, details &TextLayoutDetails) f32 {
	return match goal.kind {
		.horizontal_position, .wrapped_horizontal_position { goal.x }
		.horizontal_range { goal.range_end }
		else { display.owner.get().api.x_for_display_point(start, details) }
	}
}

pub fn up_by_rows(display &DisplaySnapshot, start DisplayPoint, row_count u32, goal SelectionGoal, preserve_column_at_start bool, details &TextLayoutDetails) (DisplayPoint, SelectionGoal) {
	x := goal_x(display, start, goal, details)
	row := if row_count > start.row { u32(0) } else { start.row - row_count }
	mut point := display.owner.get().api.clip_point(DisplayPoint{ row: row, column: display.owner.get().api.line_len(row) }, .left)
	if point.row < start.row {
		point.column = display.owner.get().api.display_column_for_x(point.row, x, details)
	} else if preserve_column_at_start {
		return start, goal
	} else {
		point = DisplayPoint{}
	}
	mut clipped := display.owner.get().api.clip_point(point, .left)
	if clipped.row < point.row { clipped = display.owner.get().api.clip_point(point, .right) }
	return clipped, SelectionGoal{ kind: .horizontal_position, x: x }
}

pub fn down_by_rows(display &DisplaySnapshot, start DisplayPoint, row_count u32, goal SelectionGoal, preserve_column_at_end bool, details &TextLayoutDetails) (DisplayPoint, SelectionGoal) {
	x := goal_x(display, start, goal, details)
	row := start.row + row_count
	mut point := display.owner.get().api.clip_point(DisplayPoint{ row: row }, .right)
	if point.row > start.row {
		point.column = display.owner.get().api.display_column_for_x(point.row, x, details)
	} else if preserve_column_at_end {
		return start, goal
	} else {
		point = display.owner.get().api.max_point()
	}
	mut clipped := display.owner.get().api.clip_point(point, .right)
	if clipped.row > point.row { clipped = display.owner.get().api.clip_point(point, .left) }
	return clipped, SelectionGoal{ kind: .horizontal_position, x: x }
}

pub fn line_beginning(display &DisplaySnapshot, point DisplayPoint) DisplayPoint {
	return display.owner.get().api.prev_line_boundary(display.owner.get().api.to_point(point))
}

pub fn indented_line_beginning(display &DisplaySnapshot, display_point DisplayPoint, stop_at_soft_boundaries bool, stop_at_indent bool) DisplayPoint {
	point := display.owner.get().api.to_point(display_point)
	soft := display.owner.get().api.clip_point(DisplayPoint{ row: display_point.row }, .right)
	indent := display.owner.get().api.to_display_point(Point{ row: point.row, column: display.buffer.owner.get().api.indent_size(point.row) })
	start := display.owner.get().api.prev_line_boundary(point)
	if stop_at_soft_boundaries && point_greater(soft, indent) && display_point != soft {
		return soft
	}
	if stop_at_indent && (point_greater(display_point, indent) || display_point == start) {
		return indent
	}
	return start
}

pub fn line_end(display &DisplaySnapshot, point DisplayPoint, stop_at_soft_boundaries bool) DisplayPoint {
	soft := display.owner.get().api.clip_point(DisplayPoint{ row: point.row, column: display.owner.get().api.line_len(point.row) }, .left)
	if stop_at_soft_boundaries && point != soft { return soft }
	return display.owner.get().api.next_line_boundary(display.owner.get().api.to_point(point))
}

pub fn start_of_excerpt(display &DisplaySnapshot, point DisplayPoint, direction Direction) DisplayPoint {
	raw := display.owner.get().api.display_point_to_point(point, .left)
	excerpt := display.buffer.owner.get().api.excerpt_containing(PointRange{raw, raw}) or { return point }
	if direction == .prev {
		anchor := display.owner.get().api.anchor_in_excerpt(excerpt.start) or { return point }
		mut start := display.owner.get().api.anchor_to_display_point(anchor)
		if !point_less(start, point) && start.row > 0 {
			previous := display.buffer.owner.get().api.excerpt_before(anchor) or { return point }
			if preceding := display.owner.get().api.anchor_in_excerpt(previous.start) {
				start = display.owner.get().api.anchor_to_display_point(preceding)
			}
		}
		return start
	}
	anchor := display.owner.get().api.anchor_in_excerpt(excerpt.end) or { return point }
	mut end := display.owner.get().api.anchor_to_display_point(anchor)
	end.row++
	return display.owner.get().api.clip_point(end, .right)
}

pub fn end_of_excerpt(display &DisplaySnapshot, point DisplayPoint, direction Direction) DisplayPoint {
	raw := display.owner.get().api.display_point_to_point(point, .left)
	excerpt := display.buffer.owner.get().api.excerpt_containing(PointRange{raw, raw}) or { return point }
	if direction == .prev {
		anchor := display.owner.get().api.anchor_in_excerpt(excerpt.start) or { return point }
		mut start := display.owner.get().api.anchor_to_display_point(anchor)
		if start.row > 0 { start.row-- }
		start = display.owner.get().api.clip_point(start, .left)
		start.column = 0
		return start
	}
	anchor := display.owner.get().api.anchor_in_excerpt(excerpt.end) or { return point }
	mut end := display.owner.get().api.anchor_to_display_point(anchor)
	end.column = 0
	if !point_greater(end, point) {
		end.row++
		raw_end := display.owner.get().api.display_point_to_point(end, .right)
		next := display.buffer.owner.get().api.excerpt_containing(PointRange{raw_end, raw_end}) or { return point }
		if next_end := display.owner.get().api.anchor_in_excerpt(next.end) {
			end = display.owner.get().api.anchor_to_display_point(next_end)
		}
		end.column = 0
	}
	return end
}

pub fn split_display_range_by_lines(display &DisplaySnapshot, range DisplayRange) []DisplayRange {
	mut result := []DisplayRange{}
	mut start := range.start
	// Loop over all the covered rows until the one containing the range end
	for row in range.start.row .. range.end.row {
		end := display.owner.get().api.clip_point(DisplayPoint{ row: row, column: display.owner.get().api.line_len(row) }, .left)
		if start != end { result << DisplayRange{start, end} }
		start = display.owner.get().api.clip_point(DisplayPoint{ row: row + 1 }, .left)
	}
	// Add the final range from the start of the last end to the original range end.
	result << DisplayRange{start, range.end}
	return result
}
