// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import os

// editor.rs:2764-2931
pub fn (mut editor Editor) deploy_mouse_context_menu(position StateSize, menu StateMouseMenu, mut window EditorWindow, mut cx EditorContext) {
	mut positioned := menu.clone()
	positioned.x = position.width
	positioned.y = position.height
	editor.state.mouse_context_menu = positioned
	editor.state_request('mouse_menu.deploy', {
		'menu_id':  menu.id.str()
		'x':        position.width.str()
		'y':        position.height.str()
		'position': 'pinned_to_screen'
	}, mut cx)
}

pub fn (editor &Editor) mouse_menu_is_focused(window &EditorWindow) bool {
	if menu := editor.state.mouse_context_menu {
		return (window.focused_handle or { 0 }) == menu.focus_handle
	}
	return false
}

pub fn (editor &Editor) key_context(window &EditorWindow, cx &EditorContext) StateKeyContext {
	return editor.key_context_internal(editor.state.active_edit_prediction, window, cx)
}

pub fn (editor &Editor) key_context_internal(has_active_edit_prediction bool, window &EditorWindow, cx &EditorContext) StateKeyContext {
	mut context := StateKeyContext{
		values: {
			'os':   cx.platform
			'mode': editor.mode.kind.str()
		}
	}
	context.add('Editor')
	if cx.state_host.settings.jupyter_enabled { context.add('jupyter') }
	if editor.editing.pending_rename != none { context.add('renaming') }
	if editor.state.pending_inline_input { context.add('inline_input') }
	if editor.state.snippet_stack.len > 0 {
		snippet := editor.state.snippet_stack.last()
		context.add('in_snippet')
		if snippet.active_index > 0 { context.add('has_previous_tabstop') }
		if snippet.active_index < int_max(snippet.ranges.len - 1, 0) {
			context.add('has_next_tabstop')
		}
	}
	if menu := editor.state.context_menu {
		if menu.visible {
			if menu.kind == .completions {
				context.add('menu')
				context.add('showing_completions')
			}
			if menu.kind == .code_actions {
				context.add('menu')
				context.add('showing_code_actions')
			}
		}
	}
	if editor.state.signature_count > 1 { context.add('showing_signature_help') }
	if editor.state.debugger_hover_keyboard { context.add('DebuggerHover') }
	// Disable vim contexts when a sub-editor (e.g. rename/inline assistant) is focused.
	if editor.focus_handle !in cx.state_host.contains_focused_handles || (window.focused_handle or { 0 }) == editor.focus_handle || editor.mouse_menu_is_focused(window) {
		for tag in cx.state_host.addon_context_tags { context.add(tag) }
		for key, value in cx.state_host.addon_context_values { context.values[key] = value }
	}
	if editor.buffer.singleton {
		if file := editor.buffer.file {
			extension := os.file_ext(file.path).trim_left('.')
			if extension != '' { context.values['extension'] = extension.to_lower() }
		}
	} else {
		context.add('multibuffer')
	}
	if has_active_edit_prediction {
		context.add(edit_prediction_key_context)
		context.add('copilot_suggestion')
	}
	if editor.state.in_leading_whitespace { context.add('in_leading_whitespace') }
	context.values['edit_prediction_mode'] = if editor.state.edit_prediction_requires_modifier {
		'subtle'
	} else {
		'eager'
	}
	if editor.state.selection_mark_mode { context.add('selection_mode') }
	if editor.selections.len > 1 { context.add('multiple_selections') }
	if editor.mode.kind in [.single_line, .auto_height] && editor.selections.len == 1 {
		range := editor.selections[0].offsets(&editor.buffer)
		if range.start == range.end {
			if range.end == 0 { context.add('start_of_input') }
			if range.end == editor.buffer.text.len { context.add('end_of_input') }
		}
	}
	if cx.state_host.expanded_diff_hunks { context.add('diffs_expanded') }
	if editor.state.navigation_preview { context.add('in_preview') }
	return context
}

