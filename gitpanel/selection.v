// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

pub fn (p &GitPanel) entry_by_path(path string) ?int {
	entries := p.projected_entries_by_path[path] or { return none }
	if entries.len == 0 { return none }
	return entries[0].index
}

pub fn (p &GitPanel) change_entry_by_path(path string) ?GitStatusEntry {
	index := p.change_entry_indices[path] or { return none }
	if index < 0 || index >= p.change_entries.len { return none }
	return p.change_entries[index].clone()
}

// Branch-mode created files already have history once committed. Only new
// uncommitted files lack history.
pub fn (p &GitPanel) has_file_history(entry &GitStatusEntry) bool {
	if change := p.change_entry_by_path(entry.repo_path) { return !change.status.is_created() }
	return true
}

pub fn (p &GitPanel) entry_by_path_in_section(path string, section Section) ?int {
	entries := p.projected_entries_by_path[path] or { return none }
	for entry in entries { if entry.section == section { return entry.index } }
	return none
}

pub fn (p &GitPanel) has_marks() bool {
	return p.marked_entries.len > 0 || p.marked_directories.len > 0
}

pub fn (mut p GitPanel) clear_marks() {
	p.marked_entries.clear()
	p.marked_directories.clear()
	p.mark_range_gesture = none
}

pub fn (mut p GitPanel) clear_marks_and_select(index int, mut cx PanelContext) {
	p.clear_marks()
	p.selected_entry = index
	cx.notify()
}

pub fn (p &GitPanel) file_row_key(index int) ?TreeKey {
	if index < 0 || index >= p.entries.len { return none }
	entry := p.entries[index].status_entry() or { return none }
	projected := p.projected_entries_by_path[entry.repo_path] or { return none }
	for row in projected {
		if row.index == index {
			return TreeKey{ section: row.section, path: entry.repo_path.clone() }
		}
	}
	return none
}

pub fn (p &GitPanel) row_mark(index int) ?RowMark {
	if index < 0 || index >= p.entries.len { return none }
	entry := p.entries[index].clone()
	match entry.kind {
		.status, .tree_status {
			key := p.file_row_key(index) or { return none }
			return RowMark{ key: key.clone() }
		}
		.directory { return RowMark{ key: entry.directory.key.clone(), directory: true } }
		else { return none }
	}
}

pub fn (mut p GitPanel) mark_row(index int) {
	mark := p.row_mark(index) or { return }
	if mark.directory {
		p.marked_directories[mark.key.id()] = true
	} else {
		p.marked_entries[mark.key.id()] = true
	}
}

pub fn (mut p GitPanel) toggle_mark(index int, mut cx PanelContext) {
	p.mark_range_gesture = none
	if mark := p.row_mark(index) {
		if !p.has_marks() {
			if previous := p.selected_entry {
				if previous != index { p.mark_row(previous) }
			}
		}
		key := mark.key.id()
		if mark.directory {
			if key in p.marked_directories {
				p.marked_directories.delete(key)
			} else {
				p.marked_directories[key] = true
			}
		} else {
			if key in p.marked_entries {
				p.marked_entries.delete(key)
			} else {
				p.marked_entries[key] = true
			}
		}
	}
	p.selected_entry = index
	cx.notify()
}

pub fn (mut p GitPanel) mark_range(anchor_ix int, target_ix int) {
	mut indices := []int{}
	if !p.view_mode.is_tree {
		start := if anchor_ix <= target_ix { anchor_ix } else { target_ix }
		end := if anchor_ix <= target_ix { target_ix } else { anchor_ix }
		for i in start .. end + 1 { indices << i }
	} else {
		anchor_pos := p.view_mode.state.logical_indices.index(anchor_ix)
		target_pos := p.view_mode.state.logical_indices.index(target_ix)
		if anchor_pos >= 0 && target_pos >= 0 {
			start := if anchor_pos <= target_pos { anchor_pos } else { target_pos }
			end := if anchor_pos <= target_pos { target_pos } else { anchor_pos }
			indices = p.view_mode.state.logical_indices[start..end + 1].clone()
		} else {
			indices << target_ix
		}
	}
	for i in indices { p.mark_row(i) }
}

