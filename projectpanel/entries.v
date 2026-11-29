// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

pub fn (panel &ProjectPanel) index_for_entry(entry_id u64, worktree_id u64) ?EntryIndex {
	mut global_index := 0
	for wi, visible in panel.state.visible_entries {
		if visible.worktree_id == worktree_id {
			for ei, entry in visible.entries {
				if entry.id == entry_id { return EntryIndex{wi, ei, global_index + ei} }
			}
		}
		global_index += visible.entries.len
	}
	return none
}

pub fn (panel &ProjectPanel) index_for_selection(selection SelectedEntry) ?EntryIndex {
	return panel.index_for_entry(selection.entry_id, selection.worktree_id)
}

pub fn (panel &ProjectPanel) entry_at_index(index int) ?LocatedEntry {
	mut offset := 0
	for visible in panel.state.visible_entries {
		if index >= offset && index < offset + visible.entries.len {
			return LocatedEntry{ worktree: WorktreeSnapshot{ id: visible.worktree_id }, entry: visible.entries[index - offset].clone() }
		}
		offset += visible.entries.len
	}
	return none
}

pub fn (panel &ProjectPanel) iter_visible_entries() []LocatedEntry {
	mut result := []LocatedEntry{}
	for visible in panel.state.visible_entries {
		for entry in visible.entries {
			result << LocatedEntry{ worktree: WorktreeSnapshot{ id: visible.worktree_id }, entry: entry.clone() }
		}
	}
	return result
}

pub fn (panel &ProjectPanel) resolve_entry(id u64) u64 {
	if ancestors := panel.state.ancestors[id] { return ancestors.active_ancestor() or { id } }
	return id
}

pub fn (panel &ProjectPanel) unflatten_entry_id(leaf_entry_id u64) u64 {
	if ancestors := panel.state.ancestors[leaf_entry_id] {
		if ancestors.current_ancestor_depth < ancestors.ancestors.len {
			return ancestors.ancestors[ancestors.current_ancestor_depth]
		}
	}
	return leaf_entry_id
}

pub fn (panel &ProjectPanel) selected_entry_handle(cx &PanelContext) ?LocatedEntry {
	selection := panel.selection_snapshot() or { return none }
	project := panel.project_snapshot(cx) or { return none }
	tree := project.worktree_for_id(selection.worktree_id) or { return none }
	entry := tree.entry_for_id(selection.entry_id) or { return none }
	return LocatedEntry{tree, entry}
}

pub fn (panel &ProjectPanel) selected_entry(cx &PanelContext) ?LocatedEntry {
	return panel.selected_entry_handle(cx)
}

pub fn (panel &ProjectPanel) selected_sub_entry(cx &PanelContext) ?LocatedEntry {
	located := panel.selected_entry_handle(cx) or { return none }
	id := panel.resolve_entry(located.entry.id)
	entry := located.worktree.entry_for_id(id) or { return none }
	return LocatedEntry{located.worktree.clone(), entry}
}

pub fn (panel &ProjectPanel) selected_entry_project_path(cx &PanelContext) ?ProjectPath {
	located := panel.selected_sub_entry(cx) or { return none }
	return ProjectPath{located.worktree.id, located.entry.path}
}

pub fn (panel &ProjectPanel) effective_entries() []SelectedEntry {
	if original := panel.selection_snapshot() {
		selection := SelectedEntry{original.worktree_id, panel.resolve_entry(original.entry_id)}
		// Single marks do not stop one-off operations on a separately selected row.
		if panel.marked_entries.len == 0 || (panel.marked_entries.len == 1 && selection !in panel.marked_entries) {
			return [selection]
		}
	}
	mut result := []SelectedEntry{}
	for entry in panel.marked_entries {
		result << SelectedEntry{entry.worktree_id, panel.resolve_entry(entry.entry_id)}
	}
	return selected_set(result)
}

