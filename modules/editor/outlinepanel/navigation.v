// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2

struct ActivateItemInput {
	item_id u64
	force   bool = true
	focus   bool
}

struct EditorSelectionInput {
	range  AnchorRange
	scroll string = 'center'
	unfold bool   = true
}

struct EditorScrollInput {
	anchor   Anchor
	offset_x f64
	offset_y f64
}

pub fn (mut panel OutlinePanel) open_selected_entry(mut window Window, mut cx OutlineContext) {
	filter := cx.editor(panel.filter_editor) or { return }
	if window.is_focused(filter.focus_handle) {
		cx.emit(HostEffect{ kind: 'propagate' })
	} else if entry := panel.selected_entry() {
		panel.scroll_editor_to_entry(&entry, true, true, mut window, mut cx)
	}
}

pub fn (mut panel OutlinePanel) cancel(mut window Window, mut cx OutlineContext) {
	filter := cx.editor(panel.filter_editor) or { return }
	cx.focus(if window.is_focused(filter.focus_handle) {
		panel.focus_handle
	} else {
		filter.focus_handle
	}, mut window)
	if panel.context_menu != none {
		panel.drop_context_menu(mut cx)
		cx.notify()
	}
}

pub fn (mut panel OutlinePanel) open_excerpts(mut window Window, mut cx OutlineContext) {
	panel.open_excerpts_with_action('{}', false, mut window, mut cx)
}

pub fn (mut panel OutlinePanel) open_excerpts_split(mut window Window, mut cx OutlineContext) {
	panel.open_excerpts_with_action('{}', true, mut window, mut cx)
}

// The native action payload is preserved when an external action carries fields.
pub fn (mut panel OutlinePanel) open_excerpts_with_action(payload string, split bool, mut window Window, mut cx OutlineContext) {
	filter := cx.editor(panel.filter_editor) or { return }
	if window.is_focused(filter.focus_handle) {
		cx.emit(HostEffect{ kind: 'propagate' })
		return
	}
	editor_id := panel.active_editor() or { return }
	entry := panel.selected_entry() or { return }
	action := if split { 'editor.open_excerpts_in_split' } else { 'editor.open_excerpts' }
	if operation_id := panel.begin_scroll_editor_to_entry(&entry, true, true, mut window, mut cx) {
		mut operation := panel.root_operation(operation_id) or { return }
		operation.after_action = action.clone()
		operation.after_action_payload = payload.clone()
		panel.root_operations[operation_id] = operation.clone()
	} else {
		cx.emit(HostEffect{ kind: action, editor_id: editor_id, window_id: window.id, payload: payload })
	}
}

pub fn (mut panel OutlinePanel) scroll_editor_to_entry(entry &PanelEntry, prefer_selection_change bool, prefer_focus_change bool, mut window Window, mut cx OutlineContext) {
	panel.begin_scroll_editor_to_entry(entry, prefer_selection_change, prefer_focus_change, mut window, mut cx)
}

fn (mut panel OutlinePanel) begin_scroll_editor_to_entry(entry &PanelEntry, prefer_selection_change bool, prefer_focus_change bool, mut window Window, mut cx OutlineContext) ?u64 {
	editor_id := panel.active_editor()?
	editor := cx.editor(editor_id)?
	snapshot := &editor.buffer
	mut change_selection := prefer_selection_change
	mut change_focus := prefer_focus_change
	mut scroll_to_buffer := ?u64(none)
	mut target := ?Anchor(none)
	match entry.kind {
		.folded_dirs {
			change_selection = false
			change_focus = false
			scroll_to_buffer = entry.folded.first_buffer_id
			for excerpt in snapshot.excerpts {
				if excerpt.context.start.buffer_id == entry.folded.first_buffer_id {
					target = snapshot.anchor_in_excerpt(excerpt.context.start)
					break
				}
			}
		}
		.fs {
			buffer_id := match entry.fs.kind {
				.directory {
					change_focus = false
					entry.fs.directory.first_buffer_id
				}
				.file { entry.fs.file.buffer_id }
				.external_file { entry.fs.external_file.buffer_id }
			}
			change_selection = false
			scroll_to_buffer = buffer_id
			for excerpt in snapshot.excerpts {
				if excerpt.context.start.buffer_id != buffer_id { continue }
				target = snapshot.anchor_in_excerpt(excerpt.context.start)
				// External-file lookup uses find_map; indexed files/directories
				// examine only their first excerpt in the pinned implementation.
				if target != none || entry.fs.kind != .external_file { break }
			}
		}
		.outline {
			if entry.outline.kind == .outline {
				target = snapshot.anchor_in_excerpt(entry.outline.outline.range.start)
				if target == none {
					target = snapshot.anchor_in_excerpt(entry.outline.outline.range.end)
				}
			} else {
				change_selection = false
				change_focus = false
				target = snapshot.anchor_in_excerpt(entry.outline.excerpt.context.start)
			}
		}
		.search { target = entry.search.match_range.start }
	}
	anchor := target?
	panel.cancel_pending_navigation(mut cx)
	id := cx.allocate_id()
	item_id := panel.active_item() or { editor_id }
	waiting := cx.request(HostRequest{ kind: 'workspace.activate_item', workspace_id: panel.workspace_id, editor_id: editor_id, item_id: item_id, window_id: window.id, payload: json2.encode(ActivateItemInput{ item_id: item_id, focus: change_focus }), synchronous: true, retained_editor_ids: [editor_id] })
	panel.root_operations[id] = RootOperation{ id: id, kind: 'activate_entry', waiting: waiting, editor_id: editor_id, item_id: item_id, entry: entry.clone(), anchor: anchor, change_selection: change_selection, change_focus: change_focus, scroll_to_buffer: scroll_to_buffer, snapshot_singleton: snapshot.singleton }
	return id
}

