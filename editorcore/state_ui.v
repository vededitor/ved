// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub struct StatePositionMap implements IClone {
pub mut:
	snapshot            DisplaySnapshot
	text_hitbox_hovered bool
	previous_valid      DisplayPoint
	exact_unclipped     DisplayPoint
	inlay_hint_glyph    bool
}

pub struct StateMappedBreakpoint implements IClone {
pub mut:
	anchor     Anchor
	breakpoint StateBreakpoint
}

// editor.rs:4132-4256
pub fn (mut editor Editor) display_cursor_names(mut window EditorWindow, mut cx EditorContext) {
	editor.show_cursor_names(mut cx)
}

pub fn (mut editor Editor) show_cursor_names(mut cx EditorContext) {
	editor.state.show_cursor_names = true
	cx.notify(editor.id)
	id := cx.request(EditorRequest{
		editor_id: editor.id
		kind:      'timer.cursor_names'
		delay_ms:  2000
		payload:   {
			'completion': 'state_hide_cursor_names'
			'detached':   'true'
		}
	})
	editor.state.cursor_name_timers << id
}

pub fn (mut editor Editor) state_hide_cursor_names(timer_id u64, mut cx EditorContext) {
	if timer_id !in editor.state.cursor_name_timers { return }
	editor.state.cursor_name_timers = editor.state.cursor_name_timers.filter(it != timer_id)
	editor.state.show_cursor_names = false
	cx.notify(editor.id)
}

pub fn (mut editor Editor) handle_modifiers_changed(modifiers Modifiers, position_map StatePositionMap, mut window EditorWindow, mut cx EditorContext) {
	editor.state_request('edit_prediction.update_settings', {}, mut cx)
	// Ensure that the edit prediction preview is updated, even when not
	// enabled, if there's an active edit prediction preview.
	if editor.state.show_edit_prediction_in_menu || editor.state.edit_prediction_requires_modifier || editor.state.edit_prediction_preview_active {
		editor.state_request('edit_prediction.update_preview', state_modifiers_payload(modifiers), mut cx)
	}
	editor.update_selection_mode(modifiers, position_map, mut window, mut cx)
	if !position_map.text_hitbox_hovered {
		if editor.state.gutter_hover_button { cx.notify(editor.id) }
		return
	}
	mut payload := state_modifiers_payload(modifiers)
	payload['x'] = window.mouse_position.x.str()
	payload['y'] = window.mouse_position.y.str()
	payload['row'] = position_map.previous_valid.row.str()
	payload['column'] = position_map.previous_valid.column.str()
	payload['inlay_hint_glyph'] = position_map.inlay_hint_glyph.str()
	editor.state_request('hovered_link.update', payload, mut cx)
}

fn state_modifiers_payload(modifiers Modifiers) map[string]string {
	return {
		'shift':    modifiers.shift.str()
		'control':  modifiers.control.str()
		'alt':      modifiers.alt.str()
		'platform': modifiers.platform.str()
		'function': modifiers.function.str()
	}
}

fn state_secondary(modifiers Modifiers, cx &EditorContext) bool {
	return if cx.platform in ['mac', 'macos', 'darwin'] {
		modifiers.platform
	} else {
		modifiers.control
	}
}

pub fn Editor.is_cmd_or_ctrl_pressed(modifiers Modifiers, cx &EditorContext) bool {
	return if cx.settings.multi_cursor_modifier == 'alt' {
		state_secondary(modifiers, cx)
	} else {
		modifiers.alt
	}
}

pub fn Editor.is_alt_pressed(modifiers Modifiers, cx &EditorContext) bool {
	return if cx.settings.multi_cursor_modifier == 'alt' {
		modifiers.alt
	} else {
		state_secondary(modifiers, cx)
	}
}

pub fn Editor.columnar_selection_mode(modifiers Modifiers, cx &EditorContext) ?string {
	mut count := 0
	for pressed in [modifiers.shift, modifiers.control, modifiers.alt, modifiers.platform,
		modifiers.function] {
		if pressed { count++ }
	}
	if modifiers.shift && count == 2 {
		if Editor.is_cmd_or_ctrl_pressed(modifiers, cx) { return 'from_mouse' }
		if Editor.is_alt_pressed(modifiers, cx) { return 'from_selection' }
	}
	return none
}

