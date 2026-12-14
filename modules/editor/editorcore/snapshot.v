// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub fn (d &DisplaySnapshot) x_for_display_point(point DisplayPoint, em_advance f32) f32 {
	if x := d.glyph_x['${point.row}:${point.column}'] { return x }
	text := if d.rows.len > 0 && point.row >= 0 && point.row < d.rows.len {
		d.rows[point.row].text.clone()
	} else {
		d.buffer.line(point.row)
	}
	mut end := int_min(int_max(0, point.column), text.len)
	for end > 0 && end < text.len && text[end] & 0xc0 == 0x80 { end-- }
	return f32(text[..end].runes().len) * em_advance
}

pub fn (d &DisplaySnapshot) prev_line_boundary(point Point) Point {
	mut result := Point{ row: point.row }
	for folded in d.folded_ranges {
		start := d.buffer.offset_to_point(d.buffer.resolve_anchor(folded.start))
		end := d.buffer.offset_to_point(d.buffer.resolve_anchor(folded.end))
		if point.row > start.row && point.row <= end.row { result.row = start.row }
	}
	return result
}

pub fn (d &DisplaySnapshot) next_line_boundary(point Point) Point {
	mut row := point.row
	for folded in d.folded_ranges {
		start := d.buffer.offset_to_point(d.buffer.resolve_anchor(folded.start))
		end := d.buffer.offset_to_point(d.buffer.resolve_anchor(folded.end))
		if row >= start.row && row < end.row { row = end.row }
	}
	return Point{ row: row, column: d.buffer.line_len(row) }
}

pub fn starting_row(selection PointSelection, display &DisplaySnapshot) int {
	return if selection.start.column > 0 {
		display.prev_line_boundary(selection.start).row
	} else {
		selection.start.row
	}
}

pub fn ending_row(selection PointSelection, display &DisplaySnapshot) int {
	return if selection.end.column > 0 || selection.start == selection.end {
		display.next_line_boundary(selection.end).row + 1
	} else {
		selection.end.row
	}
}

pub struct SelectionCursor {
pub mut:
	index int
}

pub fn consume_contiguous_rows(mut contiguous []PointSelection, selection PointSelection, display &DisplaySnapshot, selections []PointSelection, mut cursor SelectionCursor) RowRange {
	contiguous << selection
	start := starting_row(selection, display)
	mut end := ending_row(selection, display)
	for cursor.index < selections.len {
		next := selections[cursor.index]
		if next.start.row > end { break }
		end = ending_row(next, display)
		contiguous << next
		cursor.index++
	}
	return RowRange{ start: start, end: end }
}

pub fn (snapshot &EditorSnapshot) buffer_snapshot() BufferSnapshot {
	return snapshot.display_snapshot.buffer.clone()
}

pub fn (snapshot &EditorSnapshot) deref_display() DisplaySnapshot {
	return snapshot.display_snapshot.clone()
}

pub fn (snapshot &EditorSnapshot) remote_selections_in_range(range AnchorRange, hub &CollaborationHub, cx &EditorContext) []RemoteSelection {
	buffer := &snapshot.display_snapshot.buffer
	start := buffer.resolve_anchor(range.start)
	end := buffer.resolve_anchor(range.end)
	names := hub.user_names(cx)
	indices := hub.user_participant_indices(cx)
	collaborators := hub.collaborators(cx)
	mut by_replica := map[u64]Collaborator{}
	for _, c in collaborators { by_replica[c.replica_id] = c }
	mut result := []RemoteSelection{}
	for remote in buffer.remote_selections {
		r := remote.selection.offsets(buffer)
		if r.end < start || r.start > end { continue }
		mut entry := remote.clone()
		if remote.replica_id == 2 {
			entry.collaborator_id = 0
			entry.is_agent = true
			entry.user_name = 'Agent'
			entry.color = cx.foundation_host.agent_player
		} else {
			c := by_replica[remote.replica_id] or { continue }
			entry.collaborator_id = c.peer_id
			entry.is_agent = false
			if name := names[c.user_id] {
				entry.user_name = name.clone()
			} else {
				entry.user_name = none
			}
			if index := indices[c.user_id] {
				entry.color = if cx.theme.players.len > 0 {
					cx.theme.players[index % cx.theme.players.len]
				} else {
					cx.foundation_host.absent_player
				}
			} else {
				entry.color = cx.foundation_host.absent_player
			}
		}
		result << entry.clone()
	}
	return result
}

pub fn (snapshot &EditorSnapshot) language_at(offset int) ?string {
	language := snapshot.display_snapshot.buffer.language_at(offset)
	if language.len == 0 { return none }
	return language
}

