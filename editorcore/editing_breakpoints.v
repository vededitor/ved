// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import math

// editor.rs:6327 and 6339. The debugger store is an external module; its
// owned snapshot lives in EditingHost and modifications are typed requests.
pub fn (e &Editor) breakpoint_at_row(row int, cx &EditorContext) ?EditingBreakpointAt {
	return e.breakpoint_at_anchor(e.buffer.anchor_before(e.buffer.point_to_offset(Point{ row: row, column: 0 })), cx)
}

pub fn (e &Editor) breakpoint_at_anchor(anchor Anchor, cx &EditorContext) ?EditingBreakpointAt {
	if !cx.editing_host.breakpoint_store_available && e.state.breakpoint_store_id == none {
		return none
	}
	position := cx.editing_host.buffer_position(anchor, &e.buffer) or { return none }
	row := e.editing_source_row(position.buffer_id, position.offset) or { e.buffer.offset_to_point(e.buffer.resolve_anchor(anchor)).row }
	mut result := ?EditingBreakpointAt(none)
	mut first_offset := int(0x7fffffff)
	for candidate in cx.editing_host.breakpoints {
		candidate_position := cx.editing_host.buffer_position(candidate.position, &e.buffer) or { continue }
		if candidate_position.buffer_id == position.buffer_id && candidate_position.offset >= position.offset && candidate_position.offset < first_offset && (e.editing_source_row(candidate_position.buffer_id, candidate_position.offset) or { e.buffer.offset_to_point(e.buffer.resolve_anchor(candidate.position)).row }) == row {
			result = candidate.clone()
			first_offset = candidate_position.offset
		}
	}
	return result
}

pub fn (e &Editor) bookmark_at_row(row int, cx &EditorContext) ?Anchor {
	return e.bookmark_at_anchor(e.buffer.anchor_before(e.buffer.point_to_offset(Point{ row: row, column: 0 })), cx)
}

pub fn (e &Editor) bookmark_at_anchor(anchor Anchor, cx &EditorContext) ?Anchor {
	if e.state.bookmark_store_id == none { return none }
	position := cx.editing_host.buffer_position(anchor, &e.buffer) or { return none }
	row := e.editing_source_row(position.buffer_id, position.offset) or { e.buffer.offset_to_point(e.buffer.resolve_anchor(anchor)).row }
	mut result := ?Anchor(none)
	mut first_offset := int(0x7fffffff)
	for candidate in cx.editing_host.bookmarks {
		candidate_position := cx.editing_host.buffer_position(candidate, &e.buffer) or { continue }
		if candidate_position.buffer_id == position.buffer_id && candidate_position.offset >= position.offset && candidate_position.offset < first_offset && (e.editing_source_row(candidate_position.buffer_id, candidate_position.offset) or { e.buffer.offset_to_point(e.buffer.resolve_anchor(candidate)).row }) == row {
			result = candidate
			first_offset = candidate_position.offset
		}
	}
	return result
}

// editor.rs:6474. Anchor keys coalesce coincident cursors before issuing
// debugger changes, so a toggle cannot cancel itself on a shared row.
pub fn (e &Editor) breakpoints_at_cursors(cx &EditorContext) []EditingCursorBreakpoint {
	mut result := []EditingCursorBreakpoint{}
	mut seen := map[string]bool{}
	for selection in e.selections {
		head := selection.head()
		row := e.buffer.offset_to_point(e.buffer.resolve_anchor(head)).row
		mut anchor := e.buffer.anchor_after(e.buffer.point_to_offset(Point{ row: row, column: 0 }))
		if existing := e.breakpoint_at_row(row, cx) { anchor = existing.position }
		key := '${anchor.buffer_id}:${anchor.excerpt_id}:${e.buffer.resolve_anchor(anchor)}'
		if key in seen { continue }
		seen[key] = true
		mut breakpoint := ?EditingBreakpoint(none)
		if existing := e.breakpoint_at_anchor(anchor, cx) {
			breakpoint = existing.breakpoint.clone()
		}
		result << EditingCursorBreakpoint{ position: anchor, breakpoint: breakpoint }
	}
	return result
}