pub fn (panel &ProjectPanel) disjoint_entries(entries []SelectedEntry, cx &PanelContext) []SelectedEntry {
	project := panel.project_snapshot(cx) or { return []SelectedEntry{} }
	mut result := []SelectedEntry{}
	for selection in selected_set(entries) {
		tree := project.worktree_for_id(selection.worktree_id) or { continue }
		entry := tree.entry_for_id(selection.entry_id) or { continue }
		mut nested := false
		for other in entries {
			if other.worktree_id != selection.worktree_id || other.entry_id == selection.entry_id {
				continue
			}
			directory := tree.entry_for_id(other.entry_id) or { continue }
			if directory.is_dir() && entry.path != directory.path && path_starts_with(entry.path, directory.path) {
				nested = true
				break
			}
		}
		if !nested { result << selection }
	}
	return result
}

pub fn (panel &ProjectPanel) disjoint_effective_entries_excluding_roots(cx &PanelContext) []SelectedEntry {
	project := panel.project_snapshot(cx) or { return []SelectedEntry{} }
	mut entries := []SelectedEntry{}
	for entry in panel.effective_entries() {
		if !project.entry_is_worktree_root(entry.entry_id) { entries << entry }
	}
	return panel.disjoint_entries(entries, cx)
}

pub fn (panel &ProjectPanel) has_git_changes(entry_id u64) bool {
	for visible in panel.state.visible_entries {
		for entry in visible.entries {
			if entry.id == entry_id {
				summary := entry.git_summary
				return summary.index.modified + summary.worktree.modified + summary.index.deleted + summary.worktree.deleted > 0
			}
		}
	}
	return false
}

pub fn calculate_depth_and_difference(entry &Entry, visible_paths map[string]bool) (int, int) {
	ancestors := path_ancestors(entry.path)
	for i, ancestor in ancestors {
		if i == 0 { continue }
		if ancestor in visible_paths {
			difference := path_components(entry.path).len - path_components(ancestor.clone()).len
			mut depth := 0
			for j, parent in path_ancestors(ancestor) {
				if j > 0 && parent in visible_paths { depth++ }
			}
			return depth + 1, difference
		}
	}
	return 0, path_components(entry.path).len
}

pub fn create_new_git_entry(parent &Entry, git_summary GitSummary, new_entry_kind EntryKind) Entry {
	return Entry{ id: new_entry_id, kind: new_entry_kind, path: join_path(parent.path, '\x00'), inode: 0, mtime: parent.mtime, size: parent.size, is_ignored: parent.is_ignored, is_hidden: parent.is_hidden, is_external: false, is_private: false, is_always_included: parent.is_always_included, canonical_path: parent.canonical_path, char_bag: parent.char_bag, is_fifo: parent.is_fifo, git_summary: git_summary }
}

// The display label owns its string. Keeping this derivation in a borrowed
// helper avoids aliasing an entry path or replacing an outer-scope owner from
// inside the optional ancestor branches.
fn folded_directory_name(entry &Entry, tree &WorktreeSnapshot, state &State) string {
	if ancestors := state.ancestors_snapshot(entry.id) {
		if ancestors.ancestors.len > 0 {
			if outer := tree.entry_for_id(ancestors.ancestors.last()) {
				parent := parent_path(outer.path.clone()) or { '' }
				if parent == '' { return entry.path.clone() }
				return entry.path[parent.len + 1..]
			}
		}
	}
	return filename(entry.path.clone())
}