// editor.rs:3540-3611
pub fn (mut editor Editor) cancel(mut window EditorWindow, mut cx EditorContext) {
	editor.state.selection_mark_mode = false
	editor.state.selection_drag_active = false
	if editor.dismiss_menus_and_popups(true, mut window, mut cx) {
		cx.notify(editor.id)
		return
	}
	if cx.state_host.expanded_diff_hunks {
		cx.state_host.expanded_diff_hunks = false
		editor.state_request('diff.clear_expanded_hunks', {}, mut cx)
		cx.notify(editor.id)
		return
	}
	if editor.state.show_git_blame_gutter && !(editor.state.blame_present && editor.state.blame_static) {
		editor.state.show_git_blame_gutter = false
		cx.notify(editor.id)
		return
	}
	cancelling_group := editor.state.pending_selection == none && editor.selections.len > 1
	if editor.mode.kind == .full {
		mut changed := false
		if pending := editor.state.pending_selection {
			editor.state.pending_selection = none
			if editor.selections.len == 0 { editor.selections = [pending] }
			changed = true
		} else if editor.selections.len > 0 {
			mut oldest := editor.selections[0]
			for selection in editor.selections {
				if selection.id < oldest.id { oldest = selection }
			}
			if editor.selections.len > 1 {
				editor.selections = [oldest]
				changed = true
			} else if editor.buffer.resolve_anchor(oldest.start) != editor.buffer.resolve_anchor(oldest.end) {
				head := oldest.head()
				editor.selections = [Selection{ ...oldest, start: head, end: head }]
				changed = true
			}
		}
		if changed {
			if cancelling_group { editor.add_selections_state = none }
			cx.emit(EditorEvent{ editor_id: editor.id, kind: 'selections_changed', local: true })
			cx.notify(editor.id)
			return
		}
	}
	editor.state_request('window.propagate', {}, mut cx)
}

pub fn (mut editor Editor) dismiss_menus_and_popups(is_user_requested bool, mut window EditorWindow, mut cx EditorContext) bool {
	mut dismissed := false
	if editor.editing.pending_rename != none {
		editor.take_rename(false, mut window, mut cx)
		dismissed = true
	}
	if editor.state.pending_inline_input {
		editor.state.pending_inline_input = false
		editor.state_request('inline_input.take', {}, mut cx)
		dismissed = true
	}
	if editor.state.inline_blame_popover {
		editor.state.inline_blame_popover = false
		editor.state_request('blame.hide_popover', {
			'cancel': 'true'
		}, mut cx)
		dismissed = true
	}
	if editor.state.hover_visible {
		editor.state.hover_visible = false
		editor.state_request('hover.hide', {}, mut cx)
		dismissed = true
	}
	if editor.state.signature_help_visible {
		editor.state.signature_help_visible = false
		editor.state_request('signature_help.hide', {
			'reason': 'escape'
		}, mut cx)
		dismissed = true
	}
	if editor.hide_context_menu(mut window, mut cx) != none { dismissed = true }
	// Query through the borrowed accessor before replacing the owning option.
	// This keeps cleanup typed as ?StateMouseMenu instead of a narrowed payload.
	if editor.has_mouse_context_menu() {
		editor.state.mouse_context_menu = none
		dismissed = true
	}
	if is_user_requested && editor.state.active_edit_prediction {
		editor.state.active_edit_prediction = false
		editor.state_request('edit_prediction.discard', {
			'reason': 'rejected'
		}, mut cx)
		dismissed = true
	}
	if editor.state.snippet_stack.len > 0 {
		editor.state.snippet_stack.delete_last()
		dismissed = true
	}
	if editor.state.diff_review_drag_active {
		editor.state.diff_review_drag_active = false
		editor.state_request('diff_review.cancel_drag', {}, mut cx)
		dismissed = true
	}
	if editor.state.diff_review_overlays.len > 0 {
		editor.state.diff_review_overlays.clear()
		editor.state_request('diff_review.dismiss_all_overlays', {}, mut cx)
		dismissed = true
	}
	if editor.mode.kind == .full && editor.state.active_diagnostic_group {
		editor.state.active_diagnostic_group = false
		editor.state_request('diagnostics.dismiss', {}, mut cx)
		dismissed = true
	}
	return dismissed
}

// editor.rs:3613-3750
pub fn (mut editor Editor) open_transaction_for_hidden_buffers(workspace_id u64, transaction StateProjectTransaction, title string, mut window EditorWindow, mut cx EditorContext) {
	if transaction.entries.len == 0 { return }
	mut already_open := true
	for entry in transaction.entries {
		mut found := false
		for other in cx.state_host.workspace_editors {
			if other.editor_id != editor.id && other.singleton && other.buffer_id == entry.buffer_id {
				found = true
				break
			}
		}
		if !found {
			already_open = false
			break
		}
	}
	if !already_open {
		editor.open_project_transaction(workspace_id, transaction, title, mut window, mut cx) or { return }
	}
}

