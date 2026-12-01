// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed columnar_selection.rs; all source positions refer to the pinned revision.
module columnarselection

import math

// columnar_selection.rs:16. The Rust &'a DisplaySnapshot remains a checked borrow.
fn new_rows['a](snapshot &'a DisplaySnapshot) ColumnarSelectionRows['a] {
	return ColumnarSelectionRows['a]{ snapshot: snapshot }
}

// columnar_selection.rs:20. Batch endpoints in row/byte order and reuse one forward cursor.
fn (rows &ColumnarSelectionRows['a]) columns_for_ranges['a](ranges &[]PointRange) []ColumnRange {
	mut endpoints := []Endpoint{cap: ranges.len * 2}
	for index, range in ranges {
		endpoints << Endpoint{ point: rows.snapshot.host.point_to_tab(rows.snapshot, range.start), index: index }
		endpoints << Endpoint{ point: rows.snapshot.host.point_to_tab(rows.snapshot, range.end), index: index, end: true }
	}
	endpoints.sort_with_compare(endpoint_less)
	mut answers := []ColumnRange{len: ranges.len}
	mut first := 0
	for first < endpoints.len {
		row := endpoints[first].point.row
		mut text := rows.row(row)
		mut cursor := text.forward_cursor()
		for first < endpoints.len && endpoints[first].point.row == row {
			endpoint := endpoints[first]
			text.floor_forward(mut cursor, endpoint.point.column)
			if endpoint.end {
				answers[endpoint.index].end = cursor.column
			} else {
				answers[endpoint.index].start = cursor.column
			}
			first++
		}
	}
	for mut answer in answers {
		start := answer.start
		answer.start = math.min(start, answer.end)
		answer.end = math.max(start, answer.end)
	}
	return answers
}

// columnar_selection.rs:50. Invalid and empty-row selections retain None independently.
fn (rows &ColumnarSelectionRows['a]) points_for_rows['a](queries &[]RowQuery) []PointResult {
	mut endpoints := []Endpoint{}
	mut answers := []PointResult{len: queries.len}
	if rows.snapshot.tab_rows.len == 0 { return answers }
	max_row := u32(rows.snapshot.tab_rows.len - 1)
	for index, query in queries {
		if query.row <= max_row && query.columns.start <= query.columns.end {
			endpoints << Endpoint{ point: Point{query.row, query.columns.start}, index: index }
			if query.columns.start != query.columns.end {
				endpoints << Endpoint{ point: Point{query.row, query.columns.end}, index: index, end: true }
			}
		}
	}
	endpoints.sort_with_compare(query_endpoint_less)
	mut first := 0
	for first < endpoints.len {
		row := endpoints[first].point.row
		length := rows.snapshot.tab_rows[row].length
		mut text := rows.row(row)
		mut cursor := text.cursor(0)
		mut column := u32(0)
		mut preceding := ?Preceding(none)
		mut buffer_cursor := []BufferRowCursor['a]{}
		for first < endpoints.len && endpoints[first].point.row == row {
			endpoint := endpoints[first]
			first++
			goal := endpoint.point.column
			columns := queries[endpoint.index].columns
			if (endpoint.end && !answers[endpoint.index].valid)
				|| (!endpoint.end && columns.start != columns.end && goal >= length) {
				continue
			}
			text.advance_columns(mut cursor, goal - column)
			column = goal
			if !endpoint.end && columns.start != columns.end && cursor.byte() == length { continue }
			point := rows.point_for_cursor(row, mut text, cursor, preceding, mut buffer_cursor)
			preceding = Preceding{ byte: cursor.byte(), point: point }
			if p := point {
				if endpoint.end {
					start := answers[endpoint.index].value.start
					answers[endpoint.index] = PointResult{ valid: true, value: ordered_pair(start, p) }
				} else {
					answers[endpoint.index] = PointResult{ valid: true, value: PointPair{p, p} }
				}
			} else {
				answers[endpoint.index] = PointResult{}
			}
		}
	}
	return answers
}

fn ordered_pair(start Point, end Point) PointPair {
	return if end.less(start) { PointPair{end, start} } else { PointPair{start, end} }
}

// columnar_selection.rs:123. Project backward until both display and original-buffer
// grapheme boundaries agree; the previous endpoint supplies a monotone frontier.
fn (rows &ColumnarSelectionRows['a]) point_for_cursor['a](row u32, mut text RowText['a], initial BoundaryCursor,
	preceding ?Preceding, mut buffer_cursor []BufferRowCursor['a]) ?Point {
	mut cursor := initial
	frontier := if previous := preceding { previous.byte } else { u32(0) }
	mut backward_buffer_cursor := []BufferRowCursor['a]{}
	if buffer_cursor.len > 0 { buffer_cursor[0].reverse = none }
	for {
		if previous := preceding {
			if cursor.byte() <= previous.byte { return previous.point }
		}
		tab_point := Point{row, cursor.byte()}
		fold_point := rows.snapshot.host.tab_to_fold(rows.snapshot, tab_point)
		if range := rows.snapshot.host.placeholder_range(rows.snapshot, fold_point) {
			if range.start.less(fold_point) {
				start := rows.snapshot.host.fold_to_tab(rows.snapshot, range.start)
				text.retreat_to(mut cursor, math.max(start.column, frontier))
				continue
			}
		}
		point := rows.snapshot.host.tab_to_point(rows.snapshot, tab_point)
		display_point := rows.snapshot.host.point_to_display(rows.snapshot, point)
		hidden := rows.snapshot.host.is_block_line(rows.snapshot, display_point.row)
		canonical := rows.snapshot.host.point_to_tab(rows.snapshot, point)
		if !hidden && canonical == tab_point
			&& rows.floor_buffer_point(mut buffer_cursor, mut backward_buffer_cursor, point) == point {
			return point
		}
		mut previous := Point{}
		if hidden && canonical == tab_point {
			hidden_fold_start := rows.snapshot.host.display_to_fold(rows.snapshot, Point{display_point.row, 0})
			hidden_start := rows.snapshot.host.fold_to_tab(rows.snapshot, hidden_fold_start)
			if hidden_start.row != row { return none }
			if hidden_start.less(tab_point) {
				previous = hidden_start
			} else {
				if hidden_start.column == 0 { return none }
				previous = Point{row, hidden_start.column - 1}
			}
		} else if canonical.less(tab_point) {
			previous = canonical
		} else {
			mut previous_buffer := Point{}
			if point.column > 0 {
				previous_buffer = rows.floor_buffer_point(mut buffer_cursor, mut backward_buffer_cursor, Point{point.row, point.column - 1})
			} else {
				if point.row == 0 { return none }
				previous_row := point.row - 1
				previous_buffer = Point{previous_row, rows.snapshot.buffer_rows[previous_row].length}
			}
			previous = rows.snapshot.host.point_to_tab(rows.snapshot, previous_buffer)
		}
		if previous.row != row { return none }
		if previous.less(tab_point) {
			text.retreat_to(mut cursor, math.max(previous.column, frontier))
		} else {
			text.previous_boundary(mut cursor) or { return none }
		}
	}
	return none
}

// columnar_selection.rs:211. The one-element arrays represent movable Option slots.
// pop() transfers an owned row cache, preserving its borrowed snapshot strings.
fn (rows &ColumnarSelectionRows['a]) floor_buffer_point['a](mut forward []BufferRowCursor['a],
	mut backward []BufferRowCursor['a], point Point) Point {
	if forward.len == 0 || forward[0].row < point.row {
		backward.clear()
		if forward.len > 0 { backward << forward.pop() }
		forward << rows.buffer_row_cursor(point.row)
	}
	if forward.len > 0 && forward[0].row == point.row {
		return floor_cursor(mut forward[0], point)
	}
	if backward.len == 0 || backward[0].row != point.row {
		backward.clear()
		mut cursor := rows.buffer_row_cursor(point.row)
		cursor.reverse = cursor.text.floor_at(point.column)
		backward << cursor
	}
	return floor_cursor(mut backward[0], point)
}

fn floor_cursor['a](mut cursor BufferRowCursor['a], point Point) Point {
	if cursor.reverse == none {
		cursor.text.floor_forward(mut cursor.forward, point.column)
		cursor.reverse = cursor.forward.boundary
	}
	mut boundary := cursor.reverse or { panic('buffer boundary initialized') }
	cursor.text.retreat_to(mut boundary, point.column)
	cursor.reverse = boundary
	return Point{point.row, boundary.byte()}
}

// columnar_selection.rs:245.
fn (rows &ColumnarSelectionRows['a]) buffer_row_cursor['a](row u32) BufferRowCursor['a] {
	text := rows.buffer_row(row)
	forward := text.forward_cursor()
	return BufferRowCursor['a]{ row: row, text: text, forward: forward }
}

// columnar_selection.rs:256. The buffer summary chooses the byte-equals-char fast path.
fn (rows &ColumnarSelectionRows['a]) buffer_row['a](row u32) RowText['a] {
	return row_text(&rows.snapshot.buffer_rows[row])
}

// columnar_selection.rs:268. The fold summary and tab row length come from the
// typed sibling snapshot; highlighting and diagnostics are disabled by its contract.
fn (rows &ColumnarSelectionRows['a]) row['a](row u32) RowText['a] {
	return row_text_with_tabs(&rows.snapshot.tab_rows[row])
}