pub fn (mut editor Editor) update_selection_mode(modifiers Modifiers, position_map &StatePositionMap, mut window EditorWindow, mut cx EditorContext) {
	mode := Editor.columnar_selection_mode(modifiers, cx) or { return }
	if editor.state.pending_selection == none { return }
	editor.state_request('selection.begin_columnar', {
		'row':         position_map.previous_valid.row.str()
		'column':      position_map.previous_valid.column.str()
		'goal_column': position_map.exact_unclipped.column.str()
		'reset':       'false'
		'mode':        mode
	}, mut cx)
}

fn state_point_before(a Point, b Point) bool {
	return a.row < b.row || a.row == b.row && a.column < b.column
}

// editor.rs:4258-4307
pub fn (editor &Editor) active_run_indicators(range RowRange, mut window EditorWindow, mut cx EditorContext) []int {
	snapshot := editor.display_snapshot(mut cx)
	start := snapshot.to_point(DisplayPoint{ row: range.start }, .left)
	end := snapshot.to_point(DisplayPoint{ row: range.end }, .right)
	mut rows := []int{}
	for tasks in cx.state_host.runnables {
		point := tasks.position
		if state_point_before(point, start) || state_point_before(end, point) { continue }
		offset := snapshot.buffer.point_to_offset(point)
		if id := snapshot.buffer.state_buffer_id_at(offset) {
			if id in snapshot.folded_buffers { continue }
		}
		mut folded := false
		mut previous_folded := false
		for fold in snapshot.folded_ranges {
			fold_start := snapshot.buffer.offset_to_point(snapshot.buffer.resolve_anchor(fold.start)).row
			fold_end := snapshot.buffer.offset_to_point(snapshot.buffer.resolve_anchor(fold.end)).row
			if point.row >= fold_start && point.row <= fold_end { folded = true }
			if point.row > 0 && point.row - 1 >= fold_start && point.row - 1 <= fold_end {
				previous_folded = true
			}
		}
		// Skip folded indicators, unless it's the starting line of a fold.
		if folded && previous_folded { continue }
		row := snapshot.to_display_point(point, .left).row
		if row !in rows { rows << row }
	}
	return rows
}

// editor.rs:4309-4364
pub fn (editor &Editor) active_bookmarks(range RowRange, mut window EditorWindow, mut cx EditorContext) []int {
	if editor.state.bookmark_store_id == none || editor.project_id == none { return []int{} }
	snapshot := editor.display_snapshot(mut cx)
	start := snapshot.buffer.point_to_offset(snapshot.to_point(DisplayPoint{ row: range.start }, .left))
	end := snapshot.buffer.point_to_offset(snapshot.to_point(DisplayPoint{ row: range.end }, .right))
	mut rows := []int{}
	for bookmark in editor.state_all_bookmarks(cx) {
		if !cx.state_host.project_buffers[bookmark.buffer_id] { continue }
		for mapped in snapshot.buffer.state_map_all_ranges(AnchorRange{ start: bookmark.anchor, end: bookmark.anchor }) {
			offset := snapshot.buffer.resolve_anchor(mapped.start)
			if offset < start || offset > end { continue }
			first_anchor := snapshot.buffer.state_map_anchor(bookmark.anchor) or { continue }
			row := snapshot.display_point_for_anchor(first_anchor).row
			if row !in rows { rows << row }
		}
	}
	return rows
}

// editor.rs:4366-4383
pub fn (editor &Editor) render_bookmark(row int) StateGutterElement {
	return StateGutterElement{ kind: 'bookmark', icon: 'Bookmark', color: 'Info', row: row, focus_handle: editor.focus_handle, tooltip_title: 'Remove Bookmark', tooltip_action: 'ToggleBookmark', tooltip_meta: 'Right-click for more options' }
}

// editor.rs:4390-4447
pub fn (editor &Editor) active_breakpoints(range RowRange, mut window EditorWindow, mut cx EditorContext) map[int]StateMappedBreakpoint {
	mut result := map[int]StateMappedBreakpoint{}
	if editor.state.breakpoint_store_id == none { return result.clone() }
	snapshot := editor.display_snapshot(mut cx)
	start := snapshot.buffer.point_to_offset(snapshot.to_point(DisplayPoint{ row: range.start }, .left))
	end := snapshot.buffer.point_to_offset(snapshot.to_point(DisplayPoint{ row: range.end }, .right))
	for breakpoint in editor.state_all_breakpoints(cx) {
		if breakpoint.buffer_id !in editor.state_all_buffer_ids() { continue }
		for mapped in snapshot.buffer.state_map_all_ranges(AnchorRange{ start: breakpoint.anchor, end: breakpoint.anchor }) {
			offset := snapshot.buffer.resolve_anchor(mapped.start)
			if offset < start || offset > end { continue }
			row := snapshot.display_point_for_anchor(mapped.start).row
			result[row] = StateMappedBreakpoint{ anchor: mapped.start, breakpoint: breakpoint }
		}
	}
	return result.clone()
}