pub fn (mut editor Editor) open_project_transaction(workspace_id u64, transaction StateProjectTransaction, title string, mut window EditorWindow, mut cx EditorContext) ! {
	mut entries := transaction.entries.clone()
	entries.sort_with_compare(fn (a &StateTransactionEntry, b &StateTransactionEntry) int {
		if a.file_path == none { return if b.file_path == none { 0 } else { -1 } }
		if b.file_path == none { return 1 }
		return compare_strings(a.file_path or { '' }, b.file_path or { '' })
	})
	if entries.len == 0 { return }
	// If the project transaction's edits are all contained within this editor,
	// avoid opening a new editor to display them.
	if entries.len == 1 {
		entry := entries[0]
		head := editor.state_newest_selection().head()
		mut context := ?OffsetRange(none)
		if editor.buffer.singleton && editor.buffer.id == entry.buffer_id {
			context = OffsetRange{ start: 0, end: editor.buffer.text.len }
		} else {
			position := editor.buffer.resolve_anchor(head)
			for excerpt in editor.buffer.excerpts {
				if excerpt.buffer_id == entry.buffer_id && position >= excerpt.range.start && position <= excerpt.range.end {
					context = excerpt.buffer_range
					break
				}
			}
		}
		if range := context {
			mut all_inside := true
			mut edited := entry.edited_offsets.clone()
			if edited.len == 0 {
				for points in entry.edited_ranges {
					edited << OffsetRange{ start: entry.buffer.point_to_offset(points.start), end: entry.buffer.point_to_offset(points.end) }
				}
			}
			for changed in edited {
				if changed.start < range.start || changed.end > range.end {
					all_inside = false
					break
				}
			}
			if all_inside { return }
		}
	}
	context_lines := cx.state_host.settings.transaction_context_lines
	mut excerpt_buffer := BufferSnapshot{ id: cx.allocate_id(), singleton: false, title_override: title }
	mut highlights := []AnchorRange{}
	for entry in entries {
		mut ranges := entry.edited_ranges.clone()
		if ranges.len == 0 {
			for offsets in entry.edited_offsets {
				ranges << PointRange{ start: entry.buffer.offset_to_point(offsets.start), end: entry.buffer.offset_to_point(offsets.end) }
			}
		}
		mut expanded := []OffsetRange{}
		for range in ranges {
			start := entry.buffer.point_to_offset(Point{ row: int_max(0, range.start.row - context_lines) })
			end_row := int_min(entry.buffer.max_point().row, range.end.row + context_lines)
			end := entry.buffer.point_to_offset(Point{ row: end_row, column: entry.buffer.line_len(end_row) })
			expanded << OffsetRange{ start: start, end: end }
		}
		expanded.sort(a.start < b.start)
		mut merged := []OffsetRange{}
		for range in expanded {
			if merged.len > 0 && range.start <= merged.last().end {
				merged[merged.len - 1].end = int_max(merged.last().end, range.end)
			} else {
				merged << range
			}
		}
		for context_range in merged {
			if excerpt_buffer.text.len > 0 { excerpt_buffer.text += '\n' }
			start := excerpt_buffer.text.len
			excerpt_buffer.text += entry.buffer.slice(context_range)
			excerpt_buffer.excerpts << Excerpt{ id: u64(excerpt_buffer.excerpts.len + 1), buffer_id: entry.buffer_id, range: OffsetRange{ start: start, end: excerpt_buffer.text.len }, buffer_range: context_range }
		}
		excerpt_buffer.buffers[entry.buffer_id] = BufferInfo{ id: entry.buffer_id, text: entry.buffer.text, version: entry.buffer.version, file: entry.buffer.file, language: entry.buffer.language }
		for range in ranges {
			underlying := AnchorRange{ start: entry.buffer.anchor_after(entry.buffer.point_to_offset(range.start)), end: entry.buffer.anchor_before(entry.buffer.point_to_offset(range.end)) }
			if mapped := excerpt_buffer.state_map_range(underlying) { highlights << mapped }
		}
	}
	cx.state_host.transaction_views << StateTransactionView{ title: title, entries: entries, context_lines: context_lines, highlights: highlights.clone() }
	cx.request(EditorRequest{ editor_id: editor.id, workspace_id: workspace_id, buffer_id: excerpt_buffer.id, kind: 'multibuffer.push_project_transaction', text: title })
	mut opened := Editor.for_multibuffer(excerpt_buffer, editor.project_id, mut window, mut cx)
	opened.workspace_id = workspace_id
	opened.highlight_background('Editor', highlights.clone(), EventColorFetcher{ theme_key: 'editor_highlighted_line_background' }, mut cx)
	cx.buffers[opened.buffer.id] = opened.buffer.snapshot()
	cx.request(EditorRequest{
		editor_id:    opened.id
		workspace_id: workspace_id
		kind:         'workspace.add_to_active_pane'
		text:         title
		ranges:       highlights
		payload:      {
			'highlight_color': 'editor_highlighted_line_background'
			'activate':        'true'
		}
	})
	cx.editors[opened.id] = &opened
}

fn compare_strings(a string, b string) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

pub fn (editor &Editor) has_mouse_context_menu() bool {
	return editor.state.mouse_context_menu != none
}