// The background closure is source-local work. It runs on owned immutable
// snapshots, then its generation is explicitly committed on the UI owner.
pub fn derive_visible_state(old &State, project &ProjectSnapshot, settings ProjectPanelSettings, pending ?TemporaryUnfoldedPendingState, host &NativeHost) !State {
	mut state := old.derive()
	worktrees := project.visible_worktrees()
	if worktrees.len > 0 {
		if root := worktrees.last().root_entry() { state.last_worktree_root_id = root.id }
	}
	hide_root := settings.hide_root && worktrees.len == 1
	mut max_width := -1
	mut max_width_entry := SelectedEntry{}
	for tree in worktrees {
		mut new_entry_parent_id := ?u64(none)
		mut new_entry_kind := EntryKind.dir
		if edit := state.edit_snapshot() {
			if edit.worktree_id == tree.id && edit.is_new_entry() {
				new_entry_parent_id = edit.entry_id
				new_entry_kind = if edit.is_dir { EntryKind.dir } else { EntryKind.file }
			}
		}
		mut entries := []Entry{}
		mut folded := []u64{}
		mut index := 0
		for index < tree.entries.len {
			entry := tree.entries[index].clone()
			index++
			if hide_root && tree.root_id == ?u64(entry.id) {
				if new_entry_parent_id == ?u64(entry.id) {
					entries << create_new_git_entry(&entry, entry.git_summary, new_entry_kind)
					new_entry_parent_id = none
				}
				continue
			}
			if settings.auto_fold_dirs && entry.is_dir() {
				folded << entry.id
				if !state.is_unfolded(entry.id) && tree.root_id != none {
					children := tree.child_entries(entry.path)
					if tree.root_id != ?u64(entry.id) && children.len == 1 && children[0].is_dir() {
						continue
					}
				}
				mut depth := 0
				if ancestors := old.ancestors[entry.id] { depth = ancestors.current_ancestor_depth }
				if temporary := pending {
					if temporary.previously_focused_leaf_entry == SelectedEntry{tree.id, entry.id} {
						reverse := folded.reverse()
						position := reverse.index(temporary.temporarily_unfolded_active_entry_id)
						if position >= 0 { depth = position }
					}
				}
				depth = int_min(depth, folded.len)
				if edit := state.edit_snapshot() {
					mut next_edit := edit.clone()
					if next_edit.entry_id == entry.id { next_edit.depth = depth }
					state.edit_state = next_edit
				}
				if folded.len > 1 {
					state.ancestors[entry.id] = FoldedAncestors{ current_ancestor_depth: depth, ancestors: folded.reverse() }
				}
			}
			folded.clear()
			mut precedes_new := false
			if parent_id := new_entry_parent_id {
				precedes_new = parent_id == entry.id
				if ancestors := state.ancestors_snapshot(entry.id) {
					precedes_new = precedes_new || parent_id in ancestors.ancestors
				}
			}
			if is_entry_shown(&entry, settings.hide_gitignore, settings.hide_hidden) {
				// Only a local Dir is known loaded. Remote Dir keeps its chevron.
				if tree.local && entry.kind == .dir && !precedes_new {
					mut any_child := false
					for child in tree.child_entries(entry.path) {
						if is_entry_shown(&child, settings.hide_gitignore, settings.hide_hidden) {
							any_child = true
							break
						}
					}
					if !any_child { state.empty_dir_ids[entry.id] = true }
				}
				entries << entry.clone()
				if precedes_new {
					entries << create_new_git_entry(&entry, entry.git_summary, new_entry_kind)
				}
			}
			mut depth := 0
			mut chars := 0
			if tree.root_id == ?u64(entry.id) {
				name := native_filename(tree.abs_path, tree.abs_path_style)
				if name == '' { continue }
				chars = name.runes().len
			} else if entry.is_file() {
				name := filename(entry.path)
				if name == '' { continue }
				depth = path_ancestors(entry.path).len - 1
				chars = name.runes().len
			} else {
				name := folded_directory_name(&entry, &tree, &state)
				depth = path_components(name.clone()).len
				chars = name.runes().len
			}
			width := item_width_estimate(depth, chars, entry.canonical_path != none)
			if max_width < width {
				max_width = width
				max_width_entry = SelectedEntry{tree.id, entry.id}
			}
			if tree.id !in state.expanded_dir_ids {
				if root := tree.root_entry() {
					state.expanded_dir_ids[tree.id] = [root.id]
				} else {
					state.expanded_dir_ids[tree.id] = []u64{}
				}
			}
			if entry.id !in state.expanded_dir_ids[tree.id] {
				for index < tree.entries.len && tree.entries[index].path != entry.path && path_starts_with(tree.entries[index].path, entry.path) {
					index++
				}
			}
		}
		par_sort_worktree_entries(mut entries, settings.sort_mode, settings.sort_order, host)!
		mut paths := map[string]bool{}
		for entry in entries { paths[entry.path] = true }
		state.visible_entries << VisibleEntriesForWorktree{ worktree_id: tree.id, entries: entries, index: paths }
	}
	mut visited := 0
	for visible in state.visible_entries {
		if visible.worktree_id == max_width_entry.worktree_id {
			for index, entry in visible.entries {
				if entry.id == max_width_entry.entry_id {
					state.max_width_item_index = visited + index
					break
				}
			}
		}
		visited += visible.entries.len
	}
	return state.clone()
}

