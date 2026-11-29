// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2

pub fn (mut panel OutlinePanel) advance_contents(mut window Window, mut cx OutlineContext) {
	panel.advance_fs_entries(mut window, mut cx)
	panel.advance_outline_fetches(mut window, mut cx)
	panel.advance_cached_entries(mut window, mut cx)
}

pub fn (mut panel OutlinePanel) cancel_outline_fetches(mut cx OutlineContext) {
	for id in panel.contents.outline_tasks.keys() {
		if op := panel.contents.outline_task(id) {
			if waiting := op.waiting {
				cx.emit(HostEffect{ kind: 'task.cancel', id: waiting, panel_id: panel.id })
			}
		}
	}
	panel.contents.outline_tasks.clear()
	panel.contents.fetch_batches.clear()
	panel.outline_fetch_tasks.clear()
}

pub fn (mut panel OutlinePanel) cancel_contents(mut cx OutlineContext) {
	if op := panel.contents.fs_task() {
		if waiting := op.waiting {
			cx.emit(HostEffect{ kind: 'task.cancel', id: waiting, panel_id: panel.id })
		}
	}
	if op := panel.contents.cached_task() {
		if waiting := op.waiting {
			cx.emit(HostEffect{ kind: 'task.cancel', id: waiting, panel_id: panel.id })
		}
	}
	for id in panel.contents.generations.keys() {
		if op := panel.contents.generation(id) {
			if waiting := op.waiting {
				cx.emit(HostEffect{ kind: 'task.cancel', id: waiting, panel_id: panel.id })
			}
		}
	}
	panel.cancel_outline_fetches(mut cx)
	panel.contents.fs_update = none
	panel.contents.cached_update = none
	panel.contents.generations.clear()
	panel.fs_entries_update_task = none
	panel.fs_entries_update_pending = false
	panel.cached_entries_update_task = none
	panel.cached_entries_update_pending = none
}

pub fn (mut panel OutlinePanel) replace_active_editor(new_item u64, new_editor u64, mut window Window, mut cx OutlineContext) {
	panel.clear_previous(mut window, mut cx)
	// Apply the configured expansion depth after the native outlines arrive.
	panel.pending_default_expansion_depth = cx.settings.expand_outlines_with_depth
	buffer_subscription := cx.emit(HostEffect{ kind: 'subscribe.buffer_search', panel_id: panel.id, editor_id: new_editor, window_id: window.id })
	editor_subscription := subscribe_for_editor_events(new_editor, mut window, mut cx)
	panel.active_item_state = ActiveItem{ item_id: new_item, editor_id: new_editor, buffer_search_subscription: buffer_subscription, editor_subscription: editor_subscription }
	if editor := cx.editor(new_editor) {
		for excerpt in editor.buffer.excerpts {
			panel.new_entries_for_fs_update[excerpt.context.start.buffer_id] = true
		}
	}
	panel.selection.invalidate()
	panel.update_fs_entries(new_editor, none, mut window, mut cx)
}

pub fn (mut panel OutlinePanel) clear_previous(mut window Window, mut cx OutlineContext) {
	panel.cancel_contents(mut cx)
	panel.cancel_pending_navigation(mut cx)
	panel.cancel_root_task(panel.lsp_outline_refresh_task, mut cx)
	panel.lsp_outline_refresh_task = none
	panel.cancel_root_task(panel.reveal_selection_task, mut cx)
	panel.reveal_selection_task = none
	cx.emit(HostEffect{ kind: 'editor.clear', editor_id: panel.filter_editor, panel_id: panel.id, window_id: window.id })
	// Clear the supplied editor snapshot as the acknowledged local entity edit.
	// The host executes the corresponding native effect against the real editor.
	if original := cx.editor(panel.filter_editor) {
		mut filter := original.clone()
		filter.buffer.text = ''
		cx.editors[panel.filter_editor] = filter.clone()
	}
	panel.collapsed_entries.clear()
	panel.unfolded_dirs.clear()
	if active := panel.active_state() {
		cx.emit(HostEffect{ kind: 'subscription.cancel', id: active.buffer_search_subscription })
		cx.emit(HostEffect{ kind: 'subscription.cancel', id: active.editor_subscription })
	}
	panel.active_item_state = none
	panel.fs_entries.clear()
	panel.fs_children_count.clear()
	panel.buffers.clear()
	panel.cached_entries.clear()
	panel.selection = SelectedEntry{}
	panel.pinned = false
	panel.cancel_search_state(mut cx)
	panel.mode = ItemsDisplayMode{}
	panel.pending_default_expansion_depth = none
	panel.default_depth_applied_buffers.clear()
}

