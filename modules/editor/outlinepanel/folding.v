// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

pub fn (mut panel OutlinePanel) unfold_directory(mut window Window, mut cx OutlineContext) {
	selected := panel.selected_entry() or { return }
	if selected.kind != .folded_dirs { return }
	id := selected.folded.worktree_id
	mut paths := if previous := (&panel).unfolded_dirs[id] { previous.clone() } else { []string{} }
	for entry in selected.folded.entries { if entry.path !in paths { paths << entry.path.clone() } }
	paths.sort()
	panel.unfolded_dirs[id] = paths
	panel.update_cached_entries(none, mut window, mut cx)
}

pub fn (mut panel OutlinePanel) fold_directory(mut window Window, mut cx OutlineContext) {
	selected := panel.selected_entry() or { return }
	mut id := u64(0)
	mut path := ''
	if selected.kind == .fs && selected.fs.kind == .directory {
		id = selected.fs.directory.worktree_id
		path = selected.fs.directory.entry.path.clone()
	} else if selected.kind == .folded_dirs && selected.folded.entries.len > 0 {
		id = selected.folded.worktree_id
		path = selected.folded.entries.last().path.clone()
	} else {
		return
	}
	cx.worktree(id) or { return }
	previous := (&panel).unfolded_dirs[id] or { return }
	panel.unfolded_dirs[id] = previous.filter(it != path)
	panel.update_cached_entries(none, mut window, mut cx)
}

pub fn (panel &OutlinePanel) is_unfoldable(entry &PanelEntry) bool {
	return entry.kind == .folded_dirs
}

pub fn (panel &OutlinePanel) is_foldable(entry &PanelEntry) bool {
	if entry.kind != .fs || entry.fs.kind != .directory { return false }
	directory := &entry.fs.directory
	paths := panel.unfolded_dirs[directory.worktree_id] or { return false }
	if directory.entry.path !in paths { return false }
	children_map := (panel.fs_children_count[directory.worktree_id] or { return false }).clone()
	children := children_map[directory.entry.path] or { FsChildren{} }
	return children.may_be_fold_part() && children.dirs > 0
}

fn collapse_target(entry &PanelEntry, folded_first bool) ?CollapsedEntry {
	return match entry.kind {
		.fs {
			match entry.fs.kind {
				.directory {
					CollapsedEntry{ kind: .dir, worktree_id: entry.fs.directory.worktree_id, path: entry.fs.directory.entry.path.clone() }
				}
				.file {
					CollapsedEntry{ kind: .file, worktree_id: entry.fs.file.worktree_id, buffer_id: entry.fs.file.buffer_id }
				}
				.external_file {
					CollapsedEntry{ kind: .external_file, buffer_id: entry.fs.external_file.buffer_id }
				}
			}
		}
		.folded_dirs {
			if entry.folded.entries.len == 0 { return none }
			dir := if folded_first {
				&entry.folded.entries[0]
			} else {
				&entry.folded.entries[entry.folded.entries.len - 1]
			}
			CollapsedEntry{ kind: .dir, worktree_id: entry.folded.worktree_id, path: dir.path.clone() }
		}
		.outline {
			if entry.outline.kind == .excerpt {
				CollapsedEntry{ kind: .excerpt, excerpt: entry.outline.excerpt }
			} else {
				CollapsedEntry{ kind: .outline, range: entry.outline.outline.range }
			}
		}
		.search { return none }
	}
}

fn (panel &OutlinePanel) buffers_for_entry(entry &PanelEntry, folded_first bool) map[u64]bool {
	mut result := map[u64]bool{}
	match entry.kind {
		.fs {
			match entry.fs.kind {
				.directory {
					return panel.buffers_inside_directory(entry.fs.directory.worktree_id, &entry.fs.directory.entry)
				}
				.file { result[entry.fs.file.buffer_id] = true }
				.external_file { result[entry.fs.external_file.buffer_id] = true }
			}
		}
		.folded_dirs {
			if entry.folded.entries.len > 0 {
				dir := if folded_first {
					&entry.folded.entries[0]
				} else {
					&entry.folded.entries[entry.folded.entries.len - 1]
				}
				return panel.buffers_inside_directory(entry.folded.worktree_id, dir)
			}
		}
		else {}
	}
	return result
}

fn filter_fold_candidates(buffers &map[u64]bool, editor &EditorSnapshot, fold bool) map[u64]bool {
	mut result := map[u64]bool{}
	for id in buffers.keys() {
		if editor.is_buffer_folded(id) != fold { result[id] = true }
	}
	return result
}

pub fn (mut panel OutlinePanel) expand_selected_entry(mut window Window, mut cx OutlineContext) {
	editor_id := panel.active_editor() or { return }
	editor := cx.editor(editor_id) or { return }
	selected := panel.selected_entry() or { return }
	target := collapse_target(&selected, false) or { return }
	buffers := panel.buffers_for_entry(&selected, false)
	if panel.remove_collapsed(target) {
		to_unfold := filter_fold_candidates(&buffers, &editor, false)
		panel.select_entry(selected, true, mut window, mut cx)
		if to_unfold.len == 0 {
			panel.update_cached_entries(none, mut window, mut cx)
		} else {
			panel.toggle_buffers_fold(to_unfold, false, true, mut window, mut cx)
		}
	} else {
		panel.select_next(mut window, mut cx)
	}
}