pub fn (mut e Editor) edit_log_breakpoint(mut window EditorWindow, mut cx EditorContext) {
	if !cx.editing_host.breakpoint_store_available && e.state.breakpoint_store_id == none { return }
	values := e.breakpoints_at_cursors(&cx)
	for value in values {
		breakpoint := value.breakpoint or { EditingBreakpoint{} }
		e.add_edit_breakpoint_block(value.position, breakpoint, .log_message, mut window, mut cx)
	}
}

pub fn (mut e Editor) enable_breakpoint(mut window EditorWindow, mut cx EditorContext) {
	if !cx.editing_host.breakpoint_store_available && e.state.breakpoint_store_id == none { return }
	values := e.breakpoints_at_cursors(&cx)
	for value in values {
		breakpoint := value.breakpoint or { continue }
		if !breakpoint.enabled {
			e.edit_breakpoint_at_anchor(value.position, breakpoint, EditingBreakpointEdit{ kind: .invert_state }, mut cx)
		}
	}
}

pub fn (mut e Editor) disable_breakpoint(mut window EditorWindow, mut cx EditorContext) {
	if !cx.editing_host.breakpoint_store_available && e.state.breakpoint_store_id == none { return }
	values := e.breakpoints_at_cursors(&cx)
	for value in values {
		breakpoint := value.breakpoint or { continue }
		if breakpoint.enabled {
			e.edit_breakpoint_at_anchor(value.position, breakpoint, EditingBreakpointEdit{ kind: .invert_state }, mut cx)
		}
	}
}

pub fn (mut e Editor) toggle_breakpoint(mut window EditorWindow, mut cx EditorContext) {
	if !cx.editing_host.breakpoint_store_available && e.state.breakpoint_store_id == none { return }
	values := e.breakpoints_at_cursors(&cx)
	for value in values {
		e.edit_breakpoint_at_anchor(value.position, value.breakpoint or { EditingBreakpoint{} }, EditingBreakpointEdit{ kind: .toggle }, mut cx)
	}
}

// editor.rs:6721.
pub fn (mut e Editor) edit_breakpoint_at_anchor(anchor Anchor, breakpoint EditingBreakpoint, edit EditingBreakpointEdit, mut cx EditorContext) {
	if !cx.editing_host.breakpoint_store_available && e.state.breakpoint_store_id == none { return }
	position := cx.editing_host.buffer_position(anchor, &e.buffer) or { return }
	mut available := cx.editing_host.singleton && position.buffer_id == e.buffer.id
	for buffer in cx.editing_host.buffers {
		if buffer.id == position.buffer_id {
			available = true
			break
		}
	}
	if position.buffer_id in e.buffer.buffers { available = true }
	if !available { return }
	mut existing_index := -1
	row := e.buffer.offset_to_point(e.buffer.resolve_anchor(anchor)).row
	for i, value in cx.editing_host.breakpoints {
		if e.buffer.offset_to_point(e.buffer.resolve_anchor(value.position)).row == row {
			existing_index = i
			break
		}
	}
	mut updated := breakpoint.clone()
	match edit.kind {
		.toggle {
			if existing_index >= 0 {
				cx.editing_host.breakpoints.delete(existing_index)
			} else {
				cx.editing_host.breakpoints << EditingBreakpointAt{ position: anchor, breakpoint: updated }
			}
		}
		else {
			match edit.kind {
				.invert_state { updated.enabled = !updated.enabled }
				.log_message { updated.log_message = edit.value.clone() }
				.condition { updated.condition = edit.value.clone() }
				.hit_condition { updated.hit_condition = edit.value.clone() }
				else {}
			}
			if existing_index >= 0 {
				cx.editing_host.breakpoints[existing_index] = EditingBreakpointAt{ position: anchor, breakpoint: updated }
			} else {
				cx.editing_host.breakpoints << EditingBreakpointAt{ position: anchor, breakpoint: updated }
			}
		}
	}
	cx.request(EditorRequest{
		editor_id: e.id
		buffer_id: position.buffer_id
		kind:      'debugger_toggle_breakpoint'
		ranges:    [AnchorRange{ start: anchor, end: anchor }]
		payload:   {
			'offset':        position.offset.str()
			'edit':          edit.kind.str()
			'value':         edit.value
			'enabled':       breakpoint.enabled.str()
			'log_message':   breakpoint.log_message or { '' }
			'condition':     breakpoint.condition or { '' }
			'hit_condition': breakpoint.hit_condition or { '' }
		}
	})
	cx.notify(e.id)
}

