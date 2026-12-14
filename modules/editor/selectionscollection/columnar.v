// SPDX-License-Identifier: GPL-3.0-or-later
module selectionscollection

pub fn (mut c SelectionsCollection) build_columnar_selection(snapshot &DisplaySnapshot, row u32, positions Range[f32], reversed bool, details TextLayoutDetails) ?Selection[Point] {
	h := snapshot.handle.get()
	if (h.api.is_block_line)(h.id, row) { return none }
	is_empty := positions.start == positions.end
	line_len := (h.api.line_len)(h.id, row)
	start_col := (h.api.closest_index_for_x)(h.id, row, positions.start, details)
	mut start := DisplayPoint{ row: row, column: minimum(start_col, line_len) }
	mut end := start
	if !is_empty {
		if start_col >= line_len { return none }
		start = DisplayPoint{ row: row, column: start_col }
		end = DisplayPoint{ row: row, column: (h.api.closest_index_for_x)(h.id, row, positions.end, details) }
	}
	return Selection[Point]{ id: c.allocate_selection_id(), start: display_to_point(start, .left, snapshot), end: display_to_point(end, .left, snapshot), reversed: reversed, goal: SelectionGoal{ kind: .horizontal_range, start: positions.start, end: positions.end } }
}

pub fn (mut c SelectionsCollection) build_columnar_selections_from_tab_expanded_columns(mut rows ColumnarRows, queries &[]ColumnarQuery) []OptionalSelection {
	mut row_queries := []RowQuery{}
	for query in queries { row_queries << RowQuery{ row: query.row, columns: query.columns } }
	points := rows.points_for_rows(&row_queries)
	mut result := []OptionalSelection{}
	for index in 0 .. minimum(points.len, queries.len) {
		if range := points[index].value {
			result << OptionalSelection{ value: Selection[Point]{ id: c.allocate_selection_id(), start: range.start, end: range.end, reversed: queries[index].reversed } }
		} else {
			result << OptionalSelection{}
		}
	}
	return result
}

pub fn (mut c SelectionsCollection) find_next_columnar_selection_by_display_row(snapshot &DisplaySnapshot, start_row u32, end_row u32, above bool, positions Range[f32], reversed bool, details TextLayoutDetails) ?Selection[Point] {
	mut row := start_row
	for row != end_row {
		if above { row-- } else { row++ }
		if selection := c.build_columnar_selection(snapshot, row, positions, reversed, details) {
			return selection
		}
	}
	return none
}

fn next_tab_row(row u32, above bool, max_row u32) ?u32 {
	if above {
		if row == 0 { return none }
		return row - 1
	}
	if row == u32(0xffffffff) || row + 1 > max_row { return none }
	return row + 1
}

pub fn (mut c SelectionsCollection) find_next_columnar_selections_by_buffer_row(snapshot &DisplaySnapshot, mut rows ColumnarRows, queries &[]NextColumnarQuery, above bool) []OptionalSelection {
	h := snapshot.handle.get()
	max_row := (h.api.max_tab_row)(h.id)
	mut pending := map[u32][]int{}
	mut answers := []OptionalPointRange{len: queries.len}
	for index, query in queries {
		if query.columns.start > query.columns.end { continue }
		point := if above { query.selection.start } else { query.selection.end }
		if row := next_tab_row((h.api.point_to_tab_row)(h.id, point, .left), above, max_row) {
			pending[row] << index
		}
	}
	for pending.len > 0 {
		mut keys := pending.keys()
		keys.sort()
		row := if above { keys.last() } else { keys[0] }
		indices := pending[row].clone()
		pending.delete(row)
		if hidden := (h.api.fully_replaced_tab_rows)(h.id, row) {
			boundary := if above { hidden.start } else { hidden.end }
			if next := next_tab_row(boundary, above, max_row) {
				for index in indices { pending[next] << index }
			}
			continue
		}
		mut row_queries := []RowQuery{}
		for index in indices {
			row_queries << RowQuery{ row: row, columns: queries[index].columns }
		}
		points := rows.points_for_rows(&row_queries)
		for position in 0 .. minimum(indices.len, points.len) {
			index := indices[position]
			if range := points[position].value {
				answers[index] = OptionalPointRange{ value: range }
			} else if next := next_tab_row(row, above, max_row) {
				pending[next] << index
			}
		}
	}
	mut result := []OptionalSelection{}
	for index, answer in answers {
		if range := answer.value {
			result << OptionalSelection{ value: Selection[Point]{ id: c.allocate_selection_id(), start: range.start, end: range.end, reversed: queries[index].selection.reversed } }
		} else {
			result << OptionalSelection{}
		}
	}
	return result
}