// Returns files in display order, including descendants of marked directories.
pub fn (p &GitPanel) marked_file_entries() []GitStatusEntry {
	mut coverage := MarkedDirectoryCoverage{}
	mut marked := []GitStatusEntry{}
	mut seen := map[string]bool{}
	for i, entry in p.entries {
		covered := coverage.observe(&entry, p.marked_directories)
		if status := entry.status_entry() {
			if (covered || p.row_is_marked(i)) && status.repo_path !in seen {
				seen[status.repo_path] = true
				marked << status.clone()
			}
		}
	}
	return marked
}

pub fn (p &GitPanel) selection_target_kind() ?SelectionTargetKind {
	if p.use_selected_entry() {
		entry := p.get_selected_entry() or { return none }
		return match entry.kind {
			.status, .tree_status { SelectionTargetKind.file }
			.directory { SelectionTargetKind.directory }
			else { none }
		}
	}
	files := p.marked_entries.len
	dirs := p.marked_directories.len
	if files == 0 && dirs == 0 { return none }
	if files == 0 && dirs == 1 { return SelectionTargetKind.directory }
	if files == 1 && dirs == 0 { return SelectionTargetKind.file }
	return SelectionTargetKind.multiple
}

// Whether the section-specific staging control should unstage its target.
pub fn (p &GitPanel) should_unstage(kind SelectionTargetKind, entries []GitStatusEntry) bool {
	if entries.len == 0 { return false }
	repo := p.active_repository or { return false }
	index := p.selected_entry or { return false }
	if index < 0 || index >= p.entries.len { return false }
	entry := p.entries[index].clone()
	mut stage := StageStatus.unstaged
	match kind {
		.multiple {
			mut all_staged := true
			for status in entries {
				if GitPanel.stage_status_for_entry(&status, &repo) != .staged {
					all_staged = false
					break
				}
			}
			if all_staged { stage = .staged }
		}
		.file {
			status := entry.status_entry() or { return false }
			stage = GitPanel.stage_status_for_entry(&status, &repo)
		}
		.directory {
			directory := entry.directory_entry() or { return false }
			stage = p.stage_status_for_directory(&directory, &repo)
		}
	}
	return !p.stage_intent_for_entry_index(index).resolve_with(stage)
}

// A lone mark on another row does not override the current selection.
pub fn (p &GitPanel) use_selected_entry() bool {
	count := p.marked_entries.len + p.marked_directories.len
	mut selected_marked := false
	if index := p.selected_entry { selected_marked = p.row_is_marked(index) }
	return match count {
		0 { true }
		1 { !selected_marked }
		else { false }
	}
}

pub fn (p &GitPanel) row_is_marked(index int) bool {
	mark := p.row_mark(index) or { return false }
	return if mark.directory {
		mark.key.id() in p.marked_directories
	} else {
		mark.key.id() in p.marked_entries
	}
}

// Reuses project-panel selection payloads. Deleted files have no project entry
// and are skipped. A marked row drags all marked files and directories.
pub fn (p &GitPanel) dragged_selection(index int, entry &GitStatusEntry, repo &Repository) ?DraggedSelection {
	active := p.project.selected_entries[entry.repo_path] or { return none }
	mut selections := []SelectedEntry{}
	mut seen := map[string]bool{}
	if p.row_is_marked(index) {
		for row_index, row in p.entries {
			if !p.row_is_marked(row_index) { continue }
			path := row.repo_path() or { continue }
			if path in seen { continue }
			seen[path] = true
			if selection := p.project.selected_entries[path] { selections << selection }
		}
	}
	_ = repo // The host's selected_entries snapshot has already resolved project paths.
	return DraggedSelection{ active_selection: active, marked_selections: selections }
}