// editor.rs:6760.
pub fn (mut e Editor) go_to_active_debug_line(mut window EditorWindow, mut cx EditorContext) bool {
	if !cx.editing_host.breakpoint_store_available && e.state.breakpoint_store_id == none {
		return false
	}
	position := cx.editing_host.active_debug_position or {
		e.editing.active_debug_line = none
		e.events.row_highlights.delete('active_debug_line')
		return false
	}
	if pane := cx.editing_host.debug_pane_id {
		if e.workspace_id != none {
			if editor_pane := cx.editing_host.editor_pane_id {
				if pane != editor_pane {
					e.editing.active_debug_line = none
					e.events.row_highlights.delete('active_debug_line')
					return false
				}
			}
		}
	}
	anchor := cx.editing_host.anchor_for_position(position, &e.buffer) or { return false }
	e.events.row_highlights.delete('active_debug_line')
	e.editing.active_debug_line = anchor
	cx.request(EditorRequest{
		editor_id: e.id
		kind:      'go_to_line'
		ranges:    [AnchorRange{ start: anchor, end: anchor }]
		payload:   {
			'highlight_type': 'active_debug_line'
			'color':          'debugger_active_line_background'
		}
	})
	cx.notify(e.id)
	return true
}

// editor.rs:6532. Alignment works in shaped physical x coordinates, grouping
// each row's first cursor, then its second, and so on. Earlier insertions add
// a per-row x offset when subsequent columns are aligned.
pub fn (mut e Editor) align_selections(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() || !cx.editing_host.physical_layout_available || cx.editing_host.space_advance <= 0 {
		return
	}
	mut rows := []EditingAlignmentRow{}
	mut max_columns := 0
	for selection in e.selections {
		anchor := if selection.reversed { selection.head() } else { selection.tail() }
		point := e.buffer.offset_to_point(e.buffer.resolve_anchor(anchor))
		x := cx.editing_host.cursor_x(&e.buffer, point)
		if rows.len == 0 || rows.last().row != point.row {
			rows << EditingAlignmentRow{ row: point.row }
		}
		index := rows.len - 1
		rows[index].cursors << EditingAlignmentCursor{ anchor: anchor, x: x }
		max_columns = editing_max(max_columns, rows[index].cursors.len)
	}
	mut edits := []TextEdit{}
	for column in 0 .. max_columns {
		mut target_x := 0.0
		for row in rows {
			if column < row.cursors.len {
				x := row.cursors[column].x + row.x_offset
				if x > target_x { target_x = x }
			}
		}
		for mut row in rows {
			if column >= row.cursors.len { continue }
			cursor := row.cursors[column]
			count := editing_max(int(math.round((target_x - cursor.x - row.x_offset) / cx.editing_host.space_advance)), 0)
			if count > 0 {
				offset := e.buffer.resolve_anchor(cursor.anchor)
				edits << TextEdit{ range: OffsetRange{ start: offset, end: offset }, text: ' '.repeat(count) }
			}
			row.x_offset += f64(count) * cx.editing_host.space_advance
		}
	}
	if edits.len > 0 {
		e.editing_begin(mut window, mut cx)
		e.editing_apply(edits, mut cx)
		e.editing_end(mut window, mut cx)
	}
}

pub struct EditingAlignmentCursor {
pub:
	anchor Anchor
	x      f64
}

pub struct EditingAlignmentRow implements IClone {
pub mut:
	row      int
	cursors  []EditingAlignmentCursor
	x_offset f64
}

fn (e &Editor) editing_source_row(buffer_id u64, offset int) ?int {
	if e.buffer.singleton && e.buffer.id == buffer_id {
		return e.buffer.offset_to_point(offset).row
	}
	if buffer := e.buffer.buffers[buffer_id] {
		mut row := 0
		for byte in buffer.text.bytes()[..editing_min(editing_max(offset, 0), buffer.text.len)] {
			if byte == `\n` { row++ }
		}
		return row
	}
	return none
}