pub fn (mut panel ProjectPanel) update_visible_entries(new_selected_entry ?SelectedEntry, focus_filename_editor bool, autoscroll bool, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	pending := panel.temporary_unfolded_snapshot()
	panel.state.temporarily_unfolded_pending_state = none
	new_state := derive_visible_state(&panel.state, &project, cx.settings, pending, &cx.host) or {
		cx.log(err.msg())
		return
	}
	id := cx.allocate_id()
	panel.pending_visibility = VisibilityTask{ id: id, state: new_state, selection: new_selected_entry, started_ms: cx.now_ms }
	panel.update_visible_entries_task = UpdateVisibleEntriesTask{ task_id: id, focus_filename_editor: focus_filename_editor || panel.update_visible_entries_task.focus_filename_editor, autoscroll: autoscroll || panel.update_visible_entries_task.autoscroll }
}

pub fn (mut panel ProjectPanel) finish_visible_entries(task_id u64, mut cx PanelContext) bool {
	if !panel.alive || task_id != panel.update_visible_entries_task.task_id { return false }
	task := panel.pending_visibility_snapshot() or { return false }
	if task.id != task_id { return false }
	panel.pending_visibility = none
	panel.state = task.state.clone()
	if selection := task.selection { panel.selection = selection }
	if cx.now_ms - panel.last_reported_update > 3600000 {
		cx.emit(NativeEffect{ kind: .telemetry, message: 'Project Panel Updated', index: panel.iter_visible_entries().len, number: f32(cx.now_ms - task.started_ms) })
	}
	if panel.update_visible_entries_task.focus_filename_editor {
		panel.update_visible_entries_task.focus_filename_editor = false
		cx.focus(panel.filename_editor)
	}
	if panel.update_visible_entries_task.autoscroll {
		panel.update_visible_entries_task.autoscroll = false
		panel.autoscroll(mut cx)
	}
	panel.preload_initial_entry_icons(mut cx)
	cx.notify(panel.id)
	return true
}

pub fn (mut panel ProjectPanel) flush_visible_entries(mut cx PanelContext) bool {
	return panel.finish_visible_entries(panel.update_visible_entries_task.task_id, mut cx)
}

pub fn (mut panel ProjectPanel) update_diagnostics(mut cx PanelContext) {
	mut diagnostics := map[string]DiagnosticSeverity{}
	mut counts := map[string]DiagnosticCount{}
	project := panel.project_snapshot(&cx) or { return }
	if cx.settings.show_diagnostics != .off {
		for summary in project.diagnostics {
			mut severity := ?DiagnosticSeverity(none)
			if summary.error_count > 0 {
				severity = .error
			} else if cx.settings.show_diagnostics == .all && summary.warning_count > 0 {
				severity = .warning
			}
			if strongest := severity {
				for path in path_ancestors(summary.path.path).reverse() {
					update_strongest_diagnostic_severity(mut diagnostics, summary.path, path, strongest)
				}
			}
			if cx.settings.diagnostic_badges {
				key := diagnostic_key(summary.path.worktree_id, summary.path.path)
				mut count := counts[key]
				count.error_count += summary.error_count
				if cx.settings.show_diagnostics == .all {
					count.warning_count += summary.warning_count
				}
				counts[key] = count
			}
		}
	}
	panel.diagnostics = diagnostics
	panel.diagnostic_counts = counts
}

pub fn update_strongest_diagnostic_severity(mut diagnostics map[string]DiagnosticSeverity, project_path ProjectPath, path_buffer string, diagnostic_severity DiagnosticSeverity) {
	key := diagnostic_key(project_path.worktree_id, path_buffer)
	if current := diagnostics[key] {
		if int(current) <= int(diagnostic_severity) { return }
	}
	diagnostics[key] = diagnostic_severity
}

