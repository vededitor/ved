// SPDX-License-Identifier: GPL-3.0-or-later
module editorselection

fn (mut e Editor) replace_collection(snapshot &Snapshot, collection SelectionCollection, effects Effects, mut host Host) {
	e.change_selections[int](snapshot, effects, mut host, fn [collection] (mut c SelectionCollection) int {
		c = collection.clone()
		return 0
	})
}

pub fn (mut e Editor) select(phase SelectPhase, snapshot &Snapshot, mut host Host) {
	e.context_menu = .none
	host.request(Effect{ kind: .hide_context_menu })
	match phase.kind {
		.begin { e.begin_selection(phase.position, phase.add, phase.click_count, snapshot, mut host) }
		.begin_columnar {
			e.begin_columnar_selection(phase.position, phase.goal_column, phase.reset, phase.mode, snapshot, mut host)
		}
		.extend { e.extend_selection(phase.position, phase.click_count, snapshot, mut host) }
		.update {
			e.update_selection(phase.position, phase.goal_column, phase.scroll_delta, snapshot, mut host)
		}
		.end { e.end_selection(snapshot, mut host) }
	}
}

pub fn (e &Editor) pending_selection_and_mode() ?(Selection, SelectMode) {
	selection := e.selections.pending or { return none }
	mode := e.selections.pending_mode or { return none }
	return selection, mode
}

pub fn (mut e Editor) begin_selection(position Point, add bool, click_count int, snapshot &Snapshot, mut host Host) {
	if !e.focused {
		e.focused = true
		host.request(Effect{ kind: .request_focus, force: true })
	}
	offset := snapshot.display_offset(position, .left)
	mut range := Range{}
	mut mode := SelectMode{}
	mut auto_scroll := true
	match click_count {
		1 {
			range = Range{offset, offset}
			mode = SelectMode{}
		}
		2 {
			range = snapshot.surrounding_word(offset)
			mode = SelectMode{ kind: .word, range: range }
		}
		3 {
			point := snapshot.point(offset)
			range = Range{snapshot.offset(Point{point.row, 0}), snapshot.offset(Point{point.row + 1, 0})}
			mode = SelectMode{ kind: .line, range: range }
		}
		else {
			range = Range{0, snapshot.text.len}
			mode = SelectMode{ kind: .all }
			auto_scroll = false
		}
	}
	auto_scroll = auto_scroll && e.autoscroll_on_clicks
	mut delete_id := ?u64(none)
	if add && click_count == 1 {
		for s in e.selections.values {
			if s.start <= range.end && s.end >= range.start {
				delete_id = s.id
				break
			}
		}
		if delete_id == none {
			for s in e.selections.values {
				if s.start == range.start || s.end == range.end {
					delete_id = s.id
					break
				}
			}
		}
	}
	count := e.selections.values.len + if e.selections.pending != none { 1 } else { 0 }
	mut collection := e.selections.clone()
	if id := delete_id {
		collection.delete(id)
		if count == 1 { collection.set_pending_range(range, mode) }
	} else {
		if !add { collection.values.clear() }
		collection.set_pending_range(range, mode)
	}
	e.replace_collection(snapshot, collection, if auto_scroll { Effects{} } else { no_scroll() }, mut host)
}

pub fn (mut e Editor) extend_selection(position Point, click_count int, snapshot &Snapshot, mut host Host) {
	tail := e.selections.newest().tail()
	minimum := match e.selections.mode.kind {
		.character { 1 }
		.word { 2 }
		.line { 3 }
		.all { 4 }
	}
	e.begin_selection(position, false, imax(click_count, minimum), snapshot, mut host)
	current := match e.selections.mode.kind {
		.character, .all { Range{tail, tail} }
		.word, .line { e.selections.mode.range }
	}
	pending, mode := e.pending_selection_and_mode() or {
		host.request(Effect{ kind: .log_error, text: 'extend_selection dispatched with no pending selection' })
		return
	}
	mut updated := pending
	mut updated_mode := mode
	if updated.start > current.start { updated.start = current.start }
	if updated.end < current.end {
		updated.end = current.end
		updated.reversed = true
	}
	if updated_mode.kind in [.word, .line] { updated_mode.range = current }
	mut collection := e.selections.clone()
	collection.set_pending(updated, updated_mode)
	collection.is_extending = true
	e.replace_collection(snapshot, collection, if e.autoscroll_on_clicks {
		scroll_effects(.fit)
	} else {
		no_scroll()
	}, mut host)
}