pub fn (panel &OutlinePanel) is_singleton_active(cx &OutlineContext) bool {
	id := panel.active_editor() or { return false }
	editor := cx.editor(id) or { return false }
	return editor.buffer.singleton
}

pub fn (panel &OutlinePanel) multi_buffer_active(cx &OutlineContext) bool {
	id := panel.active_editor() or { return false }
	editor := cx.editor(id) or { return false }
	return !editor.buffer.singleton
}

pub fn (panel &OutlinePanel) hide_symbols_active(cx &OutlineContext) bool {
	return panel.hide_symbols_override or { cx.settings.multi_buffer_hide_symbols }
}

pub fn (mut panel OutlinePanel) remap_selection_for_hidden_symbols(mut window Window, mut cx OutlineContext) {
	if !panel.multi_buffer_active(&cx) || !panel.hide_symbols_active(&cx) { return }
	selected := panel.selected_entry() or { return }
	mut buffer_id := ?u64(none)
	if selected.kind == .outline {
		buffer_id = selected.outline.buffer_id()
	} else if selected.kind == .search {
		if editor_id := panel.active_editor() {
			if editor := cx.editor(editor_id) {
				if anchor := editor.buffer.anchor_to_buffer_anchor(selected.search.match_range.start) {
					buffer_id = anchor.buffer_id
				}
			}
		}
	}
	id := buffer_id or { return }
	for entry in panel.fs_entries.clone() {
		if candidate := entry.buffer_id() {
			if candidate == id {
				panel.select_entry(PanelEntry{ kind: .fs, fs: entry.clone() }, false, mut window, mut cx)
				return
			}
		}
	}
}

pub fn (mut panel OutlinePanel) invalidate_outlines(ids []u64, mut cx OutlineContext) {
	if selected := panel.selected_entry() {
		if selected.kind == .outline && selected.outline.buffer_id() in ids {
			panel.selection.invalidate()
		}
	}
	for id in ids {
		if task := panel.contents.outline_task(id) {
			if waiting := task.waiting {
				cx.emit(HostEffect{ kind: 'task.cancel', id: waiting, panel_id: panel.id })
			}
		}
		panel.contents.outline_tasks.delete(id)
		panel.outline_fetch_tasks.delete(id)
		if original := panel.buffer_outlines(id) {
			mut buffer := original.clone()
			buffer.invalidate_outlines()
			panel.buffers[id] = buffer.clone()
		}
	}
	panel.prune_outline_batches()
}

pub fn (panel &OutlinePanel) buffers_to_fetch(cx &OutlineContext) map[u64]bool {
	// Keep this gate here: filesystem completion waits for this set to become
	// empty before refreshing rows when multi-buffer symbols are hidden.
	if panel.multi_buffer_active(cx) && panel.hide_symbols_active(cx) { return map[u64]bool{} }
	mut result := map[u64]bool{}
	for entry in panel.fs_entries {
		if id := entry.buffer_id() {
			if buffer := panel.buffer_outlines(id) {
				if buffer.should_fetch_outlines() { result[id] = true }
			}
		}
	}
	return result
}

pub fn (mut panel OutlinePanel) fetch_outdated_outlines(debounce ?u64, mut window Window, mut cx OutlineContext) {
	buffers := panel.buffers_to_fetch(&cx)
	if buffers.len == 0 { return }
	batch_id := cx.allocate_id()
	panel.contents.fetch_batches[batch_id] = true
	for buffer_id in buffers.keys() {
		if buffer_id in panel.contents.outline_tasks { continue }
		mut op := OutlineFetchOperation{ id: cx.allocate_id(), buffer_id: buffer_id, batch_id: batch_id, phase: 'start' }
		if delay := debounce {
			op.phase = 'timer'
			op.waiting = cx.request(HostRequest{ kind: 'timer', panel_id: panel.id, window_id: window.id, number: f64(delay) })
		}
		panel.contents.outline_tasks[buffer_id] = op.clone()
		panel.outline_fetch_tasks[buffer_id] = op.id
	}
	panel.prune_outline_batches()
}

