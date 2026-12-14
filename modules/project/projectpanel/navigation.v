// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

pub fn (panel &ProjectPanel) is_unfoldable(entry &Entry, worktree &WorktreeSnapshot) bool {
	if !entry.is_dir() || entry.id in panel.state.unfolded_dir_ids { return false }
	parent := parent_path(entry.path) or { return false }
	children := worktree.child_entries(parent)
	return children.len == 1 && children[0].is_dir()
}

pub fn (panel &ProjectPanel) is_foldable(entry &Entry, worktree &WorktreeSnapshot) bool {
	if !entry.is_dir() { return false }
	children := worktree.child_entries(entry.path)
	return children.len == 1 && children[0].is_dir()
}

pub fn (mut panel ProjectPanel) select_outermost_folded_ancestor(entry_id u64) {
	if original := panel.ancestors_snapshot(entry_id) {
		mut folds := original.clone()
		folds.set_active_index(0)
		panel.state.ancestors[entry_id] = folds
	}
}

pub fn (mut panel ProjectPanel) extend_marked_entries(previous_selection SelectedEntry, selection SelectedEntry) {
	if previous_selection !in panel.marked_entries { panel.marked_entries << previous_selection }
	if selection !in panel.marked_entries { panel.marked_entries << selection }
	panel.select_outermost_folded_ancestor(selection.entry_id)
}