pub fn (mut e Editor) update_selection(position Point, goal_column u32, scroll_delta PixelPoint, snapshot &Snapshot, mut host Host) {
	if e.columnar_selection_state != none {
		e.select_columns(position, goal_column, snapshot, mut host)
	} else if pending, mode := e.pending_selection_and_mode() {
		mut head := 0
		mut tail := 0
		match mode.kind {
			.character {
				head = snapshot.display_offset(position, .left)
				tail = pending.tail()
			}
			.word {
				offset := snapshot.display_offset(position, .left)
				original := mode.range
				if snapshot.is_inside_word(offset) || offset >= original.start && offset < original.end {
					word := snapshot.surrounding_word(offset)
					head = if word.start < original.start { word.start } else { word.end }
				} else {
					head = offset
				}
				tail = if head <= original.start { original.end } else { original.start }
			}
			.line {
				point := snapshot.point(snapshot.display_offset(position, .left))
				line_start := snapshot.offset(Point{point.row, 0})
				next_start := snapshot.offset(Point{point.row + 1, 0})
				head = if line_start < mode.range.start { line_start } else { next_start }
				tail = if head <= mode.range.start { mode.range.end } else { mode.range.start }
			}
			.all { return }
		}
		mut updated := pending
		updated.set_head_tail(head, tail)
		mut collection := e.selections.clone()
		collection.set_pending(snapshot.anchor_selection(updated), mode)
		e.replace_collection(snapshot, collection, no_scroll(), mut host)
	} else {
		host.request(Effect{ kind: .log_error, text: 'update_selection dispatched with no pending selection' })
		return
	}
	host.request(Effect{ kind: .apply_scroll_delta, delta: scroll_delta })
	host.notify()
}

// selection.rs adapted L1427-L1430
// SelectionCollection.select resets selection granularity to character mode because all wholesale replacements use it.
// When extending a gesture, retain the granularity established by the original gesture instead of overwriting it with pending_mode.
// end selection.rs adapted L1427-L1430
pub fn (mut e Editor) end_selection(snapshot &Snapshot, mut host Host) {
	e.columnar_selection_state = none
	if pending_mode := e.selections.pending_mode {
		// Wholesale replacement resets to Character, but extension must retain
		// the granularity established by the original selection gesture.
		mode := if e.selections.is_extending { e.selections.mode } else { pending_mode }
		mut collection := e.selections.clone()
		collection.select(e.all_selections(snapshot))
		collection.clear_pending()
		collection.is_extending = false
		collection.mode = mode
		e.replace_collection(snapshot, collection, no_scroll(), mut host)
	}
}

pub fn (mut e Editor) begin_columnar_selection(position Point, goal_column u32, reset bool, mode ColumnarMode, snapshot &Snapshot, mut host Host) {
	if !e.focused {
		e.focused = true
		host.request(Effect{ kind: .request_focus, force: true })
	}
	if reset {
		offset := snapshot.display_offset(position, .left)
		mut collection := e.selections.clone()
		collection.values.clear()
		collection.set_pending_range(Range{offset, offset}, SelectMode{})
		e.replace_collection(snapshot, collection, scroll_effects(.newest), mut host)
	}
	tail := snapshot.anchor(e.selections.newest().tail(), .left)
	mut display_point := ?Point(none)
	if mode == .from_mouse && reset && position.column != int(goal_column) {
		display_point = Point{position.row, int(goal_column)}
	}
	e.columnar_selection_state = ColumnarState{ mode: mode, selection_tail: tail, display_point: display_point }
	if !reset { e.select_columns(position, goal_column, snapshot, mut host) }
}

// selection.rs adapted L1840-L1841
// Measure the columnar rectangle in x pixels, so rows containing multi-byte characters remain visually aligned.
// end selection.rs adapted L1840-L1841
// selection.rs adapted L1844-L1848
// Pointer drags past a line end encode extra columns measured in em widths.
// x_for_point clamps at the shaped line width; x_for_unclipped_point restores the overshoot in the same em unit
// so the rectangle follows the pointer beyond short lines.
// end selection.rs adapted L1844-L1848
pub fn (mut e Editor) select_columns(head Point, goal_column u32, snapshot &Snapshot, mut host Host) {
	state := e.columnar_selection_state or { return }
	tail := state.display_point or { snapshot.display_point(snapshot.resolve(state.selection_tail)) }
	start_row := imin(tail.row, head.row)
	end_row := imax(tail.row, head.row)
	// Pixel coordinates keep multi-byte graphemes visually aligned. Overshoot
	// beyond EOL uses em widths, exactly as the pointer layout contract does.
	tail_x := snapshot.x_for_unclipped_point(tail)
	head_x := snapshot.x_for_unclipped_point(Point{head.row, int(goal_column)})
	start_x := fmin(tail_x, head_x)
	end_x := fmax(tail_x, head_x)
	reversed := head_x < tail_x
	mut last_buffer_row := -1
	mut ranges := []Range{}
	for row_index in start_row .. end_row + 1 {
		if row_index < 0 || row_index >= snapshot.rows.len || snapshot.is_block_line(row_index) {
			continue
		}
		row := &snapshot.rows[row_index]
		if last_buffer_row == row.buffer_row { continue }
		last_buffer_row = row.buffer_row
		if state.mode == .from_selection && start_x > row.width { continue }
		start := snapshot.display_offset(Point{row_index, row.closest_index_for_x(start_x)}, .left)
		end := snapshot.display_offset(Point{row_index, row.closest_index_for_x(end_x)}, .right)
		ranges << if reversed { Range{end, start} } else { Range{start, end} }
	}
	if ranges.len == 0 { return }
	if state.mode == .from_mouse {
		nonempty := ranges.filter(it.start != it.end)
		if nonempty.len > 0 { ranges = nonempty.clone() }
	}
	mut collection := e.selections.clone()
	collection.select_ranges(&ranges)
	e.commit(snapshot, collection.values.clone(), no_scroll(), mut host)
	host.notify()
}