fn (mut panel OutlinePanel) prune_outline_batches() {
	mut batches := map[u64]bool{}
	for buffer_id in panel.contents.outline_tasks.keys() {
		if task := panel.contents.outline_task(buffer_id) { batches[task.batch_id] = true }
	}
	for id in panel.contents.fetch_batches.keys() {
		if id !in batches { panel.contents.fetch_batches.delete(id) }
	}
}

fn (mut panel OutlinePanel) advance_outline_fetches(mut window Window, mut cx OutlineContext) {
	for buffer_id in panel.contents.outline_tasks.keys() {
		mut op := panel.contents.outline_task(buffer_id) or { continue }
		if op.phase == 'timer' {
			waiting := op.waiting or { continue }
			reply := cx.take_reply(waiting) or { continue }
			if reply.cancelled || reply.failure != none {
				panel.contents.outline_tasks.delete(buffer_id)
				panel.outline_fetch_tasks.delete(buffer_id)
				continue
			}
			op.phase = 'start'
			op.waiting = none
		}
		if op.phase == 'start' {
			editor_id := panel.active_editor() or {
				panel.contents.outline_tasks.delete(buffer_id)
				panel.outline_fetch_tasks.delete(buffer_id)
				continue
			}
			op.waiting = cx.request(HostRequest{ kind: 'editor.buffer_outline_items', panel_id: panel.id, editor_id: editor_id, buffer_id: buffer_id, window_id: window.id })
			op.phase = 'outlines'
			panel.contents.outline_tasks[buffer_id] = op.clone()
			continue
		}
		waiting := op.waiting or { continue }
		reply := cx.take_reply(waiting) or { continue }
		panel.contents.outline_tasks.delete(buffer_id)
		panel.outline_fetch_tasks.delete(buffer_id)
		if reply.cancelled { continue }
		if failure := reply.failure {
			cx.emit(HostEffect{ kind: 'log.error', panel_id: panel.id, message: failure })
			continue
		}
		fetched := json2.decode[NativeOutlineResult](reply.payload) or {
			cx.emit(HostEffect{ kind: 'log.error', panel_id: panel.id, message: err.msg() })
			continue
		}
		mut default_depth := ?int(none)
		if depth := panel.pending_default_expansion_depth {
			if fetched.items.len > 0 && buffer_id !in panel.default_depth_applied_buffers {
				panel.default_depth_applied_buffers[buffer_id] = true
				default_depth = depth
			}
		}
		mut entries_changed := false
		if original := panel.buffer_outlines(buffer_id) {
			mut buffer := original.clone()
			entries_changed = default_depth != none || buffer.outlines.kind == .not_fetched || buffer.outlines.items != fetched.items
			buffer.outlines = OutlineState{ kind: .outlines, items: fetched.items.clone() }
			panel.buffers[buffer_id] = buffer.clone()
			if depth := default_depth {
				mut with_children := map[string]bool{}
				if fetched.items.len > 1 {
					for index in 0 .. fetched.items.len - 1 {
						current := fetched.items[index].clone()
						if fetched.items[index + 1].depth > current.depth {
							with_children[outline_child_key(current.range, current.depth)] = true
						}
					}
				}
				for outline in fetched.items {
					if (depth == 0 || outline.depth >= depth) && with_children[outline_child_key(outline.range, outline.depth)] {
						collapsed := CollapsedEntry{ kind: .outline, range: outline.range }
						panel.collapsed_entries[collapsed.key()] = collapsed.clone()
					}
				}
			}
		}
		mut selected_invalidated := false
		if panel.selection.kind == .invalidated {
			if selected := (&panel).selection.entry {
				selected_invalidated = selected.kind == .outline && selected.outline.buffer_id() == buffer_id
			}
		}
		if entries_changed || selected_invalidated {
			first := panel.contents.fetch_batches[op.batch_id]
			panel.contents.fetch_batches[op.batch_id] = false
			if selected := panel.selected_entry() {
				if selected.kind == .outline && selected.outline.buffer_id() == buffer_id {
					panel.selection.invalidate()
				}
			}
			panel.update_cached_entries(if first { ?u64(none) } else { ?u64(50) }, mut window, mut cx)
		}
	}
	panel.prune_outline_batches()
}

