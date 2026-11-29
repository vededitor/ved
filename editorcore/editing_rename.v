// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// editor.rs:8156. The provider task captures byte positions from one coherent
// snapshot; the continuation resumes against the then-current selection.
pub fn (mut e Editor) rename(mut window EditorWindow, mut cx EditorContext) ?u64 {
	if e.is_read_only() || (!cx.editing_host.rename_provider_available && e.state.semantics_provider_id == none) {
		return none
	}
	if e.selections.len == 0 { return none }
	selection := e.state_newest_selection()
	cursor := e.rename_target_anchor()
	cursor_position := cx.editing_host.buffer_position(cursor, &e.buffer) or { return none }
	head := cx.editing_host.buffer_position(selection.head(), &e.buffer) or { return none }
	tail := cx.editing_host.buffer_position(selection.tail(), &e.buffer) or { return none }
	if cursor_position.buffer_id != head.buffer_id || cursor_position.buffer_id != tail.buffer_id {
		return none
	}
	id := cx.request(EditorRequest{ editor_id: e.id, buffer_id: cursor_position.buffer_id, kind: 'semantics_range_for_rename', offset_ranges: [OffsetRange{ start: cursor_position.offset, end: cursor_position.offset }] })
	e.editing.rename_preparations[id] = EditingRenamePreparation{ task_id: id, buffer_id: cursor_position.buffer_id, cursor_offset: cursor_position.offset, head_offset: head.offset, tail_offset: tail.offset }
	return id
}

pub fn (mut e Editor) complete_rename_preparation(task_id u64, target ?EditingRenameTarget, failure ?string, mut window EditorWindow, mut cx EditorContext) ! {
	preparation := e.editing.rename_preparations[task_id] or { return }
	e.editing.rename_preparations.delete(task_id)
	if message := failure { return error(message) }
	rename_target := target or { return }
	relative_cursor := editing_saturating_sub(preparation.cursor_offset, rename_target.range.start)
	relative_head := editing_saturating_sub(preparation.head_offset, rename_target.range.start)
	relative_tail := editing_saturating_sub(preparation.tail_offset, rename_target.range.start)
	e.take_rename(false, mut window, mut cx)
	if e.selections.len == 0 { return }
	newest := e.state_newest_selection()
	cursor := e.buffer.resolve_anchor(newest.head())
	start := editing_saturating_sub(cursor, relative_cursor)
	end := start + rename_target.range.end - rename_target.range.start
	range := AnchorRange{ start: e.buffer.anchor_before(start), end: e.buffer.anchor_after(end) }
	old_name := e.buffer.slice(OffsetRange{ start: start, end: end })
	e.state.show_local_selections = false
	mut child := Editor.single_line(mut window, mut cx)
	child.buffer.apply_edits([TextEdit{ range: OffsetRange{}, text: old_name.clone() }])!
	child.display.buffer = child.buffer.snapshot()
	mut child_range := OffsetRange{ start: 0, end: old_name.len }
	if relative_head != relative_tail {
		proposed := OffsetRange{ start: editing_min(relative_head, relative_tail), end: editing_max(relative_head, relative_tail) }
		if proposed.end <= old_name.len { child_range = proposed }
	}
	child.selections = [Selection{ id: 0, start: child.buffer.anchor_before(child_range.start), end: child.buffer.anchor_after(child_range.end) }]
	child.state.subscriptions << 'focus_in:parent_${e.id}'
	child_id := child.id
	child_focus := child.focus_handle
	cx.editors[child_id] = &child
	mut highlights := []AnchorRange{}
	if write := e.clear_background_highlights('document_highlight_write', mut cx) {
		highlights << write.ranges
	}
	if read := e.clear_background_highlights('document_highlight_read', mut cx) {
		highlights << read.ranges
	}
	e.highlight_text('rename', highlights, HighlightStyle{ fade_out: f32(0.6) }, mut cx)
	window.focused_handle = child_focus
	block_ids := e.insert_blocks([EventBlock{ position: range.start, height: 1, style: 'flex', placement: 'below', priority: 0, renderer: 'rename_editor:${child_id}' }], Autoscroll{}, mut cx)
	block_id := if block_ids.len > 0 { block_ids[0] } else { u64(0) }
	e.editing.pending_rename = EditingRenameState{ range: range, old_name: old_name.clone(), new_name: old_name, child_editor_id: child_id, child_focus_handle: child_focus, block_id: block_id, server_id: rename_target.server_id, child_focused: true, child_head: child_range.end, child_selection: child_range, syntax_highlight_id: rename_target.syntax_highlight_id }
	cx.request(EditorRequest{
		editor_id: e.id
		kind:      'subscribe_rename_editor_focus'
		payload:   {
			'child_editor_id': child_id.str()
			'event':           'focused_in'
		}
	})
}