pub fn (snapshot &EditorSnapshot) is_line_folded(row int) bool {
	if row in snapshot.display_snapshot.folded_rows { return true }
	buffer := &snapshot.display_snapshot.buffer
	line_start := buffer.point_to_offset(Point{ row: row })
	line_end := if row < buffer.max_point().row {
		buffer.point_to_offset(Point{ row: row + 1 })
	} else {
		buffer.text.len + 1
	}
	for folded in snapshot.display_snapshot.folded_ranges {
		start := buffer.resolve_anchor(folded.start)
		end := buffer.resolve_anchor(folded.end)
		if start < end && start < line_end && end > line_start { return true }
	}
	return false
}

fn line_indentation(text string, tab_size int) (int, bool) {
	_ = tab_size
	mut count := 0
	for c in text {
		if c == ` ` {
			count++
		} else if c == `\t` {
			count++
		} else if c != `\r` {
			return count, false
		}
	}
	return count, true
}

fn (snapshot &EditorSnapshot) inline_action_row_valid(point Point, candidate int) bool {
	if snapshot.is_line_folded(candidate) { return false }
	buffer := &snapshot.display_snapshot.buffer
	if point.row == candidate {
		if point.column < 4 { return false }
	} else if !buffer.singleton {
		a := buffer.point_to_offset(Point{ row: candidate })
		b := buffer.point_to_offset(point)
		lo := int_min(a, b)
		hi := int_max(a, b)
		mut same_excerpt := false
		for excerpt in buffer.excerpts {
			if lo >= excerpt.range.start && hi <= excerpt.range.end {
				same_excerpt = true
				break
			}
		}
		if !same_excerpt { return false }
	}
	indent, blank := line_indentation(buffer.line(candidate), buffer.settings.tab_size)
	if blank || indent >= 4 { return true }
	if candidate != point.row { return false }
	d := &snapshot.display_snapshot
	row := d.to_display_point(point, .left).row
	start := d.to_display_point(Point{ row: point.row }, .left).row
	if row > start && row - 1 >= 0 && row - 1 < d.rows.len {
		if wrap_indent := d.rows[row - 1].soft_wrap_indent { return wrap_indent >= 4 }
	}
	return false
}

pub fn (snapshot &EditorSnapshot) display_row_for_inline_code_action(point Point) ?int {
	if snapshot.is_line_folded(point.row) { return none }
	_, blank := line_indentation(snapshot.display_snapshot.buffer.line(point.row), snapshot.display_snapshot.buffer.settings.tab_size)
	if blank { return none }
	mut selected := -1
	if snapshot.inline_action_row_valid(point, point.row) {
		selected = point.row
	} else {
		max_row := snapshot.display_snapshot.buffer.max_point().row
		for offset in 1 .. 9 {
			above := int_max(0, point.row - offset)
			below := point.row + offset
			if above != point.row && snapshot.inline_action_row_valid(point, above) {
				selected = above
				break
			}
			if below <= max_row && snapshot.inline_action_row_valid(point, below) {
				selected = below
				break
			}
		}
	}
	if selected < 0 { return none }
	d := &snapshot.display_snapshot
	mut row := d.to_display_point(Point{ row: selected, column: point.column }, .left).row
	start := d.to_display_point(Point{ row: selected }, .left).row
	if row > start && row - 1 < d.rows.len {
		if indent := d.rows[row - 1].soft_wrap_indent {
			if indent < 4 { row = start }
		}
	}
	return row
}

pub fn (snapshot &EditorSnapshot) focused() bool { return snapshot.is_focused }

pub fn (snapshot &EditorSnapshot) placeholder_text() ?string {
	if display := snapshot.placeholder_display_snapshot { return display.text() }
	return none
}

pub fn (snapshot &EditorSnapshot) scroll_position() ScrollPosition {
	display := snapshot.display_snapshot.display_point_for_anchor(snapshot.scroll_anchor.anchor)
	y := if snapshot.scroll_anchor.anchor.kind == .min {
		f64(0)
	} else {
		value := f64(display.row) + f64(snapshot.scroll_anchor.offset_y)
		if value > 0 { value } else { f64(0) }
	}
	return ScrollPosition{ x: f64(snapshot.scroll_anchor.offset_x), y: y }
}

pub struct ScrollPosition {
pub mut:
	x f64
	y f64
}

pub fn (snapshot &EditorSnapshot) widest_line_number() int {
	mut widest := snapshot.display_snapshot.buffer.max_point().row + 1
	if !snapshot.display_snapshot.buffer.singleton {
		widest = 1
		for _, buffer in snapshot.display_snapshot.buffer.buffers {
			mut rows := 1
			for ch in buffer.text { if ch == `\n` { rows++ } }
			widest = int_max(widest, rows)
		}
	}
	return widest
}

