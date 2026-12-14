// SPDX-License-Identifier: GPL-3.0-or-later
module editorselection

import modules.editor.columnarselection

fn same_selection(a Selection, b Selection) bool {
	return a.id == b.id && a.start == b.start && a.end == b.end && a.reversed == b.reversed && a.goal == b.goal
}

pub fn retain_add_selection_goals(mut state AddState, unchanged &map[u64]bool, removed &map[u64]bool, current &map[u64]Selection) {
	mut groups := []AddGroup{}
	for old in state.groups {
		mut group := old.clone()
		mut clear := group.stack.len == 0 || !(group.stack[0] in unchanged)
		for id in group.stack { if !(id in unchanged) && !(id in removed) { clear = true } }
		if clear { group.goal_source = none }
		group.stack = group.stack.filter(it in current)
		if group.stack.len > 0 && (state.skip_soft_wrap || group.stack.len > 1) { groups << group }
	}
	state.groups = groups
}

pub fn reconcile_add_selection_groups(mut state AddState, previous &[]Selection, current &[]Selection) {
	mut current_by_id := map[u64]Selection{}
	for s in current { current_by_id[s.id] = s }
	mut unchanged := map[u64]bool{}
	mut removed := map[u64]bool{}
	for s in previous {
		if now := current_by_id[s.id] {
			if same_selection(now, s) { unchanged[s.id] = true }
		} else {
			mut overlaps := false
			for now in current {
				if now.end < s.start { continue }
				if now.start > s.end { break }
				if now.start == now.end || s.start == s.end {
					overlaps = now.start <= s.end && s.start <= now.end
				} else {
					overlaps = now.start < s.end && s.start < now.end
				}
				if overlaps { break }
			}
			if !overlaps { removed[s.id] = true }
		}
	}
	retain_add_selection_goals(mut state, &unchanged, &removed, &current_by_id)
}

fn resolve_add_selection_anchors(selections &[]Selection, snapshot &Snapshot) []Selection {
	mut result := []Selection{}
	for s in selections {
		if !s.anchored || snapshot.can_resolve(s.start_anchor) && snapshot.can_resolve(s.end_anchor) {
			result << snapshot.resolve_selection(s)
		}
	}
	return result
}

pub fn (mut e Editor) invalidate_add_selection_goals_after_change(previous ?[]Selection) {
	before := previous or {
		e.add_selections_state = none
		return
	}
	mut current := map[u64]Selection{}
	for s in e.selections.values { current[s.id] = s }
	mut unchanged := map[u64]bool{}
	mut removed := map[u64]bool{}
	for s in before {
		if now := current[s.id] {
			if now == s { unchanged[s.id] = true }
		} else {
			removed[s.id] = true
		}
	}
	if old := e.add_selections_state {
		mut state := old.clone()
		retain_add_selection_goals(mut state, &unchanged, &removed, &current)
		e.add_selections_state = if state.groups.len > 0 { ?AddState(state) } else { none }
	}
}

// The bridge borrows the real rank-93 snapshot and returns owned answers. No
// borrowed RowText/ColumnarSelectionRows escapes these helper calls.
fn columns_for_ranges(snapshot &Snapshot, ranges &[]Range) []ColumnRange {
	if col := snapshot.columnar {
		mut points := []columnarselection.PointRange{}
		for r in ranges {
			a := snapshot.point(r.start)
			b := snapshot.point(r.end)
			points << columnarselection.PointRange{ start: columnarselection.Point{u32(a.row), u32(a.column)}, end: columnarselection.Point{u32(b.row), u32(b.column)} }
		}
		answers := columnarselection.columns_for_ranges(&col, &points)
		mut result := []ColumnRange{}
		for i in 0 .. answers.len() {
			a := answers.at(i)
			result << ColumnRange{a.start, a.end}
		}
		return result
	}
	panic('missing ColumnarSelectionRows display snapshot adapter')
}

fn tab_point(snapshot &Snapshot, offset int) Point {
	p := snapshot.point(offset)
	if col := snapshot.columnar {
		result := col.host.point_to_tab(&col, columnarselection.Point{u32(p.row), u32(p.column)})
		return Point{int(result.row), int(result.column)}
	}
	panic('missing point-to-tab snapshot adapter')
}