pub fn (mut panel ProjectPanel) select_previous(mut cx PanelContext) {
	if edit := panel.edit_snapshot() {
		if edit.processing_filename == none {
			panel.filename_selection = IndexRange{}
			cx.emit(NativeEffect{ kind: .dispatch_action, id: panel.filename_editor, message: 'editor.move_to_beginning_of_line', flag: false })
			return
		}
	}
	previous := panel.selection_snapshot() or {
		panel.select_first(mut cx)
		return
	}
	index := panel.index_for_selection(previous) or { EntryIndex{} }
	mut wi := index.worktree_index
	mut ei := index.entry_index
	if ei > 0 {
		ei--
	} else if wi > 0 {
		wi--
		ei = panel.state.visible_entries[wi].entries.len - 1
	} else {
		return
	}
	if wi >= panel.state.visible_entries.len || ei < 0 || ei >= panel.state.visible_entries[wi].entries.len {
		return
	}
	selection := SelectedEntry{panel.state.visible_entries[wi].worktree_id, panel.state.visible_entries[wi].entries[ei].id}
	panel.selection = selection
	if cx.window.modifiers.shift { panel.extend_marked_entries(previous, selection) }
	panel.autoscroll(mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) select_next(mut cx PanelContext) {
	if edit := panel.edit_snapshot() {
		if edit.processing_filename == none {
			panel.filename_selection = IndexRange{panel.filename_text.len, panel.filename_text.len}
			cx.emit(NativeEffect{ kind: .dispatch_action, id: panel.filename_editor, message: 'editor.move_to_end_of_line', flag: false })
			return
		}
	}
	previous := panel.selection_snapshot() or {
		panel.select_first(mut cx)
		return
	}
	index := panel.index_for_selection(previous) or { EntryIndex{} }
	mut wi := index.worktree_index
	mut ei := index.entry_index
	if wi < panel.state.visible_entries.len {
		if ei + 1 < panel.state.visible_entries[wi].entries.len {
			ei++
		} else {
			wi++
			ei = 0
		}
	}
	if wi >= panel.state.visible_entries.len || ei >= panel.state.visible_entries[wi].entries.len {
		return
	}
	selection := SelectedEntry{panel.state.visible_entries[wi].worktree_id, panel.state.visible_entries[wi].entries[ei].id}
	panel.selection = selection
	if cx.window.modifiers.shift { panel.extend_marked_entries(previous, selection) }
	panel.autoscroll(mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) select_first(mut cx PanelContext) {
	if panel.state.visible_entries.len == 0 || panel.state.visible_entries[0].entries.len == 0 {
		return
	}
	visible := panel.state.visible_entries[0].clone()
	selection := SelectedEntry{visible.worktree_id, visible.entries[0].id}
	panel.selection = selection
	if cx.window.modifiers.shift { panel.marked_entries << selection }
	panel.autoscroll(mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) select_last(mut cx PanelContext) {
	if panel.state.visible_entries.len == 0 { return }
	visible := panel.state.visible_entries.last().clone()
	if visible.entries.len == 0 { return }
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_id(visible.worktree_id) or { return }
	entry := tree.entry_for_id(visible.entries.last().id) or { return }
	panel.selection = SelectedEntry{tree.id, entry.id}
	panel.autoscroll(mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) select_parent(mut cx PanelContext) {
	located := panel.selected_sub_entry(&cx) or {
		panel.select_first(mut cx)
		return
	}
	parent := parent_path(located.entry.path) or { return }
	entry := located.worktree.entry_for_path(parent.clone()) or { return }
	panel.selection = SelectedEntry{located.worktree.id, entry.id}
	panel.autoscroll(mut cx)
	cx.notify(panel.id)
}

fn (mut panel ProjectPanel) select_filtered(reverse bool, directory bool, git bool, severity DiagnosticSeverityFilter, mut cx PanelContext) {
	previous := panel.selection_snapshot()
	diagnostics := panel.diagnostics.clone()
	predicate := fn [previous, directory, git, severity, diagnostics] (entry Entry, worktree_id u64) bool {
		if previous == ?SelectedEntry(SelectedEntry{worktree_id, entry.id}) { return false }
		if directory { return entry.is_dir() }
		if !entry.is_file() { return false }
		if git { return entry.git_summary.index.modified + entry.git_summary.worktree.modified > 0 }
		if actual := diagnostics[diagnostic_key(worktree_id, entry.path)] {
			return severity.matches(actual)
		}
		return false
	}
	found := if directory {
		panel.find_visible_entry(previous, reverse, predicate, &cx)
	} else {
		panel.find_entry(previous, reverse, predicate, &cx)
	}
	if selection := found {
		panel.selection = selection
		if directory {
			panel.autoscroll(mut cx)
		} else {
			panel.expand_entry(selection.worktree_id, selection.entry_id, mut cx)
			panel.update_visible_entries(selection, false, true, mut cx)
		}
		cx.notify(panel.id)
	}
}

pub fn (mut panel ProjectPanel) select_prev_diagnostic(severity DiagnosticSeverityFilter, mut cx PanelContext) {
	panel.select_filtered(true, false, false, severity, mut cx)
}

pub fn (mut panel ProjectPanel) select_next_diagnostic(severity DiagnosticSeverityFilter, mut cx PanelContext) {
	panel.select_filtered(false, false, false, severity, mut cx)
}

pub fn (mut panel ProjectPanel) select_prev_git_entry(mut cx PanelContext) {
	panel.select_filtered(true, false, true, DiagnosticSeverityFilter{}, mut cx)
}

pub fn (mut panel ProjectPanel) select_next_git_entry(mut cx PanelContext) {
	panel.select_filtered(false, false, true, DiagnosticSeverityFilter{}, mut cx)
}

pub fn (mut panel ProjectPanel) select_prev_directory(mut cx PanelContext) {
	panel.select_filtered(true, true, false, DiagnosticSeverityFilter{}, mut cx)
}

pub fn (mut panel ProjectPanel) select_next_directory(mut cx PanelContext) {
	panel.select_filtered(false, true, false, DiagnosticSeverityFilter{}, mut cx)
}

pub fn (mut panel ProjectPanel) expand_selected_entry(mut cx PanelContext) {
	located := panel.selected_entry(&cx) or { return }
	if original := panel.ancestors_snapshot(located.entry.id) {
		mut ancestors := original.clone()
		if ancestors.current_ancestor_depth > 0 {
			ancestors.current_ancestor_depth--
			panel.state.ancestors[located.entry.id] = ancestors
			cx.notify(panel.id)
			return
		}
	}
	if !located.entry.is_dir() || located.worktree.id !in panel.state.expanded_dir_ids { return }
	mut ids := panel.expanded_ids(located.worktree.id)
	if !insert_sorted(mut ids, located.entry.id) {
		panel.select_next(mut cx)
		return
	}
	panel.start_native('detached', NativeRequest{ kind: .expand_entry, worktree_id: located.worktree.id, entry_id: located.entry.id }, mut cx)
	panel.state.expanded_dir_ids[located.worktree.id] = ids
	panel.update_visible_entries(none, false, false, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) collapse_selected_entry(mut cx PanelContext) {
	located := panel.selected_entry_handle(&cx) or { return }
	panel.collapse_entry(located.entry, located.worktree, mut cx)
}

pub fn (mut panel ProjectPanel) collapse_entry(original Entry, tree WorktreeSnapshot, mut cx PanelContext) {
	if old := panel.ancestors_snapshot(original.id) {
		mut ancestors := old.clone()
		if ancestors.current_ancestor_depth + 1 < ancestors.max_ancestor_depth() {
			ancestors.current_ancestor_depth++
			panel.state.ancestors[original.id] = ancestors
			cx.notify(panel.id)
			return
		}
	}
	if tree.id !in panel.state.expanded_dir_ids { return }
	mut ids := panel.expanded_ids(tree.id)
	mut entry := original.clone()
	for {
		if entry.is_dir() && remove_sorted(mut ids, entry.id) {
			panel.state.expanded_dir_ids[tree.id] = ids
			selection := SelectedEntry{tree.id, entry.id}
			panel.selection = selection
			panel.update_visible_entries(selection, false, true, mut cx)
			cx.notify(panel.id)
			break
		}
		parent := parent_path(entry.path) or { break }
		entry = tree.entry_for_path(parent) or { break }
	}
}

pub fn (mut panel ProjectPanel) collapse_selected_entry_and_children(mut cx PanelContext) {
	located := panel.selected_entry(&cx) or { return }
	panel.collapse_all_for_entry(located.worktree.id, located.entry.id, mut cx)
	panel.update_visible_entries(SelectedEntry{located.worktree.id, located.entry.id}, false, false, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) collapse_worktree_expanded_dirs(worktree_id u64, root_id u64, cx &PanelContext) {
	project := panel.project_snapshot(cx) or { return }
	if worktree_id !in panel.state.expanded_dir_ids { return }
	mut ids := panel.expanded_ids(worktree_id)
	if project.visible_worktrees().len == 1 { ids = ids.filter(it == root_id) } else { ids.clear() }
	panel.state.expanded_dir_ids[worktree_id] = ids
}

pub fn (panel &ProjectPanel) all_worktree_roots(cx &PanelContext) []SelectedEntry {
	project := panel.project_snapshot(cx) or { return []SelectedEntry{} }
	mut roots := []SelectedEntry{}
	for tree in project.visible_worktrees() {
		if root := tree.root_entry() { roots << SelectedEntry{tree.id, root.id} }
	}
	return roots
}

pub fn (mut panel ProjectPanel) expand_worktree_roots(roots []SelectedEntry, mut cx PanelContext) {
	for root in roots {
		panel.expand_all_for_entry(root.worktree_id, root.entry_id, mut cx)
		panel.synchronously_expand_all_directories_internal(root.worktree_id, root.entry_id, &cx)
	}
	panel.update_visible_entries(none, false, false, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) collapse_worktree_roots(roots []SelectedEntry, mut cx PanelContext) {
	for root in roots {
		panel.collapse_worktree_expanded_dirs(root.worktree_id, root.entry_id, &cx)
	}
	panel.update_visible_entries(none, false, false, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) collapse_all_entries(mut cx PanelContext) {
	roots := panel.all_worktree_roots(&cx)
	panel.collapse_worktree_roots(roots, mut cx)
}

pub fn (mut panel ProjectPanel) expand_all_entries(mut cx PanelContext) {
	roots := panel.all_worktree_roots(&cx)
	panel.expand_worktree_roots(roots, mut cx)
}

pub fn (mut panel ProjectPanel) expand_all_for_entry_and_refresh(worktree_id u64, entry_id u64, mut cx PanelContext) {
	panel.expand_all_for_entry(worktree_id, entry_id, mut cx)
	panel.synchronously_expand_all_directories(worktree_id, entry_id, mut cx)
}

pub fn (mut panel ProjectPanel) expand_selected_entry_and_children(mut cx PanelContext) {
	located := panel.selected_entry(&cx) or { return }
	panel.expand_all_for_entry_and_refresh(located.worktree.id, located.entry.id, mut cx)
}

pub fn (mut panel ProjectPanel) synchronously_expand_all_directories(worktree_id u64, entry_id u64, mut cx PanelContext) {
	panel.synchronously_expand_all_directories_internal(worktree_id, entry_id, &cx)
	panel.update_visible_entries(none, false, false, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) synchronously_expand_all_directories_internal(worktree_id u64, entry_id u64, cx &PanelContext) {
	project := panel.project_snapshot(cx) or { return }
	tree := project.worktree_for_id(worktree_id) or { return }
	entry := tree.entry_for_id(entry_id) or { return }
	if worktree_id !in panel.state.expanded_dir_ids { return }
	mut ids := panel.expanded_ids(worktree_id)
	if entry.is_dir() { insert_sorted(mut ids, entry_id) }
	include_ignored_dirs := !entry.is_ignored
	mut pending := [entry_id]
	for pending.len > 0 {
		current_id := pending.pop()
		current := tree.entry_for_id(current_id) or { continue }
		for child in tree.child_entries(current.path) {
			if !child.is_dir() || (include_ignored_dirs && child.is_ignored) { continue }
			pending << child.id
			insert_sorted(mut ids, child.id)
			panel.state.unfolded_dir_ids[child.id] = true
		}
	}
	panel.state.expanded_dir_ids[worktree_id] = ids
}

pub fn (mut panel ProjectPanel) toggle_expanded(entry_id u64, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_entry(entry_id) or { return }
	if tree.id !in panel.state.expanded_dir_ids { return }
	mut ids := panel.expanded_ids(tree.id)
	if !remove_sorted(mut ids, entry_id) {
		insert_sorted(mut ids, entry_id)
		panel.start_native('detached', NativeRequest{ kind: .expand_entry, worktree_id: tree.id, entry_id: entry_id }, mut cx)
	}
	panel.state.expanded_dir_ids[tree.id] = ids
	panel.update_visible_entries(SelectedEntry{tree.id, entry_id}, false, false, mut cx)
	cx.focus(panel.focus_handle)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) toggle_expand_all(entry_id u64, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_entry(entry_id) or { return }
	if tree.id !in panel.state.expanded_dir_ids { return }
	if entry_id in panel.expanded_ids(tree.id) {
		panel.collapse_all_for_entry(tree.id, entry_id, mut cx)
	} else {
		panel.expand_all_for_entry(tree.id, entry_id, mut cx)
	}
	panel.update_visible_entries(SelectedEntry{tree.id, entry_id}, false, false, mut cx)
	cx.focus(panel.focus_handle)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) expand_all_for_entry(worktree_id u64, entry_id u64, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_id(worktree_id) or { return }
	if worktree_id !in panel.state.expanded_dir_ids { return }
	panel.start_native('detached', NativeRequest{ kind: .expand_all, worktree_id: worktree_id, entry_id: entry_id }, mut cx)
	mut ids := panel.expanded_ids(worktree_id)
	mut entry := tree.entry_for_id(entry_id) or { return }
	for {
		if entry.is_dir() { insert_sorted(mut ids, entry.id) }
		parent := parent_path(entry.path) or { break }
		entry = tree.entry_for_path(parent) or { break }
	}
	panel.state.expanded_dir_ids[worktree_id] = ids
}

pub fn (mut panel ProjectPanel) collapse_all_for_entry(worktree_id u64, entry_id u64, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_id(worktree_id) or { return }
	if worktree_id !in panel.state.expanded_dir_ids { return }
	mut ids := panel.expanded_ids(worktree_id)
	mut pending := [entry_id]
	for pending.len > 0 {
		current_id := pending.pop()
		current := tree.entry_for_id(current_id) or { continue }
		remove_sorted(mut ids, current_id)
		if cx.settings.auto_fold_dirs { panel.state.unfolded_dir_ids.delete(current_id) }
		for child in tree.child_entries(current.path) { if child.is_dir() { pending << child.id } }
	}
	panel.state.expanded_dir_ids[worktree_id] = ids
}

pub fn (mut panel ProjectPanel) expand_to_selection(cx &PanelContext) bool {
	located := panel.selected_entry(cx) or { return false }
	mut ids := panel.expanded_ids(located.worktree.id)
	for path in path_ancestors(located.entry.path) {
		entry := located.worktree.entry_for_path(path) or { continue }
		if entry.is_dir() { insert_sorted(mut ids, entry.id) }
	}
	panel.state.expanded_dir_ids[located.worktree.id] = ids
	return true
}

pub fn (mut panel ProjectPanel) expand_entry(worktree_id u64, entry_id u64, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_id(worktree_id) or { return }
	if worktree_id !in panel.state.expanded_dir_ids { return }
	panel.start_native('detached', NativeRequest{ kind: .expand_entry, worktree_id: worktree_id, entry_id: entry_id }, mut cx)
	entry := tree.entry_for_id(entry_id) or { return }
	mut ids := panel.expanded_ids(worktree_id)
	for path in path_ancestors(entry.path) {
		ancestor := tree.entry_for_path(path) or { continue }
		if ancestor.is_dir() { insert_sorted(mut ids, ancestor.id) }
	}
	panel.state.expanded_dir_ids[worktree_id] = ids
}

pub fn (mut panel ProjectPanel) unfold_directory(mut cx PanelContext) {
	located := panel.selected_entry(&cx) or { return }
	panel.state.unfolded_dir_ids[located.entry.id] = true
	mut current := located.entry.path
	for {
		parent := parent_path(current) or { break }
		ancestor := located.worktree.entry_for_path(parent.clone()) or { break }
		if located.worktree.child_entries(parent.clone()).len > 1 { break }
		panel.state.unfolded_dir_ids[ancestor.id] = true
		current = parent
	}
	panel.update_visible_entries(none, false, true, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) fold_directory(mut cx PanelContext) {
	located := panel.selected_entry(&cx) or { return }
	mut entry := located.entry.clone()
	for {
		panel.state.unfolded_dir_ids.delete(entry.id)
		children := located.worktree.child_entries(entry.path)
		if children.len != 1 || !children[0].is_dir() { break }
		entry = children[0].clone()
	}
	panel.update_visible_entries(none, false, true, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) reveal_entry(entry_id u64, skip_ignored bool, mut cx PanelContext) ! {
	project := panel.project_snapshot(&cx) or { return error("can't reveal a non-existent entry in the project panel") }
	tree := project.worktree_for_entry(entry_id) or { return error("can't reveal a non-existent entry in the project panel") }
	entry := tree.entry_for_id(entry_id) or { return error("can't reveal a non-existent entry in the project panel") }
	selection := SelectedEntry{tree.id, entry_id}
	if skip_ignored && entry.is_ignored && !entry.is_always_included {
		if panel.index_for_entry(entry_id, tree.id) == none {
			return error("can't reveal an ignored entry in the project panel")
		}
		panel.selection = selection
		panel.marked_entries = [selection]
		panel.autoscroll(mut cx)
		cx.notify(panel.id)
		return
	}
	if panel.active_diff_view(&cx) { return }
	panel.expand_entry(tree.id, entry_id, mut cx)
	panel.update_visible_entries(selection, false, true, mut cx)
	panel.marked_entries = [selection]
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) autoscroll(mut cx PanelContext) {
	selection := panel.selection_snapshot() or { return }
	index := panel.index_for_selection(selection) or { return }
	panel.scroll_handle.requested_index = index.index
	panel.scroll_handle.strategy = 'center'
	panel.scroll_handle.sticky_offset = panel.sticky_items_count
	cx.emit(NativeEffect{ kind: .scroll_to, id: panel.scroll_handle.id, index: index.index, message: 'center', number: f32(panel.sticky_items_count) })
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) scroll_up(mut cx PanelContext) {
	for _ in 0 .. panel.rendered_entries_len / 2 {
		cx.emit(NativeEffect{ kind: .dispatch_action, id: panel.id, message: 'SelectPrevious' })
	}
}

pub fn (mut panel ProjectPanel) scroll_down(mut cx PanelContext) {
	for _ in 0 .. panel.rendered_entries_len / 2 {
		cx.emit(NativeEffect{ kind: .dispatch_action, id: panel.id, message: 'SelectNext' })
	}
}

fn (mut panel ProjectPanel) scroll_cursor(strategy string, mut cx PanelContext) {
	selection := panel.selection_snapshot() or { return }
	index := panel.index_for_selection(selection) or { return }
	panel.scroll_handle.requested_index = index.index
	panel.scroll_handle.strategy = strategy
	cx.emit(NativeEffect{ kind: .scroll_to, id: panel.scroll_handle.id, index: index.index, message: strategy })
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) scroll_cursor_center(mut cx PanelContext) {
	panel.scroll_cursor('center_strict', mut cx)
}

pub fn (mut panel ProjectPanel) scroll_cursor_top(mut cx PanelContext) {
	panel.scroll_cursor('top', mut cx)
}

pub fn (mut panel ProjectPanel) scroll_cursor_bottom(mut cx PanelContext) {
	panel.scroll_cursor('bottom', mut cx)
}

pub fn (panel &ProjectPanel) entry_row_height() ?f32 {
	count := panel.iter_visible_entries().len
	if count == 0 { return none }
	contents_height := panel.scroll_handle.contents_height or { return none }
	row_height := contents_height / f32(count)
	if row_height <= 0 { return none }
	return row_height
}

pub fn (mut panel ProjectPanel) scroll_selection_into_view(mut cx PanelContext) ?Bounds {
	selection := panel.selection_snapshot() or { return none }
	index := panel.index_for_selection(selection) or { return none }
	row_height := panel.entry_row_height() or { return none }
	viewport := panel.scroll_handle.viewport
	original := panel.scroll_handle.offset
	row_top := row_height * f32(index.index)
	row_bottom := row_top + row_height
	visible_top := row_height * f32(panel.sticky_items_count)
	mut offset := original
	if row_top + offset.y < visible_top {
		offset.y = visible_top - row_top
	} else if row_bottom + offset.y > viewport.height {
		offset.y = viewport.height - row_bottom
	}
	offset.y = float_clamp(offset.y, -panel.scroll_handle.max_offset.y, 0)
	if offset != original {
		panel.scroll_handle.offset = offset
		cx.emit(NativeEffect{ kind: .set_scroll_offset, id: panel.scroll_handle.id, point: offset })
	}
	return Bounds{ origin: Point{viewport.origin.x, viewport.origin.y + offset.y + row_top}, width: viewport.width, height: row_height }
}