pub fn (snapshot &EditorSnapshot) max_line_number_width(style &EditorStyle, window &EditorWindow) f32 {
	mut value := int_max(1, snapshot.widest_line_number())
	mut digits := 1
	for value >= 10 {
		digits++
		value /= 10
	}
	return column_pixels(style, digits, window)
}

pub fn column_pixels(style &EditorStyle, column int, window &EditorWindow) f32 {
	_ = style
	return f32(column) * window.font_metrics.em_advance
}

pub fn (snapshot &EditorSnapshot) gutter_dimensions(font_id int, font_size f32, style &EditorStyle, window &EditorWindow, cx &EditorContext) GutterDimensions {
	metrics := cx.font_metrics
	if snapshot.show_gutter && metrics.available {
		ch_width := metrics.em_width
		advance := metrics.em_advance
		show_git := snapshot.show_git_diff_gutter or { cx.settings.show_git_diff_gutter }
		show_lines := snapshot.show_line_numbers or { cx.settings.show_line_numbers }
		min_digits := int_max(cx.settings.min_line_number_digits, snapshot.sticky_line_number_digits)
		line_width := if show_lines {
			f32_max(snapshot.max_line_number_width(style, window), advance * f32(min_digits))
		} else {
			f32(0)
		}
		show_runnables := snapshot.show_runnables or { cx.settings.show_runnables }
		show_breakpoints := snapshot.show_breakpoints or { cx.settings.show_breakpoints }
		show_bookmarks := snapshot.show_bookmarks or { cx.settings.show_bookmarks }
		mut blame_width := ?f32(none)
		if author_length := snapshot.git_blame_gutter_max_author_length {
			chars := int_min(author_length, cx.foundation_host.blame_max_author_length) + cx.foundation_host.short_sha_length + cx.foundation_host.blame_timestamp_width
			blame_width = advance * f32(chars) + cx.foundation_host.blame_non_text_width
		}
		singleton := snapshot.display_snapshot.buffer.singleton
		left := (blame_width or { f32(0) }) + if !singleton {
			ch_width * 4
		} else if show_runnables || show_breakpoints || show_bookmarks {
			ch_width * 3
		} else if show_git && show_lines {
			ch_width * 2
		} else if show_git || show_lines {
			ch_width
		} else {
			f32(0)
		}
		folds := singleton && cx.settings.show_folds
		right := if folds && show_lines {
			ch_width * 4
		} else if folds || (!singleton && show_lines) {
			ch_width * 3
		} else if show_lines {
			ch_width
		} else {
			f32(0)
		}
		return GutterDimensions{ left_padding: left, right_padding: right, width: line_width + left + right, margin: GutterDimensions.default_gutter_margin(font_id, font_size, cx), git_blame_entries_width: blame_width }
	}
	if snapshot.offset_content {
		return GutterDimensions.default_with_margin(font_id, font_size, cx)
	}
	return GutterDimensions{}
}

fn f32_max(a f32, b f32) f32 { return if a > b { a } else { b } }

fn (snapshot &EditorSnapshot) effective_row(display_row int, count_wraps bool) int {
	d := &snapshot.display_snapshot
	if d.rows.len == 0 { return d.to_point(DisplayPoint{ row: display_row }, .left).row }
	row := int_max(0, int_min(display_row, d.rows.len - 1))
	info := d.rows[row]
	if count_wraps {
		if wrap_row := info.wrap_row { return wrap_row }
	} else {
		if fold_row := info.fold_row { return fold_row }
	}
	mut count := 0
	for i in 0 .. row {
		r := d.rows[i]
		if !r.header && !r.block && (count_wraps || (!r.soft_wrapped && r.wrapped_buffer_row == none)) {
			count++
		}
	}
	if !count_wraps && (info.soft_wrapped || info.wrapped_buffer_row != none) {
		count = int_max(0, count - 1)
	}
	return count
}

pub fn (snapshot &EditorSnapshot) relative_line_delta(selection_head int, first_visible int, consider_wrapped_lines bool) i64 {
	return i64(snapshot.effective_row(first_visible, consider_wrapped_lines) - snapshot.effective_row(selection_head, consider_wrapped_lines))
}