fn points_for_row(snapshot &Snapshot, row int, columns ColumnRange) ?Range {
	if row < 0 { return none }
	if col := snapshot.columnar {
		queries := [columnarselection.RowQuery{ row: u32(row), columns: columnarselection.ColumnRange{columns.start, columns.end} }]
		answers := columnarselection.points_for_rows(&col, &queries)
		if answers.len() > 0 && answers.at(0).valid {
			value := answers.at(0).value
			return Range{snapshot.offset(Point{int(value.start.row), int(value.start.column)}), snapshot.offset(Point{int(value.end.row), int(value.end.column)})}
		}
		return none
	}
	panic('missing ColumnarSelectionRows display snapshot adapter')
}

fn hidden_tab_row(snapshot &Snapshot, row int) ?Range {
	for r in snapshot.hidden_tab_rows { if row >= r.start && row <= r.end { return r } }
	return none
}

fn goal_source(snapshot &Snapshot, s Selection) AnchorRange {
	return AnchorRange{snapshot.anchor(s.start, .right), snapshot.anchor(s.end, if s.start == s.end {
		Bias.right
	} else {
		Bias.left
	})}
}

fn (mut e Editor) make_selection(range Range, reversed bool, goal Goal) Selection {
	id := e.selections.next_id
	e.selections.next_id++
	return Selection{ id: id, start: imin(range.start, range.end), end: imax(range.start, range.end), reversed: reversed, goal: goal }
}

fn (mut e Editor) display_columnar_selection(snapshot &Snapshot, row int, positions Goal, reversed bool) ?Selection {
	if row < 0 || row >= snapshot.rows.len || snapshot.is_block_line(row) { return none }
	layout := &snapshot.rows[row]
	if positions.start > layout.width { return none }
	start := snapshot.display_offset(Point{row, layout.closest_index_for_x(positions.start)}, .left)
	end := snapshot.display_offset(Point{row, layout.closest_index_for_x(positions.end)}, .right)
	return e.make_selection(Range{start, end}, reversed, positions)
}

fn (mut e Editor) next_display_selection(snapshot &Snapshot, s Selection, above bool) ?Selection {
	start := snapshot.display_point(s.start)
	end := snapshot.display_point(s.end)
	mut row := if above { start.row - 1 } else { end.row + 1 }
	x1 := snapshot.x_for_point(start)
	x2 := snapshot.x_for_point(end)
	positions := if s.goal.horizontal {
		s.goal
	} else {
		Goal{ horizontal: true, start: fmin(x1, x2), end: fmax(x1, x2) }
	}
	for row >= 0 && row < snapshot.rows.len {
		if next := e.display_columnar_selection(snapshot, row, positions, s.reversed) {
			return next
		}
		row += if above { -1 } else { 1 }
	}
	return none
}

fn (mut e Editor) next_logical_selection(snapshot &Snapshot, s Selection, columns ColumnRange, above bool) ?Selection {
	start := tab_point(snapshot, s.start)
	end := tab_point(snapshot, s.end)
	mut row := if above { start.row - 1 } else { end.row + 1 }
	max_row := if col := snapshot.columnar { col.tab_rows.len - 1 } else { -1 }
	for row >= 0 && row <= max_row {
		if hidden := hidden_tab_row(snapshot, row) {
			row = if above { hidden.start - 1 } else { hidden.end + 1 }
			continue
		}
		if range := points_for_row(snapshot, row, columns) {
			return e.make_selection(range, s.reversed, Goal{})
		}
		row += if above { -1 } else { 1 }
	}
	return none
}

