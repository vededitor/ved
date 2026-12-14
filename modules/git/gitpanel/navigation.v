// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

pub fn (mut p GitPanel) select_entry_by_path(path ProjectPath, mut cx PanelContext) {
	repo := p.repository_snapshot() or { return }
	repo_path := repo.project_path_to_repo_path(&path) or { return }
	mut section := ?Section(none)
	if rows := p.projected_entries_by_path[repo_path] {
		if rows.len > 0 { section = rows[0].section }
	}
	if section == none {
		if status := repo.status_for_path(repo_path.clone()) {
			if repo.had_conflict_on_last_merge_head_change(repo_path.clone()) {
				section = .conflict
			} else if cx.settings.group_by == .staging {
				section = if status.status.staging().has_staged() {
					Section.staged
				} else {
					Section.unstaged
				}
			} else {
				section = if status.status.is_created() { Section.new } else { Section.tracked }
			}
		}
	}
	if selected := p.selected_entry {
		if selected >= 0 && selected < p.entries.len {
			if entry := p.entries[selected].status_entry() {
				if entry.repo_path == repo_path {
					if selected_section := p.section_for_entry_index(selected) {
						section = selected_section
					}
				}
			}
		}
	}
	// Rows retain their section inside collapsed directories; branch rows have
	// no uncommitted status from which a section could otherwise be derived.
	mut rebuild := false
	if p.view_mode.is_tree {
		if selected_section := section {
			mut parent := repo_path_parent(repo_path.clone())
			for {
				dir := parent or { break }
				key := TreeKey{ section: selected_section, path: dir.clone() }
				if expanded := p.view_mode.state.expanded_dirs[key.id()] {
					if !expanded {
						p.view_mode.state.expanded_dirs[key.id()] = true
						rebuild = true
					}
				}
				parent = repo_path_parent(dir)
			}
		}
	}
	if rebuild { p.update_visible_entries(mut cx) }
	mut selected := ?int(none)
	if selected_section := section {
		selected = p.entry_by_path_in_section(repo_path.clone(), selected_section)
	}
	if selected == none { selected = p.entry_by_path(repo_path.clone()) }
	if index := selected {
		p.selected_entry = index
		p.scroll_to_selected_entry(mut cx)
	}
}

pub fn (mut p GitPanel) set_modal_open(open bool, mut cx PanelContext) {
	p.modal_open = open
	cx.notify()
}

pub fn (p &GitPanel) dispatch_context(cx &PanelContext) []string {
	mut context := ['GitPanel']
	if cx.focused_handle == p.commit_editor.focus_handle {
		context << 'CommitEditor'
	} else if cx.contains_focus(p.focus_handle) || p.context_menu != none {
		// A context menu preserves the list context before its focus handle is
		// recognized as a panel descendant on the next frame.
		context << 'menu'
		context << if p.active_tab == .changes { 'ChangesList' } else { 'HistoryList' }
	}
	return context
}

pub fn (mut p GitPanel) close_panel(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'panel_event', text: 'close' })
}

pub fn (mut p GitPanel) focus_in(mut cx PanelContext) {
	if !cx.contains_focus(p.focus_handle) {
		cx.emit(HostEffect{ kind: 'panel_event', text: 'focus' })
	}
	// Mouse clicks should not produce the keyboard focus border.
	if p.active_tab == .history && p.focused_history_entry != none && cx.last_input_was_keyboard {
		p.history_keyboard_nav = true
		cx.notify()
	}
}

pub fn (mut p GitPanel) scroll_to_selected_entry(mut cx PanelContext) {
	selected := p.selected_entry or {
		cx.notify()
		return
	}
	visible := if p.view_mode.is_tree {
		p.view_mode.state.logical_indices.index(selected)
	} else {
		selected
	}
	if visible >= 0 {
		p.scroll_handle.index = visible
		cx.emit(HostEffect{ kind: 'scroll_to_item', index: visible, text: 'center' })
	}
	cx.notify()
}

pub fn (mut p GitPanel) expand_selected_entry(mut cx PanelContext) {
	entry := p.get_selected_entry() or { return }
	if entry.kind == .directory && !entry.directory.expanded {
		p.toggle_directory(&entry.directory.key, mut cx)
	} else {
		p.select_next(mut cx)
	}
}

// Finds the nearest expanded directory at or above a path.
pub fn (p &GitPanel) nearest_expanded_directory_key(section Section, path string) ?TreeKey {
	if !p.view_mode.is_tree { return none }
	mut candidate := ?string(path.clone())
	for {
		current := candidate or { break }
		candidate = repo_path_parent(current.clone())
		key := TreeKey{ section: section, path: current.clone() }
		if p.view_mode.state.expanded_dirs[key.id()] { return key }
	}
	return none
}

pub fn (p &GitPanel) directory_entry_index(key &TreeKey) ?int {
	for i, entry in p.entries {
		if entry.kind == .directory && entry.directory.key == *key { return i }
	}
	return none
}

// Collapse the selected directory or nearest expanded ancestor; other entry
// types fall back to the preceding row.
pub fn (mut p GitPanel) collapse_selected_entry(mut cx PanelContext) {
	index := p.selected_entry or { return }
	if index < 0 || index >= p.entries.len { return }
	entry := p.entries[index].clone()
	mut directory := TreeKey{}
	mut found := false
	if entry.kind == .directory {
		if key := p.nearest_expanded_directory_key(entry.directory.key.section, entry.directory.key.path) {
			directory = key.clone()
			found = true
		}
	} else if entry.kind == .tree_status {
		if rows := p.projected_entries_by_path[entry.entry.repo_path] {
			for row in rows {
				if row.index == index {
					if key := p.nearest_expanded_directory_key(row.section, entry.entry.repo_path) {
						directory = key.clone()
						found = true
					}
					break
				}
			}
		}
	}
	if !found {
		p.select_previous(mut cx)
		return
	}
	p.toggle_directory(&directory, mut cx)
	if target := p.directory_entry_index(&directory) {
		p.selected_entry = target
		p.scroll_to_selected_entry(mut cx)
	}
}

