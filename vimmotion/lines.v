// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

import math

fn movement_left(snapshot &DisplaySnapshot, from Point) Point {
	mut point := from
	if point.column > 0 {
		point.column--
	} else if point.row > 0 {
		point.row--
		point.column = snapshot.line_len(point.row)
	}
	return snapshot.clip(point, .left)
}

fn saturating_left(snapshot &DisplaySnapshot, from Point) Point {
	mut point := from
	if point.column > 0 {
		point.column--
	} else if snapshot.project(ProjectionRequest{ kind: .to_fold, point: point, bias: .left }).point.column > 0 {
		return movement_left(snapshot, point)
	}
	return snapshot.clip(point, .left)
}

fn movement_right(snapshot &DisplaySnapshot, from Point) Point {
	mut point := from
	if point.column < snapshot.line_len(point.row) {
		point.column++
	} else if point.row < snapshot.max_point().row {
		point.row++
		point.column = 0
	}
	return snapshot.clip(point, .right)
}

fn saturating_right(snapshot &DisplaySnapshot, point Point) Point {
	return snapshot.clip(Point{ row: point.row, column: point.column + 1 }, .right)
}

pub fn left(snapshot &DisplaySnapshot, from Point, times int) Point {
	mut point := from
	for _ in 0 .. times {
		point = saturating_left(snapshot, point)
		if point.column == 0 { break }
	}
	return point
}

pub fn wrapping_left(snapshot &DisplaySnapshot, from Point, times int) Point {
	mut point := from
	for _ in 0 .. times {
		point = movement_left(snapshot, point)
		if point == Point{} { break }
	}
	return point
}

pub fn wrapping_right(snapshot &DisplaySnapshot, from Point, times int) Point {
	mut point := from
	for _ in 0 .. times {
		point = wrapping_right_single(snapshot, point)
		if point == snapshot.max_point() { break }
	}
	return point
}

pub fn wrapping_right_single(snapshot &DisplaySnapshot, point Point) Point {
	next := snapshot.clip(Point{ row: point.row, column: point.column + 1 }, .right)
	if next == point && next.row != snapshot.max_point().row { return Point{ row: next.row + 1 } }
	return next
}

pub fn up_down_buffer_rows(snapshot &DisplaySnapshot, from Point, initial_goal SelectionGoal, amount int, layout &TextLayoutDetails) MoveResult {
	mut point := from
	mut goal := initial_goal
	mut times := amount
	bias := if times < 0 { Bias.left } else { Bias.right }
	for snapshot.project(ProjectionRequest{ kind: .folded_header, value: point.row }).flag {
		if times < 0 {
			point = snapshot.project(ProjectionRequest{ kind: .movement_up, point: point, goal: goal, layout: *layout }).point
			times++
		} else if times > 0 {
			point = snapshot.project(ProjectionRequest{ kind: .movement_down, point: point, goal: goal, layout: *layout }).point
			times--
		} else {
			break
		}
	}
	start := snapshot.project(ProjectionRequest{ kind: .to_fold, point: point, bias: .left }).point
	start_clip := snapshot.project(ProjectionRequest{ kind: .clip_fold, point: Point{ row: start.row }, bias: .left }).point
	begin_line := snapshot.project(ProjectionRequest{ kind: .from_fold, point: start_clip }).point
	select_nth := point.row - begin_line.row
	mut goal_wrap := select_nth
	mut goal_x := f64(0)
	match goal.kind {
		.wrapped_horizontal_position {
			goal_wrap = goal.wrapped_row
			goal_x = goal.x
		}
		.horizontal_range { goal_x = f64(f32(goal.end)) }
		.horizontal_position { goal_x = f64(f32(goal.x)) }
		.none {
			goal_x = snapshot.project(ProjectionRequest{ kind: .x_for_point, point: point, layout: *layout }).x
			goal = SelectionGoal{ kind: .wrapped_horizontal_position, wrapped_row: select_nth, x: goal_x }
		}
	}
	target := start.row + times
	new_row := int_min(int_max(target, 0), snapshot.project(ProjectionRequest{ kind: .fold_max }).point.row)
	fold_clip := snapshot.project(ProjectionRequest{ kind: .clip_fold, point: Point{ row: new_row }, bias: bias }).point
	mut begin_folded_line := snapshot.project(ProjectionRequest{ kind: .from_fold, point: fold_clip }).point
	mut i := 0
	for i < goal_wrap && begin_folded_line.row < snapshot.max_point().row {
		next := Point{ row: begin_folded_line.row + 1 }
		if snapshot.project(ProjectionRequest{ kind: .to_fold, point: next, bias: bias }).point.row != new_row {
			break
		}
		i++
		begin_folded_line = next
	}
	column := if i == goal_wrap {
		snapshot.project(ProjectionRequest{ kind: .column_for_x, value: begin_folded_line.row, x: goal_x, layout: *layout }).value
	} else {
		snapshot.line_len(begin_folded_line.row)
	}
	target_point := Point{ row: begin_folded_line.row, column: column }
	mut clipped := snapshot.clip(target_point, bias)
	// Inlay clipping can land on the next row. Re-clip left to stay on the
	// intended row (upstream issue #29134).
	if clipped.row > target_point.row { clipped = snapshot.clip(target_point, .left) }
	return MoveResult{ point: clipped, goal: goal }
}