// The GPUI renderer's owned style snapshot is reconstructed on every call.
// Padding follows anchor_x, text uses the parent's syntax style, and mouse
// propagation is blocked except for scroll events.
pub fn (mut e Editor) render_rename_block(anchor_x f32, mut cx EditorContext) UiElement {
	rename := e.pending_rename() or { return UiElement{} }
	mut element := UiElement{
		kind:   'editor'
		id:     rename.child_editor_id.str()
		text:   rename.new_name.clone()
		styles: {
			'background':        'transparent'
			'padding_left':      anchor_x.str()
			'block_mouse':       'except_scroll'
			'inlay_font_weight': 'bold'
		}
	}
	if style := e.style {
		element.styles['font_family'] = style.text.font_family.clone()
		element.styles['font_size'] = style.text.font_size.str()
		element.styles['line_height'] = style.text.line_height.str()
		element.styles['scrollbar_width'] = style.scrollbar_width.str()
		if highlight_id := rename.syntax_highlight_id {
			element.styles['syntax_highlight_id'] = highlight_id.str()
		}
		if mut child := cx.editors[rename.child_editor_id] {
			mut rename_style := style.clone()
			rename_style.background.a = 0
			rename_style.inlay_hints_style = make_inlay_hints_style(&cx)
			rename_style.inlay_hints_style.font_weight = 700
			child.style = rename_style
		}
	}
	return element
}

pub fn (mut e Editor) update_pending_rename_text(text string, child_head int, focused bool, mut cx EditorContext) {
	stored := e.pending_rename() or { return }
	mut rename := stored.clone()
	rename.new_name = text.clone()
	rename.child_head = child_head
	rename.child_focused = focused
	if mut child := cx.editors[rename.child_editor_id] {
		child.buffer.apply_edits([TextEdit{ range: OffsetRange{ start: 0, end: child.buffer.text.len }, text: text }]) or { cx.log_error(err.msg()) }
		child.selections = [Selection{ start: child.buffer.anchor_before(child_head), end: child.buffer.anchor_after(child_head) }]
	}
	e.editing.pending_rename = rename
}

// editor.rs:8359.
pub fn (mut e Editor) confirm_rename(mut window EditorWindow, mut cx EditorContext) ?u64 {
	if e.is_read_only() { return none }
	mut rename := e.take_rename(false, mut window, mut cx) or { return none }
	if child := cx.editors[rename.child_editor_id] { rename.new_name = child.buffer.text.clone() }
	if editing_trim_end(rename.new_name.clone()).trim_space().len == 0 { return u64(0) }
	workspace_id := e.workspace_id or { return none }
	start := cx.editing_host.buffer_position(rename.range.start, &e.buffer) or { return none }
	end := cx.editing_host.buffer_position(rename.range.end, &e.buffer) or { return none }
	if start.buffer_id != end.buffer_id || (!cx.editing_host.rename_provider_available && e.state.semantics_provider_id == none) {
		return none
	}
	mut payload := {
		'offset':       start.offset.str()
		'workspace_id': workspace_id.str()
	}
	if server := rename.server_id { payload['server_id'] = server.str() }
	id := cx.request(EditorRequest{ editor_id: e.id, workspace_id: workspace_id, buffer_id: start.buffer_id, kind: 'semantics_perform_rename', payload: payload, text: rename.new_name.clone() })
	e.editing.rename_confirmations[id] = rename
	return id
}

pub fn (mut e Editor) complete_confirm_rename(task_id u64, transaction StateProjectTransaction, failure ?string, mut window EditorWindow, mut cx EditorContext) ! {
	rename := e.editing.rename_confirmations[task_id] or { return }
	e.editing.rename_confirmations.delete(task_id)
	if message := failure { return error(message) }
	workspace_id := e.workspace_id or { return }
	e.open_project_transaction(workspace_id, transaction, 'Rename: ${rename.old_name} → ${rename.new_name}', mut window, mut cx)!
	e.refresh_document_highlights(mut cx)
}

// editor.rs:8415. Removing the owned state before subsequent mutations avoids
// retaining the Rust child-editor borrow over parent focus and block changes.
pub fn (mut e Editor) take_rename(moving_cursor bool, mut window EditorWindow, mut cx EditorContext) ?EditingRenameState {
	mut rename := e.pending_rename() or { return none }
	e.editing.pending_rename = none
	if child := cx.editors[rename.child_editor_id] {
		rename.new_name = child.buffer.text.clone()
		if child.selections.len > 0 {
			rename.child_head = child.buffer.resolve_anchor(child.state_newest_selection().head())
		}
		rename.child_focused = (window.focused_handle or { u64(0) }) == child.focus_handle
	}
	if rename.child_focused { window.focused_handle = e.focus_handle }
	e.remove_blocks([rename.block_id], Autoscroll{}, mut cx)
	e.clear_highlights('rename', mut cx)
	e.state.show_local_selections = true
	if moving_cursor {
		start := e.buffer.resolve_anchor(rename.range.start)
		end := e.buffer.resolve_anchor(rename.range.end)
		offset := editing_min(e.buffer.clip_offset(start + rename.child_head, .left), end)
		anchor := e.buffer.anchor_before(offset)
		e.editing_select([Selection{ id: 0, start: anchor, end: anchor }], false, mut cx)
	} else {
		e.refresh_document_highlights(mut cx)
	}
	return rename
}

pub fn (e &Editor) pending_rename() ?EditingRenameState {
	if rename := e.editing.pending_rename { return rename.clone() }
	return none
}

pub fn (mut e Editor) rename_editor_focused(mut cx EditorContext) {
	cx.emit(EditorEvent{ editor_id: e.id, kind: 'focused_in' })
}