// editor.rs:4449-4713. Menu entries carry the captured values of each Rust
// closure; state_activate_gutter_menu is their concrete V continuation.
pub fn (editor &Editor) gutter_context_menu(original_anchor Anchor, display_row int, mut window EditorWindow, mut cx EditorContext) StateMouseMenu {
	row := editor.buffer.offset_to_point(editor.buffer.resolve_anchor(original_anchor)).row
	mut existing := ?StateBreakpoint(none)
	mut anchor := original_anchor
	if found := editor.breakpoint_at_row(row, cx) {
		anchor = found.position
		existing = state_breakpoint_from_editing(found, &editor.buffer, cx)
	}
	has_breakpoint := existing != none
	bp := existing or { StateBreakpoint{ anchor: anchor } }
	has_bookmark := editor.bookmark_at_row(row, cx) != none
	mut items := []StateMenuItem{}
	for runnable in cx.state_host.runnables {
		if editor.display.to_display_point(runnable.position, .left).row == display_row && runnable.status in [
			'passed',
			'failed',
		] {
			items << StateMenuItem{ label: 'Clear Run Status', action: .clear_run_status, anchor: anchor, row: row }
			items << StateMenuItem{ action: .separator }
			break
		}
	}
	if cx.state_host.run_to_cursor_available {
		items << StateMenuItem{ label: 'Run to Cursor', action: .run_to_cursor, anchor: anchor, row: row }
		items << StateMenuItem{ action: .separator }
	}
	if has_breakpoint {
		items << StateMenuItem{ label: if bp.enabled { 'Disable' } else { 'Enable' }, action: .invert_breakpoint, anchor: anchor, row: row, breakpoint: bp.clone() }
	}
	items << StateMenuItem{
		label:      if has_breakpoint {
			'Unset Breakpoint'
		} else {
			'Set Breakpoint'
		}
		action:     .toggle_breakpoint
		anchor:     anchor
		row:        row
		breakpoint: bp.clone()
	}
	items << StateMenuItem{
		label:      if bp.log_message != none {
			'Edit Log Breakpoint'
		} else {
			'Set Log Breakpoint'
		}
		action:     .edit_log
		anchor:     anchor
		row:        row
		breakpoint: bp.clone()
	}
	items << StateMenuItem{
		label:      if bp.condition != none {
			'Edit Condition Breakpoint'
		} else {
			'Set Condition Breakpoint'
		}
		action:     .edit_condition
		anchor:     anchor
		row:        row
		breakpoint: bp.clone()
	}
	items << StateMenuItem{
		label:      if bp.hit_condition != none {
			'Edit Hit Condition Breakpoint'
		} else {
			'Set Hit Condition Breakpoint'
		}
		action:     .edit_hit_condition
		anchor:     anchor
		row:        row
		breakpoint: bp.clone()
	}
	items << StateMenuItem{ action: .separator }
	items << StateMenuItem{
		label:  if editor.state.show_git_blame_gutter {
			'Close Git Blame'
		} else {
			'Open Git Blame'
		}
		action: .toggle_git_blame
		anchor: anchor
		row:    row
	}
	items << StateMenuItem{ action: .separator }
	items << StateMenuItem{ label: if has_bookmark { 'Remove Bookmark' } else { 'Add Bookmark' }, action: .toggle_bookmark, anchor: anchor, row: row }
	if has_bookmark {
		items << StateMenuItem{ label: 'Edit Bookmark', action: .edit_bookmark, anchor: anchor, row: row }
	}
	id := cx.allocate_id()
	menu_focus := cx.allocate_id()
	editor.state_request('context_menu.create', {
		'menu_id':       id.str()
		'focus_context': editor.focus_handle.str()
		'on_blur':       'empty_subscription'
	}, mut cx)
	return StateMouseMenu{ id: id, focus_handle: menu_focus, context_focus_handle: editor.focus_handle, items: items }
}