pub fn (snapshot &EditorSnapshot) calculate_relative_line_numbers(rows RowRange, selection_head int, count_wrapped_lines bool) map[int]int {
	mut accepted := []int{}
	d := &snapshot.display_snapshot
	for row in rows.start .. rows.end {
		if row < 0 || row > d.max_point().row { continue }
		if d.rows.len == 0 {
			accepted << row
			continue
		}
		info := d.rows[row]
		if !info.header && !info.block && ((info.buffer_row != none && !info.soft_wrapped) || (count_wrapped_lines && (info.wrapped_buffer_row != none || info.soft_wrapped))) {
			accepted << row
		}
	}
	mut result := map[int]int{}
	if accepted.len == 0 { return result }
	mut delta := snapshot.relative_line_delta(selection_head, accepted[0], count_wrapped_lines)
	for row in accepted {
		deleted := d.rows.len > 0 && d.rows[row].deleted
		if !snapshot.number_deleted_lines && deleted {
			delta++
			continue
		}
		number := int(if delta < 0 { -delta } else { delta })
		delta++
		if number != 0 || deleted { result[row] = number }
	}
	return result
}

pub fn (selection &Selection) display_range(display &DisplaySnapshot) DisplayRange {
	start := display.to_display_point(display.buffer.offset_to_point(display.buffer.resolve_anchor(selection.start)), .left)
	end := display.to_display_point(display.buffer.offset_to_point(display.buffer.resolve_anchor(selection.end)), .left)
	return if selection.reversed {
		DisplayRange{ start: end, end: start }
	} else {
		DisplayRange{ start: start, end: end }
	}
}

pub fn (selection &Selection) spanned_rows(include_end_if_at_line_start bool, display &DisplaySnapshot) RowRange {
	start := display.buffer.offset_to_point(display.buffer.resolve_anchor(selection.start))
	mut end := display.buffer.offset_to_point(display.buffer.resolve_anchor(selection.end))
	if !include_end_if_at_line_start && start.row != end.row && end.column == 0 { end.row-- }
	return RowRange{ start: display.prev_line_boundary(start).row, end: display.next_line_boundary(end).row + 1 }
}

pub fn (range OffsetRange) to_anchors(buffer &BufferSnapshot) AnchorRange {
	if range.start == range.end {
		return AnchorRange{ start: buffer.anchor_before(range.start), end: buffer.anchor_before(range.end) }
	}
	return AnchorRange{ start: buffer.anchor_after(range.start), end: buffer.anchor_before(range.end) }
}

pub fn (range OffsetRange) to_display_points(snapshot &EditorSnapshot) DisplayRange {
	anchors := range.to_anchors(&snapshot.display_snapshot.buffer)
	return DisplayRange{ start: snapshot.display_snapshot.display_point_for_anchor(anchors.start), end: snapshot.display_snapshot.display_point_for_anchor(anchors.end) }
}

pub fn (range PointRange) to_anchors(buffer &BufferSnapshot) AnchorRange {
	return OffsetRange{ start: buffer.point_to_offset(range.start), end: buffer.point_to_offset(range.end) }.to_anchors(buffer)
}

pub fn (range AnchorRange) to_anchors(buffer &BufferSnapshot) AnchorRange {
	return OffsetRange{ start: buffer.resolve_anchor(range.start), end: buffer.resolve_anchor(range.end) }.to_anchors(buffer)
}

pub type DisplayRow = u32
pub type MultiBufferRow = u32

pub fn (row DisplayRow) as_f64() f64 { return f64(row) }

pub fn (row DisplayRow) next_row() DisplayRow { return DisplayRow(u32(row) + 1) }

pub fn (row DisplayRow) previous_row() DisplayRow {
	return DisplayRow(if row > 0 { u32(row) - 1 } else { u32(0) })
}

pub fn (row DisplayRow) minus(other DisplayRow) u32 { return u32(row) - u32(other) }

pub fn (row MultiBufferRow) as_f64() f64 { return f64(row) }

pub fn (row MultiBufferRow) next_row() MultiBufferRow { return MultiBufferRow(u32(row) + 1) }

pub fn (row MultiBufferRow) previous_row() MultiBufferRow {
	return MultiBufferRow(if row > 0 { u32(row) - 1 } else { u32(0) })
}

pub fn (row MultiBufferRow) minus(other MultiBufferRow) u32 { return u32(row) - u32(other) }

pub fn (range RowRange) len() int { return int_max(0, range.end - range.start) }

pub fn (range RowRange) iter_rows() []int {
	mut result := []int{cap: range.len()}
	for row in range.start .. range.end { result << row }
	return result
}

pub fn collapse_multiline_range(range PointRange) PointRange {
	return if range.start.row == range.end.row {
		range
	} else {
		PointRange{ start: range.start, end: range.start }
	}
}