pub fn (mut p GitPanel) select_first(mut cx PanelContext) {
	indices := if p.view_mode.is_tree {
		p.view_mode.state.logical_indices.clone()
	} else {
		p.visible_flat_entry_indices()
	}
	for index in indices {
		if index >= 0 && index < p.entries.len && p.entries[index].is_selectable() {
			p.mark_range_gesture = none
			p.selected_entry = index
			p.scroll_to_selected_entry(mut cx)
			return
		}
	}
}

pub fn (mut p GitPanel) select_previous(mut cx PanelContext) {
	if p.active_tab == .history {
		p.select_previous_history_entry(mut cx)
		return
	}
	p.move_selection(-1, mut cx)
}

pub fn (mut p GitPanel) select_next(mut cx PanelContext) {
	if p.active_tab == .history {
		p.select_next_history_entry(mut cx)
		return
	}
	p.move_selection(1, mut cx)
}

fn (mut p GitPanel) move_selection(direction int, mut cx PanelContext) {
	if p.entries.len == 0 { return }
	selected := p.selected_entry or { return }
	mut indices := []int{}
	if p.view_mode.is_tree {
		indices = p.view_mode.state.logical_indices.clone()
	} else {
		for i in 0 .. p.entries.len { indices << i }
	}
	position := indices.index(selected)
	if position < 0 || (direction > 0 && position >= indices.len - 1) { return }
	mut target_position := if position + direction < 0 { 0 } else { position + direction }
	if direction < 0 && selected == 0 && indices[target_position] == 0 { return }
	mut candidate := ?int(none)
	for target_position >= 0 && target_position < indices.len {
		index := indices[target_position]
		if index >= 0 && index < p.entries.len && p.entries[index].is_selectable() {
			candidate = index
			break
		}
		target_position += direction
	}
	if cx.shift {
		p.apply_range_gesture(selected, candidate or { selected })
	} else {
		p.mark_range_gesture = none
	}
	if target := candidate {
		p.selected_entry = target
		p.scroll_to_selected_entry(mut cx)
	}
}

pub fn (mut p GitPanel) select_last(mut cx PanelContext) {
	if p.entries.len > 0 {
		p.mark_range_gesture = none
		p.selected_entry = p.entries.len - 1
	}
	mut indices := []int{}
	if p.view_mode.is_tree {
		indices = p.view_mode.state.logical_indices.clone()
	} else {
		for i in 0 .. p.entries.len { indices << i }
	}
	for j := indices.len - 1; j >= 0; j-- {
		index := indices[j]
		if index >= 0 && index < p.entries.len && p.entries[index].is_selectable() {
			p.selected_entry = index
			p.scroll_to_selected_entry(mut cx)
			return
		}
	}
}

// Move only an existing diff view. Deployment of a new view is a separate action.
pub fn (mut p GitPanel) move_diff_to_entry(mut cx PanelContext) {
	if p.is_branch_mode() {
		p.move_branch_diff_to_entry(mut cx)
		return
	}
	if !p.workspace.alive { return }
	index := p.selected_entry or { return }
	entry := p.get_selected_entry() or { return }
	status := entry.status_entry() or { return }
	target := GitPanel.diff_target_for_section(p.section_for_entry_index(index))
	cx.emit(HostEffect{ kind: 'move_existing_diff', paths: [status.repo_path.clone()], text: target.str() })
}

pub fn (mut p GitPanel) first_entry(mut cx PanelContext) {
	p.select_first(mut cx)
	p.move_diff_to_entry(mut cx)
}

pub fn (mut p GitPanel) last_entry(mut cx PanelContext) {
	p.select_last(mut cx)
	p.move_diff_to_entry(mut cx)
}

pub fn (mut p GitPanel) next_entry(mut cx PanelContext) {
	p.select_next(mut cx)
	p.move_diff_to_entry(mut cx)
}

pub fn (mut p GitPanel) previous_entry(mut cx PanelContext) {
	p.select_previous(mut cx)
	p.move_diff_to_entry(mut cx)
}

pub fn (mut p GitPanel) focus_editor(mut cx PanelContext) {
	if p.active_repository == none { return }
	p.set_active_tab(.changes, mut cx)
	if p.commit_editor_collapsed { p.toggle_commit_editor(mut cx) }
	cx.focused_handle = p.commit_editor.focus_handle
	cx.emit(HostEffect{ kind: 'focus', request_id: p.commit_editor.focus_handle })
	cx.notify()
}

pub fn (mut p GitPanel) select_first_entry_if_none(mut cx PanelContext) {
	// Branch mode can list files without uncommitted changes.
	if p.entries.len > 0 && p.selected_entry == none { p.select_first(mut cx) }
}

pub fn (mut p GitPanel) select_last_entry_if_out_of_bounds(mut cx PanelContext) {
	if index := p.selected_entry {
		if index >= p.entries.len { p.select_last(mut cx) }
	}
}

pub fn (mut p GitPanel) focus_changes_list(mut cx PanelContext) {
	cx.focused_handle = p.focus_handle
	cx.emit(HostEffect{ kind: 'focus', request_id: p.focus_handle })
	p.select_first_entry_if_none(mut cx)
}