pub fn down_display(snapshot &DisplaySnapshot, from Point, initial_goal SelectionGoal, times int, layout &TextLayoutDetails) MoveResult {
	mut point := from
	mut goal := initial_goal
	for _ in 0 .. times {
		result := snapshot.project(ProjectionRequest{ kind: .movement_down, point: point, goal: goal, layout: *layout })
		point = result.point
		goal = result.goal
	}
	return MoveResult{ point: point, goal: goal }
}

pub fn up_display(snapshot &DisplaySnapshot, from Point, initial_goal SelectionGoal, times int, layout &TextLayoutDetails) MoveResult {
	mut point := from
	mut goal := initial_goal
	for _ in 0 .. times {
		result := snapshot.project(ProjectionRequest{ kind: .movement_up, point: point, goal: goal, layout: *layout })
		point = result.point
		goal = result.goal
	}
	return MoveResult{ point: point, goal: goal }
}

pub fn right(snapshot &DisplaySnapshot, from Point, times int) Point {
	mut point := from
	for _ in 0 .. times {
		next := saturating_right(snapshot, point)
		if next == point { break }
		point = next
	}
	return point
}

pub fn next_char(snapshot &DisplaySnapshot, point Point, allow_cross_newline bool) Point {
	mut next := point
	mut maximum := snapshot.line_len(next.row)
	if !allow_cross_newline { maximum-- }
	if next.column < maximum {
		next.column++
	} else if point_lt(next, snapshot.max_point()) && allow_cross_newline {
		next.row++
		next.column = 0
	}
	return snapshot.clip_ignoring_line_ends(next, .right)
}

pub fn first_non_whitespace(snapshot &DisplaySnapshot, display_lines bool, from Point) Point {
	classifier := classifier_at(snapshot, from)
	mut start := snapshot.to_offset(start_of_line(snapshot, display_lines, from), .left)
	for index := snapshot.char_index(start); index < snapshot.characters.len; index++ {
		character := snapshot.characters[index]
		if character.value == `\n` { return from }
		start = character.offset
		if classifier.kind(character.value, false) != .whitespace { break }
	}
	return snapshot.from_offset(start)
}

pub fn last_non_whitespace(snapshot &DisplaySnapshot, from Point, count int) Point {
	classifier := classifier_at(snapshot, from)
	mut end := snapshot.to_offset(end_of_line(snapshot, false, from, count), .left)
	// Clipping can already have moved one character back from the line end.
	if ch := snapshot.char_at(end) {
		if classifier.kind(ch, false) != .whitespace { return snapshot.from_offset(end) }
	}
	for index := snapshot.char_index(end) - 1; index >= 0; index-- {
		character := snapshot.characters[index]
		if character.value == `\n` { break }
		end = character.offset
		if classifier.kind(character.value, false) != .whitespace { break }
	}
	return snapshot.from_offset(end)
}

pub fn start_of_line(snapshot &DisplaySnapshot, display_lines bool, point Point) Point {
	if display_lines { return snapshot.clip(Point{ row: point.row }, .right) }
	return snapshot.prev_line_boundary(snapshot.to_buffer(point)).point
}

pub fn middle_of_line(snapshot &DisplaySnapshot, display_lines bool, point Point, times ?int) Point {
	mut percent := f64(0.5)
	if count := times {
		if count <= 100 { percent = f64(count) / 100.0 }
	}
	if display_lines {
		return snapshot.clip(Point{ row: point.row, column: int(f64(snapshot.line_len(point.row)) * percent) }, .left)
	}
	buffer_point := snapshot.to_buffer(point)
	return snapshot.clip(snapshot.from_buffer(Point{ row: buffer_point.row, column: int(f64(snapshot.raw_line_len(buffer_point.row)) * percent) }), .left)
}

pub fn end_of_line(snapshot &DisplaySnapshot, display_lines bool, from Point, times int) Point {
	point := if times > 1 { snapshot.relative_row(from, times - 1) } else { from }
	if display_lines {
		return snapshot.clip(Point{ row: point.row, column: snapshot.line_len(point.row) }, .left)
	}
	return snapshot.clip(snapshot.next_line_boundary(snapshot.to_buffer(point)).point, .left)
}

pub fn start_of_paragraph(snapshot &DisplaySnapshot, from Point, count int) Point {
	point := snapshot.to_buffer(from)
	if point.row == 0 { return Point{} }
	mut remaining := count
	mut found_non_empty := false
	for row := point.row; row >= 0; row-- {
		empty := snapshot.raw_line_len(row) == 0
		if found_non_empty && empty {
			if remaining <= 1 { return snapshot.from_buffer(Point{ row: row }) }
			remaining--
			found_non_empty = false
		}
		found_non_empty = found_non_empty || !empty
	}
	return Point{}
}