// Native activation is source-synchronous. The host executes it before another
// panel event; cancellation also prevents stale asynchronous adapters from
// restoring a superseded row after an editor switch or newer navigation.
fn (mut panel OutlinePanel) cancel_pending_navigation(mut cx OutlineContext) {
	for id in panel.root_operations.keys() {
		operation := panel.root_operation(id) or { continue }
		if operation.kind == 'activate_entry' { panel.cancel_root_task(id, mut cx) }
	}
}

fn (mut panel OutlinePanel) finish_scroll_editor_to_entry(operation &RootOperation, succeeded bool, mut window Window, mut cx OutlineContext) {
	if succeeded {
		entry := operation.entry or { return }
		panel.select_entry(entry, true, mut window, mut cx)
		if operation.change_selection {
			cx.emit(HostEffect{ kind: 'editor.change_selections', editor_id: operation.editor_id, window_id: window.id, payload: json2.encode(EditorSelectionInput{ range: AnchorRange{ start: operation.anchor, end: operation.anchor } }) })
		} else {
			mut offset_y := f64(0)
			if buffer_id := operation.scroll_to_buffer {
				if !operation.snapshot_singleton {
					if editor := cx.editor(operation.editor_id) {
						if !editor.is_buffer_folded(buffer_id) {
							offset_y = -editor.file_header_size
						}
					}
				}
			}
			cx.emit(HostEffect{ kind: 'editor.set_scroll_anchor', editor_id: operation.editor_id, window_id: window.id, payload: json2.encode(EditorScrollInput{ anchor: operation.anchor, offset_y: offset_y }) })
		}
		if operation.change_focus {
			if editor := cx.editor(operation.editor_id) {
				cx.focus(editor.focus_handle, mut window)
			}
		} else {
			cx.focus(panel.focus_handle, mut window)
		}
	}
	if operation.after_action.len > 0 {
		cx.emit(HostEffect{ kind: operation.after_action.clone(), editor_id: operation.editor_id, window_id: window.id, payload: operation.after_action_payload.clone() })
	}
}

pub fn (mut panel OutlinePanel) scroll_up(mut window Window, mut cx OutlineContext) {
	for _ in 0 .. panel.rendered_entries_len / 2 {
		// Native dispatch preserves propagation through a focused filter editor.
		cx.emit(HostEffect{ kind: 'window.dispatch_action', window_id: window.id, message: 'SelectPrevious' })
	}
}

pub fn (mut panel OutlinePanel) scroll_down(mut window Window, mut cx OutlineContext) {
	for _ in 0 .. panel.rendered_entries_len / 2 {
		cx.emit(HostEffect{ kind: 'window.dispatch_action', window_id: window.id, message: 'SelectNext' })
	}
}

fn (panel &OutlinePanel) selected_index(reverse bool) ?int {
	selected := panel.selected_entry()?
	if reverse {
		for i := panel.cached_entries.len - 1; i >= 0; i-- {
			if panel.cached_entries[i].entry.equals(&selected) { return i }
		}
	} else {
		for i, cached in panel.cached_entries { if cached.entry.equals(&selected) { return i } }
	}
	return none
}

fn (mut panel OutlinePanel) scroll_selected(strategy string, strict bool, mut cx OutlineContext) {
	index := panel.selected_index(false) or { return }
	panel.scroll_handle.requested_index = index
	panel.scroll_handle.strategy = strategy.clone()
	panel.scroll_handle.strict = strict
	cx.emit(HostEffect{
		kind:    if strict {
			'list.scroll_to_item_strict'
		} else {
			'list.scroll_to_item'
		}
		id:      panel.scroll_handle.id
		number:  f64(index)
		message: strategy
	})
	cx.notify()
}

pub fn (mut panel OutlinePanel) scroll_cursor_center(mut _window Window, mut cx OutlineContext) {
	panel.scroll_selected('center', true, mut cx)
}

pub fn (mut panel OutlinePanel) scroll_cursor_top(mut _window Window, mut cx OutlineContext) {
	panel.scroll_selected('top', true, mut cx)
}

