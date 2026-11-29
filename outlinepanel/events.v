// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

pub enum OutlineEditorEventKind {
	other
	selections_changed
	buffers_removed
	buffer_ranges_updated
	buffers_edited
	buffer_fold_toggled
	reparsed
	outline_symbols_changed
	title_changed
}

pub struct OutlineEditorEvent implements IClone {
pub mut:
	kind       OutlineEditorEventKind
	local      bool
	buffer_id  u64
	buffer_ids []u64
}

pub fn subscribe_for_editor_events(editor_id u64, mut window Window, mut cx OutlineContext) u64 {
	return cx.emit(HostEffect{ kind: 'subscribe.editor_events', editor_id: editor_id, window_id: window.id })
}

pub fn (mut panel OutlinePanel) on_filter_buffer_edited(mut window Window, mut cx OutlineContext) {
	panel.update_cached_entries(u64(update_debounce), mut window, mut cx)
}

pub fn (mut panel OutlinePanel) on_workspace_active_item_changed(mut window Window, mut cx OutlineContext) {
	if active := workspace_active_editor(&cx.workspace, &cx) {
		if panel.should_replace_active_item(active.item_id) {
			panel.replace_active_editor(active.item_id, active.editor_id, mut window, mut cx)
		}
	} else {
		panel.clear_previous(mut window, mut cx)
		cx.notify()
	}
}

pub fn (mut panel OutlinePanel) on_file_icons_changed(mut cx OutlineContext) {
	cx.invalidate_ui_icons()
	cx.notify()
}

pub fn (mut panel OutlinePanel) on_global_theme_changed(mut window Window, mut cx OutlineContext) {
	cx.invalidate_ui_icons()
	panel.invalidate_outlines(panel.buffers.keys(), mut cx)
	panel.update_contents(u64(update_debounce), mut window, mut cx)
}

fn (mut panel OutlinePanel) invalidate_settings_outlines(mut cx OutlineContext) {
	panel.cancel_outline_fetches(mut cx)
	for buffer_id in panel.buffers.keys() {
		mut buffer := panel.buffer_outlines(buffer_id) or { continue }
		buffer.invalidate_outlines()
		panel.buffers[buffer_id] = buffer.clone()
	}
	if selected := panel.selected_entry() {
		if selected.kind == .outline { panel.selection.invalidate() }
	}
}

pub fn (mut panel OutlinePanel) on_settings_changed(mut window Window, mut cx OutlineContext) {
	new_settings := cx.settings.clone()
	new_theme := cx.theme_settings_key.clone()
	auto_fold_dirs_changed := panel.observed_settings.auto_fold_dirs != new_settings.auto_fold_dirs
	mut outlines_invalidated := false
	if panel.observed_theme_key != new_theme {
		panel.observed_settings = new_settings.clone()
		panel.observed_theme_key = new_theme.clone()
		panel.invalidate_settings_outlines(mut cx)
		outlines_invalidated = true
		panel.update_contents(u64(update_debounce), mut window, mut cx)
	} else if panel.observed_settings != new_settings {
		old_expansion_depth := panel.observed_settings.expand_outlines_with_depth
		old_hide_symbols := panel.observed_settings.multi_buffer_hide_symbols
		panel.observed_settings = new_settings.clone()
		mut update_cached := false
		if old_hide_symbols != new_settings.multi_buffer_hide_symbols {
			panel.hide_symbols_override = none
			panel.update_non_fs_items(mut window, mut cx)
			panel.remap_selection_for_hidden_symbols(mut window, mut cx)
			update_cached = true
		}
		if old_expansion_depth != new_settings.expand_outlines_with_depth {
			old_collapsed_keys := panel.collapsed_entries.keys().sorted()
			for key in panel.collapsed_entries.keys() {
				if entry := (&panel).collapsed_entries[key] {
					if entry.kind == .outline { panel.collapsed_entries.delete(key) }
				}
			}
			new_depth := new_settings.expand_outlines_with_depth
			panel.pending_default_expansion_depth = new_depth
			panel.default_depth_applied_buffers.clear()
			for buffer_id in panel.buffers.keys() {
				buffer := panel.buffer_outlines(buffer_id) or { continue }
				if buffer.outlines.kind != .outlines { continue }
				if buffer.outlines.items.len > 0 {
					panel.default_depth_applied_buffers[buffer_id] = true
				}
				children := if existing := (&panel).outline_children_cache[buffer_id] {
					existing.clone()
				} else {
					map[string]bool{}
				}
				for outline in buffer.outlines.items {
					if (children[outline_child_key(outline.range, outline.depth)] or { false }) && (new_depth == 0 || outline.depth >= new_depth) {
						panel.insert_collapsed(CollapsedEntry{ kind: .outline, range: outline.range })
					}
				}
			}
			if old_collapsed_keys != panel.collapsed_entries.keys().sorted() {
				update_cached = true
			}
		}
		if update_cached {
			panel.update_cached_entries(u64(update_debounce), mut window, mut cx)
		} else {
			cx.notify()
		}
	}
	if auto_fold_dirs_changed {
		if editor_id := panel.active_editor() {
			panel.update_fs_entries(editor_id, u64(update_debounce), mut window, mut cx)
		}
	}
	if !outlines_invalidated {
		mut new_document_symbols := map[u64]string{}
		for buffer_id in panel.buffers.keys() {
			// Entries are the resolved native LanguageSettings of project-owned
			// buffers; a buffer absent from the project is absent from this map.
			if symbols := (&cx).document_symbols_by_buffer[buffer_id] {
				new_document_symbols[buffer_id] = symbols.clone()
			}
		}
		if new_document_symbols != panel.observed_document_symbols {
			panel.observed_document_symbols = new_document_symbols.clone()
			panel.invalidate_settings_outlines(mut cx)
			panel.update_contents(u64(update_debounce), mut window, mut cx)
		}
	}
}