pub fn (mut editor Editor) state_activate_gutter_menu(item StateMenuItem, mut window EditorWindow, mut cx EditorContext) {
	match item.action {
		.separator {}
		.clear_run_status {
			editor.state_request('runnable.clear_status', {
				'row': item.row.str()
			}, mut cx)
		}
		.run_to_cursor {
			anchor := editor.buffer.anchor_before(editor.buffer.point_to_offset(Point{ row: item.row }))
			editor.state_select_ranges([AnchorRange{ start: anchor, end: anchor }], mut cx)
			editor.state_request('window.dispatch_action', {
				'action':           'RunToCursor'
				'selection_scroll': 'none'
			}, mut cx)
		}
		.toggle_git_blame { editor.state_request('git_blame.toggle', {}, mut cx) }
		.toggle_bookmark {
			cx.request(EditorRequest{ editor_id: editor.id, kind: 'bookmark.toggle_at_anchor', ranges: [AnchorRange{ start: item.anchor, end: item.anchor }] })
		}
		.edit_bookmark {
			cx.request(EditorRequest{ editor_id: editor.id, kind: 'bookmark.edit_at_anchor', ranges: [AnchorRange{ start: item.anchor, end: item.anchor }] })
		}
		else {
			bp := item.breakpoint or { StateBreakpoint{} }
			converted := EditingBreakpoint{ enabled: bp.enabled, log_message: bp.log_message, condition: bp.condition, hit_condition: bp.hit_condition }
			match item.action {
				.invert_breakpoint {
					editor.edit_breakpoint_at_anchor(item.anchor, converted, EditingBreakpointEdit{ kind: .invert_state }, mut cx)
				}
				.toggle_breakpoint {
					editor.edit_breakpoint_at_anchor(item.anchor, converted, EditingBreakpointEdit{ kind: .toggle }, mut cx)
				}
				.edit_log {
					editor.add_edit_breakpoint_block(item.anchor, converted, .log_message, mut window, mut cx)
				}
				.edit_condition {
					editor.add_edit_breakpoint_block(item.anchor, converted, .condition, mut window, mut cx)
				}
				.edit_hit_condition {
					editor.add_edit_breakpoint_block(item.anchor, converted, .hit_condition, mut window, mut cx)
				}
				else {}
			}
		}
	}
}

// editor.rs:4715-4801
pub fn (editor &Editor) render_breakpoint(position Anchor, row int, breakpoint StateBreakpoint, cx &EditorContext) StateGutterElement {
	rejected := if verified := breakpoint.verified { !verified } else { false }
	icon := if breakpoint.log_message != none {
		if breakpoint.enabled { 'DebugLogBreakpoint' } else { 'DebugDisabledLogBreakpoint' }
	} else {
		if breakpoint.enabled { 'DebugBreakpoint' } else { 'DebugDisabledBreakpoint' }
	}
	meta := if rejected {
		'No executable code is associated with this line.'
	} else if breakpoint.enabled {
		'${cx.state_host.secondary_keystroke_display}-click to disable\nright-click for more options'
	} else {
		'Right-click for more options'
	}
	return StateGutterElement{
		kind:            'breakpoint'
		icon:            icon
		color:           if rejected {
			'Disabled'
		} else {
			'Debugger'
		}
		warning:         rejected
		row:             row
		anchor:          position
		breakpoint:      breakpoint
		focus_handle:    editor.focus_handle
		tooltip_enabled: !editor.has_mouse_context_menu()
		tooltip_title:   'Unset breakpoint'
		tooltip_action:  'ToggleBreakpoint'
		tooltip_meta:    meta
	}
}

// editor.rs:4803-4875
pub fn (editor &Editor) render_gutter_hover_button(position Anchor, row int, mut window EditorWindow, mut cx EditorContext) StateGutterElement {
	show_breakpoints := editor.state.show_breakpoints or { cx.settings.show_breakpoints }
	show_bookmarks := editor.state.show_bookmarks or { cx.settings.show_bookmarks }
	primary := if show_breakpoints { 'breakpoint' } else { 'bookmark' }
	secondary := if show_bookmarks {
		'bookmark'
	} else if show_breakpoints {
		'breakpoint'
	} else {
		'bookmark'
	}
	if !show_breakpoints && !show_bookmarks {
		cx.errors << 'Trying to place gutter_hover without anything enabled!!'
	}
	intent := if state_secondary(window.modifiers, cx) { secondary } else { primary }
	return StateGutterElement{
		kind:             'hover'
		icon:             if intent == 'breakpoint' {
			'DebugBreakpoint'
		} else {
			'Bookmark'
		}
		color:            if intent == 'breakpoint' { 'Debugger' } else { 'Info' }
		row:              row
		anchor:           position
		primary_intent:   primary
		secondary_intent: secondary
		focus_handle:     editor.focus_handle
		tooltip_enabled:  !editor.has_mouse_context_menu()
		tooltip_action:   'GutterButtonTooltip'
	}
}