pub fn (mut panel OutlinePanel) collapse_selected_entry(mut window Window, mut cx OutlineContext) {
	editor_id := panel.active_editor() or { return }
	editor := cx.editor(editor_id) or { return }
	selected := panel.selected_entry() or { return }
	target := collapse_target(&selected, false) or {
		panel.select_parent(mut window, mut cx)
		return
	}
	if panel.insert_collapsed(target) {
		buffers := panel.buffers_for_entry(&selected, false)
		to_fold := filter_fold_candidates(&buffers, &editor, true)
		panel.select_entry(selected, true, mut window, mut cx)
		if to_fold.len == 0 {
			panel.update_cached_entries(none, mut window, mut cx)
		} else {
			panel.toggle_buffers_fold(to_fold, true, true, mut window, mut cx)
		}
	} else {
		panel.select_parent(mut window, mut cx)
	}
}

pub fn (mut panel OutlinePanel) expand_all_entries(mut window Window, mut cx OutlineContext) {
	editor_id := panel.active_editor() or { return }
	editor := cx.editor(editor_id) or { return }
	mut remove := map[string]bool{}
	mut buffers := map[u64]bool{}
	for fs_entry in panel.fs_entries {
		entry := PanelEntry{ kind: .fs, fs: fs_entry.clone() }
		if target := collapse_target(&entry, false) { remove[target.key()] = true }
		if id := fs_entry.buffer_id() { buffers[id] = true }
	}
	for id in panel.buffers.keys() {
		buffer := panel.buffer_outlines(id) or { continue }
		for outline in buffer.iter_outlines() {
			remove[CollapsedEntry{ kind: .outline, range: outline.range }.key()] = true
		}
		for excerpt in buffer.excerpts {
			remove[CollapsedEntry{ kind: .excerpt, excerpt: excerpt }.key()] = true
		}
	}
	for cached in panel.cached_entries {
		if cached.entry.kind == .folded_dirs {
			if target := collapse_target(&cached.entry, false) { remove[target.key()] = true }
		}
	}
	for key in remove.keys() { panel.collapsed_entries.delete(key) }
	to_unfold := filter_fold_candidates(&buffers, &editor, false)
	if to_unfold.len == 0 {
		panel.update_cached_entries(none, mut window, mut cx)
	} else {
		panel.toggle_buffers_fold(to_unfold, false, true, mut window, mut cx)
	}
}

pub fn (mut panel OutlinePanel) collapse_all_entries(mut window Window, mut cx OutlineContext) {
	editor_id := panel.active_editor() or { return }
	editor := cx.editor(editor_id) or { return }
	mut buffers := map[u64]bool{}
	entries := panel.cached_entries.clone()
	for cached in entries {
		if target := collapse_target(&cached.entry, false) { panel.insert_collapsed(target) }
		// Only visible file rows are folded here; directory rows add their
		// collapse key without folding every hidden descendant buffer.
		if cached.entry.kind == .fs {
			if id := cached.entry.fs.buffer_id() { buffers[id] = true }
		}
	}
	to_fold := filter_fold_candidates(&buffers, &editor, true)
	if to_fold.len == 0 {
		panel.update_cached_entries(none, mut window, mut cx)
	} else {
		panel.toggle_buffers_fold(to_fold, true, true, mut window, mut cx)
	}
}

pub fn (mut panel OutlinePanel) toggle_expanded(entry &PanelEntry, mut window Window, mut cx OutlineContext) {
	editor_id := panel.active_editor() or { return }
	editor := cx.editor(editor_id) or { return }
	// Toggle uses the FIRST folded directory, unlike expand/collapse-selected.
	target := collapse_target(entry, true) or { return }
	mut fold := false
	if !panel.remove_collapsed(target.clone()) {
		panel.insert_collapsed(target)
		fold = entry.kind in [.fs, .folded_dirs]
	}
	buffers := panel.buffers_for_entry(entry, true)
	to_toggle := filter_fold_candidates(&buffers, &editor, fold)
	panel.select_entry(entry.clone(), true, mut window, mut cx)
	if to_toggle.len == 0 {
		panel.update_cached_entries(none, mut window, mut cx)
	} else {
		panel.toggle_buffers_fold(to_toggle, fold, false, mut window, mut cx)
	}
}

pub fn (mut panel OutlinePanel) toggle_buffers_fold(buffers map[u64]bool, fold bool, scroll_to_selection bool, mut window Window, mut cx OutlineContext) ?u64 {
	editor_id := panel.active_editor()?
	id := panel.defer_root('toggle_buffers_fold', editor_id, mut window, mut cx)
	mut operation := panel.root_operation(id) or { return none }
	operation.buffers = buffers.clone()
	operation.fold = fold
	operation.scroll_to_selection = scroll_to_selection
	panel.root_operations[id] = operation.clone()
	return id
}

fn (mut panel OutlinePanel) finish_toggle_buffers_fold(operation &RootOperation, mut window Window, mut cx OutlineContext) {
	mut editor := cx.editor(operation.editor_id) or { return }
	for id in operation.buffers.keys() {
		panel.preserve_selection_on_buffer_fold_toggles[id] = true
		if operation.fold {
			editor.folded_buffers[id] = true
		} else {
			editor.folded_buffers.delete(id)
		}
		cx.emit(HostEffect{ kind: if operation.fold {
			'editor.fold_buffer'
		} else {
			'editor.unfold_buffer'
		}, editor_id: operation.editor_id, buffer_id: id })
	}
	cx.editors[operation.editor_id] = editor.clone()
	if operation.scroll_to_selection {
		if selection := panel.selected_entry() {
			panel.scroll_editor_to_entry(&selection, false, false, mut window, mut cx)
		}
	}
}