pub fn (mut panel OutlinePanel) on_editor_event(editor_id u64, event OutlineEditorEvent, mut window Window, mut cx OutlineContext) {
	if !panel.active { return }
	match event.kind {
		.selections_changed {
			if event.local { panel.reveal_entry_for_selection(editor_id, mut window, mut cx) }
		}
		.buffers_removed {
			for buffer_id in event.buffer_ids {
				panel.buffers.delete(buffer_id)
				if task := panel.contents.outline_task(buffer_id) {
					if waiting := task.waiting {
						cx.emit(HostEffect{ kind: 'task.cancel', id: waiting, panel_id: panel.id })
					}
				}
				panel.contents.outline_tasks.delete(buffer_id)
				panel.outline_fetch_tasks.delete(buffer_id)
			}
			panel.prune_outline_batches()
			panel.update_fs_entries(editor_id, u64(update_debounce), mut window, mut cx)
		}
		.buffer_ranges_updated {
			panel.new_entries_for_fs_update[event.buffer_id] = true
			panel.invalidate_outlines([event.buffer_id], mut cx)
			panel.update_fs_entries(editor_id, u64(update_debounce), mut window, mut cx)
		}
		.buffers_edited {
			panel.invalidate_outlines(event.buffer_ids, mut cx)
			panel.update_contents(u64(update_debounce), mut window, mut cx)
		}
		.buffer_fold_toggled {
			panel.invalidate_outlines(event.buffer_ids.clone(), mut cx)
			editor := cx.editor(editor_id) or { return }
			mut latest_unfolded := ?u64(none)
			mut latest_folded := ?u64(none)
			mut ignore_selections_change := false
			for buffer_id in event.buffer_ids {
				if buffer_id !in panel.buffers { continue }
				if buffer_id in panel.preserve_selection_on_buffer_fold_toggles {
					ignore_selections_change = true
					panel.preserve_selection_on_buffer_fold_toggles.delete(buffer_id)
				}
				if editor.is_buffer_folded(buffer_id) {
					latest_folded = buffer_id
				} else {
					latest_unfolded = buffer_id
					panel.new_entries_for_fs_update[buffer_id] = true
				}
			}
			if !ignore_selections_change {
				target := if id := latest_unfolded { ?u64(id) } else { latest_folded }
				if target_id := target {
					mut selected := ?FsEntry(none)
					for entry in (&panel).fs_entries {
						if id := entry.buffer_id() {
							if id == target_id {
								selected = entry.clone()
								break
							}
						}
					}
					if entry := selected {
						panel.select_entry(PanelEntry{ kind: .fs, fs: entry.clone() }, true, mut window, mut cx)
					}
				}
			}
			panel.update_fs_entries(editor_id, u64(update_debounce), mut window, mut cx)
		}
		.reparsed {
			panel.invalidate_outlines([event.buffer_id], mut cx)
			panel.update_contents(u64(update_debounce), mut window, mut cx)
		}
		.outline_symbols_changed {
			ready := if id := panel.lsp_outline_refresh_task {
				if task := panel.root_operation(id) { task.complete } else { true }
			} else {
				true
			}
			if ready {
				panel.lsp_outline_refresh_task = panel.start_root_timer('lsp_refresh', editor_id, u64(update_debounce), mut cx)
			}
		}
		.title_changed {
			panel.update_fs_entries(editor_id, u64(update_debounce), mut window, mut cx)
		}
		.other {}
	}
}

pub fn (mut panel OutlinePanel) finish_lsp_refresh(mut window Window, mut cx OutlineContext) {
	panel.lsp_outline_refresh_task = none
	editor_id := panel.active_editor() or { return }
	editor := cx.editor(editor_id) or { return }
	mut invalidated := false
	for buffer_id in panel.buffers.keys() {
		if editor.buffer.buffer_for_id(buffer_id) == none || !(cx.lsp_symbols_enabled[buffer_id] or { false }) {
			continue
		}
		mut buffer := panel.buffer_outlines(buffer_id) or { continue }
		buffer.invalidate_outlines()
		panel.buffers[buffer_id] = buffer.clone()
		invalidated = true
	}
	if invalidated { panel.fetch_outdated_outlines(none, mut window, mut cx) }
}