pub fn (mut panel OutlinePanel) update_contents(debounce ?u64, mut window Window, mut cx OutlineContext) {
	if !panel.active { return }
	panel.cached_entries_update_pending = .contents
	panel.update_cached_entries(debounce, mut window, mut cx)
}

pub fn (mut panel OutlinePanel) update_cached_entries(debounce ?u64, mut window Window, mut cx OutlineContext) {
	if !panel.active { return }
	if panel.cached_entries_update_pending == none {
		panel.cached_entries_update_pending = .entries
	}
	if panel.contents.cached_task() != none { return }
	mut op := CachedUpdateOperation{ id: cx.allocate_id(), debounce: debounce, phase: 'prepare' }
	if delay := debounce {
		op.phase = 'timer'
		op.waiting = cx.request(HostRequest{ kind: 'timer', panel_id: panel.id, window_id: window.id, number: f64(delay) })
	}
	panel.cached_entries_update_task = op.id
	panel.contents.cached_update = op.clone()
}

fn (mut panel OutlinePanel) advance_cached_entries(mut window Window, mut cx OutlineContext) {
	mut op := panel.contents.cached_task() or { return }
	if op.phase == 'timer' {
		waiting := op.waiting or { return }
		reply := cx.take_reply(waiting) or { return }
		if reply.cancelled || reply.failure != none {
			panel.contents.cached_update = none
			panel.cached_entries_update_task = none
			return
		}
		op.waiting = none
		op.phase = 'prepare'
	}
	if op.phase == 'prepare' {
		pending := panel.cached_entries_update_pending
		panel.cached_entries_update_pending = none
		if pending == ?CachedEntriesUpdate(.contents) {
			panel.update_non_fs_items(mut window, mut cx)
		}
		is_singleton := panel.is_singleton_active(&cx)
		query := panel.query(&cx)
		generated := panel.generate_cached_entries(is_singleton, query, mut window, mut cx) or {
			panel.contents.cached_update = none
			panel.cached_entries_update_task = none
			cx.emit(HostEffect{ kind: 'log.error', panel_id: panel.id, message: err.msg() })
			return
		}
		op.generation_id = generated.request_id
		op.phase = 'generation'
		panel.contents.cached_update = op.clone()
	}
	result := panel.finish_generated_entries(op.generation_id, mut cx) or {
		panel.contents.cached_update = none
		panel.cached_entries_update_task = none
		cx.emit(HostEffect{ kind: 'log.error', panel_id: panel.id, message: err.msg() })
		return
	}
	generated := result.value or { return }
	panel.contents.generations.delete(op.generation_id)
	panel.cached_entries = generated.entries.clone()
	panel.max_width_item_index = generated.max_width_item_index
	if panel.selection.kind == .valid {
		if selected := panel.selected_entry() {
			if current := panel.cached_entry_for_selection(&selected) {
				panel.selection = SelectedEntry{ kind: .valid, entry: current.entry.entry.clone(), index: current.index }
			}
		}
	}
	if panel.selection.kind in [.invalidated, .none] {
		if editor := panel.active_editor() {
			if selected := panel.location_for_editor_selection(editor, mut window, mut cx) {
				mut awaiting_outlines := false
				if selected.kind == .outline {
					if buffer := panel.buffer_outlines(selected.outline.buffer_id()) {
						awaiting_outlines = buffer.should_fetch_outlines()
					}
				}
				panel.select_entry(selected, false, mut window, mut cx)
				if awaiting_outlines { panel.selection.invalidate() }
			}
		}
	}
	cx.notify()
	if panel.cached_entries_update_pending == none {
		panel.contents.cached_update = none
		panel.cached_entries_update_task = none
	} else {
		op.debounce = 50
		op.phase = 'timer'
		op.waiting = cx.request(HostRequest{ kind: 'timer', panel_id: panel.id, window_id: window.id, number: 50 })
		panel.contents.cached_update = op.clone()
	}
}