pub fn (mut editor Editor) state_activate_gutter_element(element StateGutterElement, right_click bool, modifiers Modifiers, position StateSize, mut window EditorWindow, mut cx EditorContext) {
	anchor := element.anchor or { editor.display.anchor_at(DisplayPoint{ row: element.row }, .left) }
	if right_click {
		menu := editor.gutter_context_menu(anchor, element.row, mut window, mut cx)
		editor.deploy_mouse_context_menu(position, menu, mut window, mut cx)
		return
	}
	if element.kind == 'bookmark' {
		editor.state_request('bookmark.toggle_at_row', {
			'row': element.row.str()
		}, mut cx)
		return
	}
	window.focused_handle = editor.focus_handle
	if element.kind == 'breakpoint' {
		bp := element.breakpoint or { StateBreakpoint{} }
		action := if modifiers.platform || !bp.enabled {
			StateMenuAction.invert_breakpoint
		} else {
			StateMenuAction.toggle_breakpoint
		}
		editor.state_activate_gutter_menu(StateMenuItem{ action: action, anchor: anchor, row: element.row, breakpoint: bp.clone() }, mut window, mut cx)
	} else {
		intent := if state_secondary(window.modifiers, cx) {
			element.secondary_intent
		} else {
			element.primary_intent
		}
		if intent == 'bookmark' {
			editor.state_request('bookmark.toggle_at_row', {
				'row': element.row.str()
			}, mut cx)
		} else {
			editor.state_activate_gutter_menu(StateMenuItem{ action: .toggle_breakpoint, anchor: anchor, row: element.row, breakpoint: StateBreakpoint{} }, mut window, mut cx)
		}
	}
}

// editor.rs:4877-4899
pub fn Editor.build_tasks_context(project_id u64, buffer BufferSnapshot, buffer_row int, tasks StateRunnable, mut cx EditorContext) u64 {
	position := Point{ row: buffer_row, column: tasks.column }
	anchor := buffer.anchor_after(buffer.point_to_offset(position))
	// Fill in the environmental variables from the tree-sitter captures
	mut variables := map[string]string{}
	for capture_name, value in tasks.extra_variables { variables[capture_name] = value }
	context := StateTaskContext{ buffer_id: buffer.id, location: AnchorRange{ start: anchor, end: anchor }, variables: variables }
	return cx.request(EditorRequest{ project_id: project_id, buffer_id: buffer.id, kind: 'task_store.task_context_for_location', ranges: [context.location], payload: context.variables.clone() })
}

// Both partitions read one debugger/bookmark snapshot. Session verification is
// supplied separately by the debugger adapter because it is session-specific.
fn state_breakpoint_from_editing(value EditingBreakpointAt, buffer &BufferSnapshot, cx &EditorContext) StateBreakpoint {
	position := buffer.state_underlying_anchor(value.position) or { value.position }
	key := '${position.buffer_id}:${position.offset}'
	mut verified := ?bool(none)
	if flag := cx.state_host.breakpoint_verification[key] { verified = flag }
	return StateBreakpoint{ anchor: position, buffer_id: position.buffer_id, enabled: value.breakpoint.enabled, log_message: value.breakpoint.log_message, condition: value.breakpoint.condition, hit_condition: value.breakpoint.hit_condition, verified: verified }
}

fn (editor &Editor) state_all_breakpoints(cx &EditorContext) []StateBreakpoint {
	mut result := []StateBreakpoint{}
	for value in cx.editing_host.breakpoints {
		result << state_breakpoint_from_editing(value, &editor.buffer, cx)
	}
	return result
}

fn (editor &Editor) state_all_bookmarks(cx &EditorContext) []StateBookmark {
	mut result := []StateBookmark{}
	for value in cx.editing_host.bookmarks {
		position := editor.buffer.state_underlying_anchor(value) or { continue }
		result << StateBookmark{ anchor: position, buffer_id: position.buffer_id }
	}
	return result
}