pub fn (panel &ProjectPanel) find_entry_in_worktree(worktree_id u64, reverse_search bool, only_visible_entries bool, predicate fn (Entry, u64) bool, cx &PanelContext) ?Entry {
	mut entries := []Entry{}
	if only_visible_entries {
		for visible in panel.state.visible_entries {
			if visible.worktree_id == worktree_id {
				entries = visible.entries.clone()
				break
			}
		}
	} else {
		project := panel.project_snapshot(cx) or { return none }
		tree := project.worktree_for_id(worktree_id) or { return none }
		entries = tree.entries.clone()
	}
	if reverse_search { entries.reverse_in_place() }
	for entry in entries { if predicate(entry.clone(), worktree_id) { return entry.clone() } }
	return none
}

pub fn (panel &ProjectPanel) find_visible_entry(start ?SelectedEntry, reverse_search bool, predicate fn (Entry, u64) bool, cx &PanelContext) ?SelectedEntry {
	mut worktree_ids := panel.state.visible_entries.map(it.worktree_id)
	mut last_found := ?SelectedEntry(none)
	if selection := start {
		mut entries := []Entry{}
		for visible in panel.state.visible_entries {
			if visible.worktree_id == selection.worktree_id {
				entries = visible.entries.clone()
				break
			}
		}
		mut start_idx := -1
		for i, entry in entries {
			if entry.id == selection.entry_id {
				start_idx = i
				break
			}
		}
		if start_idx < 0 { return none }
		if reverse_search { start_idx++ }
		mut first := entries[start_idx..].clone()
		mut second := entries[..start_idx].clone()
		if reverse_search {
			first = entries[..start_idx].reverse()
			second = entries[start_idx..].reverse()
		}
		for entry in first {
			if predicate(entry.clone(), selection.worktree_id) {
				return SelectedEntry{selection.worktree_id, entry.id}
			}
		}
		for entry in second {
			if predicate(entry.clone(), selection.worktree_id) {
				last_found = SelectedEntry{selection.worktree_id, entry.id}
				break
			}
		}
		index := worktree_ids.index(selection.worktree_id)
		if index >= 0 { worktree_ids = rotate_other_worktrees(worktree_ids, index) }
	}
	for id in worktree_ids {
		if found := panel.find_entry_in_worktree(id, reverse_search, true, predicate, cx) {
			return SelectedEntry{id, found.id}
		}
	}
	return last_found
}

fn rotate_other_worktrees(ids []u64, index int) []u64 {
	mut result := ids[index + 1..].clone()
	result << ids[..index]
	return result
}

pub fn (panel &ProjectPanel) find_entry(start ?SelectedEntry, reverse_search bool, predicate fn (Entry, u64) bool, cx &PanelContext) ?SelectedEntry {
	mut worktree_ids := panel.state.visible_entries.map(it.worktree_id)
	mut last_found := ?SelectedEntry(none)
	if selection := start {
		project := panel.project_snapshot(cx) or { return none }
		tree := project.worktree_for_id(selection.worktree_id) or { return none }
		if tree.root_entry() == none { return none }
		mut start_idx := -1
		for index, entry in tree.entries {
			if entry.id == selection.entry_id {
				start_idx = index
				break
			}
		}
		if start_idx < 0 { return none }
		mut after := ?SelectedEntry(none)
		mut before := ?SelectedEntry(none)
		for index, entry in tree.entries {
			if index >= start_idx + if reverse_search { 1 } else { 0 } {
				if after == none && predicate(entry.clone(), tree.id) {
					after = SelectedEntry{tree.id, entry.id}
				}
			}
			if index < start_idx + if reverse_search { 1 } else { 0 } {
				if predicate(entry.clone(), tree.id) { before = SelectedEntry{tree.id, entry.id} }
			}
		}
		if reverse_search {
			if found := before { return found }
			last_found = after
		} else {
			if found := after { return found }
			last_found = before
		}
		index := worktree_ids.index(selection.worktree_id)
		if index >= 0 { worktree_ids = rotate_other_worktrees(worktree_ids, index) }
	}
	for id in worktree_ids {
		if found := panel.find_entry_in_worktree(id, reverse_search, false, predicate, cx) {
			return SelectedEntry{id, found.id}
		}
	}
	return last_found
}