pub fn (mut panel OutlinePanel) scroll_cursor_bottom(mut _window Window, mut cx OutlineContext) {
	panel.scroll_selected('bottom', true, mut cx)
}

pub fn (mut panel OutlinePanel) autoscroll(mut cx OutlineContext) {
	panel.scroll_selected('center', false, mut cx)
}

pub fn (mut panel OutlinePanel) select_next(mut window Window, mut cx OutlineContext) {
	mut selected := false
	if index := panel.selected_index(false) {
		if index + 1 < panel.cached_entries.len {
			entry := (&panel).cached_entries[index + 1].entry.clone()
			panel.select_entry(entry, true, mut window, mut cx)
			selected = true
		}
	}
	if !selected { panel.select_first(mut window, mut cx) }
	if entry := panel.selected_entry() {
		panel.scroll_editor_to_entry(&entry, true, false, mut window, mut cx)
	}
}

pub fn (mut panel OutlinePanel) select_previous(mut window Window, mut cx OutlineContext) {
	mut selected := false
	if index := panel.selected_index(true) {
		if index > 0 {
			entry := (&panel).cached_entries[index - 1].entry.clone()
			panel.select_entry(entry, true, mut window, mut cx)
			selected = true
		}
	}
	if !selected { panel.select_last(mut window, mut cx) }
	if entry := panel.selected_entry() {
		panel.scroll_editor_to_entry(&entry, true, false, mut window, mut cx)
	}
}

pub fn (mut panel OutlinePanel) select_first(mut window Window, mut cx OutlineContext) {
	if panel.cached_entries.len == 0 { return }
	entry := (&panel).cached_entries[0].entry.clone()
	panel.select_entry(entry, true, mut window, mut cx)
}

pub fn (mut panel OutlinePanel) select_last(mut window Window, mut cx OutlineContext) {
	if panel.cached_entries.len == 0 { return }
	entry := (&panel).cached_entries.last().entry.clone()
	panel.select_entry(entry, true, mut window, mut cx)
}

pub fn (mut panel OutlinePanel) select_parent(mut window Window, mut cx OutlineContext) {
	selected := panel.selected_entry() or {
		panel.select_first(mut window, mut cx)
		return
	}
	index := panel.selected_index(true) or {
		panel.select_first(mut window, mut cx)
		return
	}
	for i := index - 1; i >= 0; i-- {
		candidate := (&panel).cached_entries[i].entry.clone()
		if panel.is_selected_parent(&selected, &candidate, &cx) {
			panel.select_entry(candidate, true, mut window, mut cx)
			return
		}
	}
	panel.select_first(mut window, mut cx)
}

fn (panel &OutlinePanel) is_selected_parent(selected &PanelEntry, candidate &PanelEntry, cx &OutlineContext) bool {
	match selected.kind {
		.fs {
			if selected.fs.kind == .external_file { return false }
			path := if selected.fs.kind == .file {
				selected.fs.file.entry.path.clone()
			} else {
				selected.fs.directory.entry.path.clone()
			}
			worktree_id := if selected.fs.kind == .file {
				selected.fs.file.worktree_id
			} else {
				selected.fs.directory.worktree_id
			}
			parent := contents_parent(path) or { return false }
			return is_parent_row(candidate, worktree_id, parent)
		}
		.folded_dirs {
			if selected.folded.entries.len == 0 { return false }
			parent := contents_parent(selected.folded.entries[0].path) or { return false }
			return is_parent_row(candidate, selected.folded.worktree_id, parent)
		}
		.outline {
			if selected.outline.kind == .excerpt {
				excerpt := selected.outline.excerpt
				if candidate.kind != .fs { return false }
				return match candidate.fs.kind {
					.file {
						candidate.fs.file.buffer_id == excerpt.context.start.buffer_id && excerpt in candidate.fs.file.excerpts
					}
					.external_file {
						candidate.fs.external_file.buffer_id == excerpt.context.start.buffer_id && excerpt in candidate.fs.external_file.excerpts
					}
					.directory { false }
				}
			}
			if candidate.kind != .outline || candidate.outline.kind != .excerpt { return false }
			outline := &selected.outline.outline
			excerpt := candidate.outline.excerpt
			if outline.range.start.buffer_id != excerpt.context.start.buffer_id { return false }
			snapshot := panel.buffer_snapshot_for_id(outline.range.start.buffer_id, cx) or { return false }
			return (excerpt.contains(outline.range.start, &snapshot) or { false }) || (excerpt.contains(outline.range.end, &snapshot) or { false })
		}
		.search { return candidate.kind != .search }
	}
}

pub fn (mut panel OutlinePanel) focus_in(mut window Window, mut cx OutlineContext) {
	if !window.contains_focus(panel.focus_handle) {
		cx.emit(HostEffect{ kind: 'outline_panel.focus' })
	}
}