pub fn (mut e Editor) add_selection(above bool, skip_soft_wrap bool, snapshot &Snapshot, mut host Host) {
	all := e.all_selections(snapshot)
	history := if e.deferred_selection_effects_state == none {
		?HistoryEntry(e.selection_history_entry())
	} else {
		none
	}
	mut state := AddState{ skip_soft_wrap: skip_soft_wrap }
	if old := e.add_selections_state {
		if old.skip_soft_wrap == skip_soft_wrap { state = old.clone() }
	}
	e.add_selections_state = none
	if state.groups.len > 0 {
		previous := resolve_add_selection_anchors(&e.selections.values, snapshot)
		reconcile_add_selection_groups(mut state, &previous, &all)
	}
	mut ids := map[u64]bool{}
	for group in state.groups {
		for id in group.stack { ids[id] = true }
	}
	mut columnar := []Selection{}
	mut new_selections := []Selection{}
	for s in all { if s.id in ids { columnar << s } else { new_selections << s } }
	mut goals := map[u64]ColumnRange{}
	if skip_soft_wrap {
		mut by_id := map[u64]Selection{}
		for s in columnar { by_id[s.id] = s }
		mut source_ids := []u64{}
		mut sources := []Range{}
		for mut group in state.groups {
			if group.stack.len == 0 { continue }
			oldest := by_id[group.stack[0]] or { continue }
			if source := group.goal_source {
				if !snapshot.can_resolve(source.start) || !snapshot.can_resolve(source.end) {
					group.goal_source = none
				}
			}
			if group.goal_source == none { group.goal_source = goal_source(snapshot, oldest) }
			if source := group.goal_source {
				source_ids << group.stack[group.stack.len - 1]
				sources << Range{snapshot.resolve(source.start), snapshot.resolve(source.end)}
			}
		}
		for s in new_selections {
			source_ids << s.id
			sources << s.range()
		}
		columns := columns_for_ranges(snapshot, &sources)
		for i, id in source_ids { goals[id] = columns[i] }
	}
	for original in new_selections {
		mut stack := []u64{}
		if skip_soft_wrap {
			start := tab_point(snapshot, original.start)
			end := tab_point(snapshot, original.end)
			if start.row != end.row || snapshot.is_block_line(snapshot.display_point(original.start).row) {
				mut row := start.row
				for row <= end.row {
					if hidden := hidden_tab_row(snapshot, row) {
						row = hidden.end + 1
						continue
					}
					if range := points_for_row(snapshot, row, goals[original.id]) {
						selection := e.make_selection(range, original.reversed, Goal{})
						stack << selection.id
						columnar << selection
					}
					row++
				}
			} else {
				stack << original.id
				columnar << original
			}
			if stack.len > 0 {
				if above { stack.reverse_in_place() }
				columns := goals[original.id]
				goals.delete(original.id)
				goals[stack[stack.len - 1]] = columns
				state.groups << AddGroup{ above: above, stack: stack, goal_source: goal_source(snapshot, original) }
			} else {
				columnar << original
			}
			continue
		}
		start := snapshot.display_point(original.start)
		end := snapshot.display_point(original.end)
		x1 := snapshot.x_for_point(start)
		x2 := snapshot.x_for_point(end)
		positions := Goal{ horizontal: true, start: fmin(x1, x2), end: fmax(x1, x2) }
		if start.row == end.row && !snapshot.is_block_line(start.row) {
			mut selection := original
			selection.goal = positions
			stack << selection.id
			columnar << selection
		} else {
			for row in start.row .. end.row + 1 {
				if selection := e.display_columnar_selection(snapshot, row, positions, original.reversed) {
					stack << selection.id
					columnar << selection
				}
			}
		}
		if stack.len > 0 {
			if above { stack.reverse_in_place() }
			state.groups << AddGroup{ above: above, stack: stack }
		} else {
			columnar << original
		}
	}
	if skip_soft_wrap {
		for mut s in columnar { s.goal = Goal{} }
	}
	mut last_group := map[u64]int{}
	for i, group in state.groups {
		if group.stack.len > 0 { last_group[group.stack[group.stack.len - 1]] = i }
	}
	mut final_selections := []Selection{}
	for selection in columnar {
		if index := last_group[selection.id] {
			if skip_soft_wrap && state.groups[index].stack.len == 1 {
				state.groups[index].above = above
			}
			if state.groups[index].above == above {
				next := if skip_soft_wrap {
					e.next_logical_selection(snapshot, selection, goals[selection.id], above)
				} else {
					e.next_display_selection(snapshot, selection, above)
				}
				if value := next {
					state.groups[index].stack << value.id
					if above {
						final_selections << value
						final_selections << selection
					} else {
						final_selections << selection
						final_selections << value
					}
				} else {
					final_selections << selection
				}
			} else {
				state.groups[index].stack.pop()
			}
		} else {
			final_selections << selection
		}
	}
	unmerged := final_selections.clone()
	e.change_selections_with_history[int](snapshot, Effects{}, history, mut host, fn [final_selections] (mut c SelectionCollection) int {
		c.select(final_selections.clone())
		return 0
	})
	current := e.all_selections(snapshot)
	reconcile_add_selection_groups(mut state, &unmerged, &current)
	if state.groups.len > 0 { e.add_selections_state = state }
}