pub fn end_of_paragraph(snapshot &DisplaySnapshot, from Point, count int) Point {
	point := snapshot.to_buffer(from)
	if point.row == snapshot.raw_max_point().row { return snapshot.max_point() }
	mut remaining := count
	mut found_non_empty := false
	for row := point.row; row <= snapshot.raw_max_point().row; row++ {
		empty := snapshot.raw_line_len(row) == 0
		if found_non_empty && empty {
			if remaining <= 1 { return snapshot.from_buffer(Point{ row: row }) }
			remaining--
			found_non_empty = false
		}
		found_non_empty = found_non_empty || !empty
	}
	return snapshot.max_point()
}

pub fn go_to_line(snapshot &DisplaySnapshot, from Point, line int) Point {
	point := snapshot.to_buffer(from)
	// The host implements point_to_buffer_point + anchor_in_excerpt, keeping
	// the source's distinction between a missing excerpt and a clipped line.
	reply := snapshot.project(ProjectionRequest{ kind: .buffer_line, point: point, value: int_max(0, line - 1) })
	if !reply.present { return from }
	return snapshot.clip(snapshot.from_buffer(reply.point), .left)
}

pub fn start_of_document(snapshot &DisplaySnapshot, from Point, times ?int) Point {
	if count := times { return go_to_line(snapshot, from, count) }
	point := snapshot.to_buffer(from)
	return snapshot.clip(snapshot.from_buffer(snapshot.raw_clip(Point{ column: point.column }, .left)), .left)
}

pub fn end_of_document(snapshot &DisplaySnapshot, from Point, times ?int) Point {
	if count := times { return go_to_line(snapshot, from, count) }
	point := snapshot.to_buffer(from)
	return snapshot.clip(snapshot.from_buffer(snapshot.raw_clip(Point{ row: snapshot.raw_max_point().row, column: point.column }, .left)), .left)
}

// Source percentage rounding is ceil(count * number-of-lines / 100).
pub fn go_to_percentage(snapshot &DisplaySnapshot, point Point, count int) Point {
	target := (i64(count) * i64(snapshot.raw_max_point().row + 1) + 99) / 100
	return snapshot.clip(Point{ row: int(int_max(0, int(target) - 1)), column: point.column }, .left)
}

pub fn next_line_start(snapshot &DisplaySnapshot, point Point, times int) Point {
	return first_non_whitespace(snapshot, false, snapshot.relative_row(point, times))
}

pub fn previous_line_start(snapshot &DisplaySnapshot, point Point, times int) Point {
	return first_non_whitespace(snapshot, false, snapshot.relative_row(point, -times))
}

pub fn go_to_column(snapshot &DisplaySnapshot, point Point, times int) Point {
	return right(snapshot, snapshot.relative_row(point, 0), int_max(0, times - 1))
}

pub fn next_line_end(snapshot &DisplaySnapshot, from Point, times int) Point {
	point := if times > 1 { snapshot.relative_row(from, times - 1) } else { from }
	return end_of_line(snapshot, false, point, 1)
}

pub fn window_top(snapshot &DisplaySnapshot, point Point, layout &TextLayoutDetails, count int) MoveResult {
	first := layout.scroll_top
	mut times := count
	if first.row != 0 && int(layout.vertical_scroll_margin) > times {
		times = int(math.ceil(layout.vertical_scroll_margin))
	}
	mut row := int_min(first.row + times, snapshot.max_point().row)
	if visible := layout.visible_rows { row = int_min(row, first.row + int(visible)) }
	column := int_min(point.column, snapshot.line_len(first.row))
	return MoveResult{ point: snapshot.clip(Point{ row: row, column: column }, .left) }
}

pub fn window_middle(snapshot &DisplaySnapshot, point Point, layout &TextLayoutDetails) MoveResult {
	if visible := layout.visible_rows {
		first := layout.scroll_top
		maximum := int_min(int(visible), snapshot.max_point().row - first.row)
		row := int_min(first.row + maximum / 2, snapshot.max_point().row)
		return MoveResult{ point: snapshot.clip(Point{ row: row, column: int_min(point.column, snapshot.line_len(row)) }, .left) }
	}
	return MoveResult{ point: point }
}

pub fn window_bottom(snapshot &DisplaySnapshot, point Point, layout &TextLayoutDetails, count int) MoveResult {
	if visible := layout.visible_rows {
		first := layout.scroll_top
		bottom := first.row + int_max(0, int(math.floor(visible + layout.scroll_y - 1.0)))
		mut times := count
		if bottom < snapshot.max_point().row && int(layout.vertical_scroll_margin) > times {
			times = int(math.ceil(layout.vertical_scroll_margin))
		}
		capped := int_min(bottom, snapshot.max_point().row)
		row := int_max(first.row, int_max(0, capped - times))
		return MoveResult{ point: snapshot.clip(Point{ row: row, column: int_min(point.column, snapshot.line_len(row)) }, .left) }
	}
	return MoveResult{ point: point }
}