pub fn (p &GitPanel) effective_status_entries() []GitStatusEntry {
	if p.use_selected_entry() {
		if entry := p.get_selected_entry() {
			if status := entry.status_entry() { return [status.clone()] }
			if entry.kind == .directory {
				index := p.selected_entry or { return []GitStatusEntry{} }
				return p.directory_descendants(index) or { []GitStatusEntry{} }
			}
		}
	}
	// marked_file_entries deduplicates RepoPath even when partially staged rows
	// are represented in both Staged and Unstaged sections.
	return p.marked_file_entries()
}

pub fn (p &GitPanel) effective_repo_paths() []string {
	if entry := p.get_selected_entry() {
		if path := entry.repo_path() {
			mut marked := false
			if index := p.selected_entry { marked = p.row_is_marked(index) }
			count := p.marked_entries.len + p.marked_directories.len
			if count == 0 || (count == 1 && !marked) { return [path.clone()] }
		}
	}
	mut paths := []string{}
	mut seen := map[string]bool{}
	for i, entry in p.entries {
		if !p.row_is_marked(i) { continue }
		path := entry.repo_path() or { continue }
		if path !in seen {
			seen[path] = true
			paths << path.clone()
		}
	}
	return paths
}

pub fn (mut p GitPanel) cancel(mut cx PanelContext) {
	if p.active_tab == .changes && p.has_marks() {
		p.clear_marks()
		cx.notify()
	} else {
		cx.emit(HostEffect{ kind: 'dispatch_action', text: 'ToggleFocus' })
	}
}

// Restore the gesture's base before computing the new range, so shrinking a
// shift selection removes rows that are no longer between anchor and cursor.
pub fn (mut p GitPanel) apply_range_gesture(origin_ix int, target_ix int) {
	if p.mark_range_gesture == none {
		p.mark_range_gesture = MarkRangeGesture{ anchor_ix: origin_ix, base_files: p.marked_entries.clone(), base_directories: p.marked_directories.clone() }
	}
	gesture := p.mark_range_gesture_snapshot() or { return }
	p.marked_entries = gesture.base_files.clone()
	p.marked_directories = gesture.base_directories.clone()
	p.mark_range(gesture.anchor_ix, target_ix)
}

pub fn (p &GitPanel) get_selected_entry() ?GitListEntry {
	index := p.selected_entry or { return none }
	if index < 0 || index >= p.entries.len { return none }
	return p.entries[index].clone()
}

pub fn (p &GitPanel) has_untracked_files() bool {
	for entry in p.change_entries { if entry.status.is_untracked() { return true } }
	return false
}

pub fn (p &GitPanel) directory_descendants(index int) ?[]GitStatusEntry {
	if index < 0 || index >= p.entries.len || !p.view_mode.is_tree { return none }
	entry := p.entries[index].directory_entry() or { return none }
	entries := p.view_mode.state.directory_descendants[entry.key.id()] or { return none }
	return entries.clone()
}

// Children of the directory where the context menu is deployed, when present.
pub fn (p &GitPanel) directory_context_descendants() ?[]GitStatusEntry {
	menu := p.context_menu or { return none }
	index := menu.target_entry_index or { return none }
	return p.directory_descendants(index)
}

pub fn GitPanel.is_staged_tracked(entry &GitStatusEntry) bool {
	return !entry.status.is_created() && entry.staging.has_staged()
}

pub fn GitPanel.contains_staged_tracked_entry(entries []GitStatusEntry) bool {
	for entry in entries { if GitPanel.is_staged_tracked(&entry) { return true } }
	return false
}

pub fn GitPanel.staged_tracked_entries(entries []GitStatusEntry) []GitStatusEntry {
	mut result := []GitStatusEntry{}
	for entry in entries { if GitPanel.is_staged_tracked(&entry) { result << entry.clone() } }
	return result
}
