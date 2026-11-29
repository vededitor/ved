// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

pub fn (mut p GitPanel) update_visible_entries(mut cx PanelContext) {
	mut selected_change := ?SelectedChange(none)
	if index := p.selected_entry {
		if index >= 0 && index < p.entries.len {
			if entry := p.entries[index].status_entry() {
				selected_change = SelectedChange{ path: entry.repo_path.clone(), section: p.section_for_entry_index(index) }
			}
		}
	}
	bulk := p.bulk_staging_snapshot()
	mut previous_anchor_index := ?int(none)
	if op := p.bulk_staging_snapshot() { previous_anchor_index = p.entry_by_path(op.anchor) }
	p.bulk_staging = none
	new_repo := p.project.active_repository()
	old_id := if repo := p.repository_snapshot() { repo.id } else { u64(0) }
	new_id := p.project.active_repository_id or { u64(0) }
	if old_id != new_id {
		p.active_repository = new_repo
		p.git_access = none
		p.clear_marks()
		p.reset_branch_state(mut cx)
	} else {
		// The host's same-identity snapshot may contain a fresh status scan.
		p.active_repository = new_repo
	}
	p.sync_branch_list(mut cx)
	p.entries.clear()
	p.change_entries.clear()
	p.change_entry_indices.clear()
	p.projected_entries_by_path.clear()
	p.single_staged_entry = none
	p.single_tracked_entry = none
	p.conflicted_count = 0
	p.conflicted_staged_count = 0
	p.changes_count = 0
	p.diff_stat_total = DiffStat{}
	p.new_count = 0
	p.tracked_count = 0
	p.new_staged_count = 0
	p.tracked_staged_count = 0
	p.entry_count = 0
	p.section_file_counts.clear()
	p.max_width_item_index = none
	group := cx.settings.group_by
	is_tree := p.view_mode.is_tree
	repo := p.repository_snapshot() or {
		cx.notify()
		return
	}
	if p.git_access == none {
		// Cancellation maps to GitAccess.no. A .git directory owned by another
		// user may prevent creating the Git worker's result receiver entirely.
		cx.emit(HostEffect{ kind: 'repository_access', repo_id: repo.id })
	}
	p.stash_entries = repo.stash_entries.clone()
	mut changed := []GitStatusEntry{}
	mut new_entries := []GitStatusEntry{}
	mut conflicts := []GitStatusEntry{}
	mut staged := []GitStatusEntry{}
	mut unstaged := []GitStatusEntry{}
	mut tracked := []GitStatusEntry{}
	mut only_staged := ?GitStatusEntry(none)
	mut staged_count := 0
	for status in repo.statuses {
		p.changes_count++
		conflict := repo.had_conflict_on_last_merge_head_change(status.repo_path)
		is_new := status.status.is_created()
		staging := status.status.staging()
		mut reverted := false
		mut unstaged_reverted := false
		if pending := repo.pending_ops[status.repo_path] {
			for op in pending.ops {
				if op.finished && op.git_status == .reverted { reverted = true }
				if op.finished && op.git_status == .reverted_unstaged { unstaged_reverted = true }
			}
		}
		// Hide discarded changes until the next status scan confirms removal.
		if reverted || (unstaged_reverted && !staging.has_staged()) { continue }
		entry := GitStatusEntry{ repo_path: status.repo_path.clone(), status: status.status, staging: staging, diff_stat: status.diff_stat }
		if !conflict && !is_new { tracked << entry.clone() }
		if staging.has_staged() {
			staged_count++
			only_staged = entry.clone()
		}
		if group == .staging && conflict {
			conflicts << entry.clone()
		} else if group == .staging {
			if staging.has_staged() {
				staged << GitStatusEntry{ repo_path: entry.repo_path.clone(), status: entry.status, staging: entry.staging, diff_stat: status.staged_diff_stat }
			}
			if staging.has_unstaged() && !unstaged_reverted {
				unstaged << GitStatusEntry{ repo_path: entry.repo_path.clone(), status: entry.status, staging: entry.staging, diff_stat: status.unstaged_diff_stat }
			}
		} else if group == .status && conflict {
			conflicts << entry.clone()
		} else if group == .status && is_new {
			new_entries << entry.clone()
		} else {
			changed << entry.clone()
		}
	}
	if conflicts.len == 0 {
		if staged_count == 1 {
			if entry := only_staged {
				if ops := repo.pending_ops[entry.repo_path] {
					if ops.staged() { p.single_staged_entry = entry.clone() }
				} else {
					p.single_staged_entry = entry.clone()
				}
			}
		} else {
			mut staging_count := 0
			mut only_pending := ?PendingOps(none)
			for _, ops in repo.pending_ops {
				if ops.staging() {
					staging_count++
					only_pending = ops.clone()
				}
			}
			if staging_count == 1 {
				if ops := only_pending {
					if status := repo.status_for_path(ops.repo_path) {
						p.single_staged_entry = GitStatusEntry{ repo_path: ops.repo_path.clone(), status: status.status, staging: .staged, diff_stat: status.diff_stat }
					}
				}
			}
		}
	}
	if tracked.len == 1 { p.single_tracked_entry = tracked[0].clone() }
	is_branch := p.is_branch_mode()
	mut branch_entries := p.branch_status_entries(&cx)
	if !is_tree {
		sort_status_entries(mut conflicts, cx.settings.sort_by)
		sort_status_entries(mut changed, cx.settings.sort_by)
		sort_status_entries(mut new_entries, cx.settings.sort_by)
		sort_status_entries(mut staged, cx.settings.sort_by)
		sort_status_entries(mut unstaged, cx.settings.sort_by)
		sort_status_entries(mut branch_entries, cx.settings.sort_by)
	}
	mut sections := []SectionEntries{}
	if group == .staging {
		sections << SectionEntries{ section: .conflict, entries: conflicts.clone() }
		sections << SectionEntries{ section: .staged, entries: staged.clone() }
		sections << SectionEntries{ section: .unstaged, entries: unstaged.clone() }
	} else {
		sections << SectionEntries{ section: .conflict, entries: conflicts.clone() }
		sections << SectionEntries{ section: .tracked, entries: changed.clone() }
		sections << SectionEntries{ section: .new, entries: new_entries.clone() }
	}
	// Pick the first row in section order for files projected into several rows.
	for section in sections {
		for entry in section.entries {
			if entry.repo_path !in p.change_entry_indices {
				p.change_entry_indices[entry.repo_path] = p.change_entries.len
				p.change_entries << entry.clone()
			}
		}
	}
	if is_branch {
		sections = [SectionEntries{ section: .branch, entries: branch_entries.clone() }]
	}
	mut has_entries := false
	for section in sections {
		if section.entries.len > 0 { has_entries = true }
		p.section_file_counts[section.section] = section.entries.len
	}
	mut seen_dirs := map[string]bool{}
	mut max_width := 0
	p.view_mode.state.logical_indices.clear()
	p.view_mode.state.directory_descendants.clear()
	for section in sections {
		// Staged and Unstaged headers stay pinned while anything is present,
		// keeping layout stable while files are staged and unstaged.
		show_empty := group == .staging && has_entries && section.section in [.staged, .unstaged]
		if section.entries.len == 0 && !show_empty { continue }
		has_header := section.section != .branch && (section.section != .tracked || group != .none)
		collapsed := has_header && section.section in p.collapsed_sections
		if has_header {
			max_width = p.push_projected_entry(GitListEntry{ kind: .header, header: GitHeaderEntry{ header: section.section }, section: section.section }, section.section, true, is_tree, max_width)
		}
		if section.entries.len == 0 {
			max_width = p.push_projected_entry(GitListEntry{ kind: .empty_section, section: section.section }, section.section, !collapsed, is_tree, max_width)
		}
		if is_tree {
			rows := p.view_mode.state.build_tree_entries(section.section, section.entries.clone(), mut seen_dirs)
			for row in rows {
				max_width = p.push_projected_entry(row.entry.clone(), section.section, row.visible && !collapsed, true, max_width)
			}
		} else {
			for entry in section.entries {
				max_width = p.push_projected_entry(GitListEntry{ kind: .status, entry: entry.clone(), section: section.section }, section.section, true, false, max_width)
			}
		}
	}
	if is_tree {
		for key in p.view_mode.state.expanded_dirs.keys() {
			if key !in seen_dirs { p.view_mode.state.expanded_dirs.delete(key) }
		}
		p.tree_expanded_dirs = p.view_mode.state.expanded_dirs.clone()
	}
	p.update_counts(&repo)
	if !is_branch {
		if op := bulk {
			if op.repo_id == repo.id {
				new_index := p.entry_by_path(op.anchor)
				if new_index == previous_anchor_index {
					if index := new_index {
						if status := p.entries[index].status_entry() {
							if GitPanel.stage_status_for_entry(&status, &repo) == .staged {
								p.bulk_staging = op.clone()
							}
						}
					}
				}
			}
		}
	}
	if is_tree {
		for key in p.marked_directories.keys() {
			if key !in p.view_mode.state.directory_descendants { p.marked_directories.delete(key) }
		}
	} else {
		p.marked_directories.clear()
	}
	mut present := map[string]bool{}
	for i in 0 .. p.entries.len { if key := p.file_row_key(i) { present[key.id()] = true } }
	for key in p.marked_entries.keys() { if key !in present { p.marked_entries.delete(key) } }
	// Reordering invalidates the stored shift gesture anchor index.
	p.mark_range_gesture = none
	if selected := selected_change {
		mut index := ?int(none)
		if section := selected.section {
			index = p.entry_by_path_in_section(selected.path, section)
		}
		if index == none { index = p.entry_by_path(selected.path) }
		p.selected_entry = index
	}
	p.select_first_entry_if_none(mut cx)
	p.select_last_entry_if_out_of_bounds(mut cx)
	p.commit_editor.placeholder = p.suggest_commit_message() or { 'Enter commit message' }
	cx.notify()
}

fn sort_status_entries(mut entries []GitStatusEntry, by GitPanelSortBy) {
	if by == .path {
		entries.sort(a.repo_path < b.repo_path)
		return
	}
	// File-name order uses the full path as a deterministic tie breaker.
	for i in 1 .. entries.len {
		mut j := i
		for j > 0 {
			a := repo_path_filename(entries[j].repo_path)
			b := repo_path_filename(entries[j - 1].repo_path)
			if a > b || (a == b && entries[j].repo_path >= entries[j - 1].repo_path) { break }
			entries[j], entries[j - 1] = entries[j - 1].clone(), entries[j].clone()
			j--
		}
	}
}

fn (mut p GitPanel) push_projected_entry(entry GitListEntry, section Section, visible bool, tree bool, initial_max_width int) int {
	mut max_width := initial_max_width
	if estimate := p.width_estimate_for_list_entry(tree, &entry, p.project.path_style) {
		if estimate > max_width {
			max_width = estimate
			p.max_width_item_index = p.entries.len
		}
	}
	if status := entry.status_entry() {
		mut projected := p.projected_entries_by_path[status.repo_path] or { []ProjectedChangeEntry{} }
		projected << ProjectedChangeEntry{ section: section, index: p.entries.len }
		p.projected_entries_by_path[status.repo_path] = projected.clone()
	}
	if tree && visible { p.view_mode.state.logical_indices << p.entries.len }
	p.entries << entry.clone()
	return max_width
}

pub fn (mut p GitPanel) complete_repository_access(repo_id u64, access ?GitAccess) {
	if repo := p.repository_snapshot() {
		if repo.id == repo_id { p.git_access = access or { GitAccess.no } }
	}
}

pub fn (p &GitPanel) header_state(section Section) ToggleState {
	staged, count := match section {
		.new { p.new_staged_count, p.new_count }
		.tracked { p.tracked_staged_count, p.tracked_count }
		.conflict { p.conflicted_staged_count, p.conflicted_count }
		.staged { p.entry_count, p.entry_count }
		.unstaged { 0, p.entry_count }
		.branch { 0, 0 }
	}
	if staged == 0 { return .unselected }
	if staged == count { return .selected }
	return .indeterminate
}

pub fn (p &GitPanel) section_for_entry_index(index int) ?Section {
	if index < 0 || index >= p.entries.len { return none }
	for i := index; i >= 0; i-- {
		if p.entries[i].kind == .header { return p.entries[i].header.header }
	}
	return none
}

pub fn (p &GitPanel) visible_flat_entry_indices() []int {
	mut result := []int{}
	mut section := ?Section(none)
	for i, entry in p.entries {
		if entry.kind == .header {
			section = entry.header.header
			result << i
			continue
		}
		if current := section {
			if current in p.collapsed_sections { continue }
		}
		result << i
	}
	return result
}

pub fn (mut p GitPanel) toggle_section_collapsed(section Section, mut cx PanelContext) {
	if section in p.collapsed_sections {
		p.collapsed_sections.delete(section)
	} else {
		p.collapsed_sections[section] = true
	}
	p.update_visible_entries(mut cx)
}

pub fn (p &GitPanel) stage_intent_for_entry_index(index int) StageIntent {
	if section := p.section_for_entry_index(index) { return StageIntent.for_section(section) }
	return .toggle
}

// Fully staged conflicts are locked against toggling: rebuilding HEAD cannot
// restore the unmerged base/ours/theirs stages. Explicit UnstageFile remains the
// escape hatch, rather than pretending that this operation is reversible.
pub fn (p &GitPanel) is_resolved_conflict(index int) bool {
	section := p.section_for_entry_index(index) or { return false }
	if section != .conflict || index < 0 || index >= p.entries.len { return false }
	repo := p.repository_snapshot() or { return false }
	entry := p.entries[index].clone()
	if entry.kind == .directory {
		return p.stage_status_for_directory(&entry.directory, &repo) == .staged
	}
	status := entry.status_entry() or { return false }
	return GitPanel.stage_status_for_entry(&status, &repo) == .staged
}

pub fn GitPanel.diff_target_for_section(section ?Section) DiffTarget {
	if value := section {
		if value == .staged { return .staged }
		if value == .unstaged { return .unstaged }
	}
	return .uncommitted
}

pub fn (mut p GitPanel) update_counts(repo &Repository) {
	p.show_placeholders = false
	p.conflicted_count = 0
	p.conflicted_staged_count = 0
	p.new_count = 0
	p.tracked_count = 0
	p.new_staged_count = 0
	p.tracked_staged_count = 0
	p.entry_count = 0
	p.diff_stat_total = DiffStat{}
	for entry in p.change_entries {
		p.entry_count++
		if stat := entry.diff_stat {
			p.diff_stat_total.added = saturating_count_add(p.diff_stat_total.added, stat.added)
			p.diff_stat_total.removed = saturating_count_add(p.diff_stat_total.removed, stat.removed)
		}
		stage := GitPanel.stage_status_for_entry(&entry, repo)
		if repo.had_conflict_on_last_merge_head_change(entry.repo_path) {
			p.conflicted_count++
			if stage.has_staged() { p.conflicted_staged_count++ }
		} else if entry.status.is_created() {
			p.new_count++
			if stage.has_staged() { p.new_staged_count++ }
		} else {
			p.tracked_count++
			if stage.has_staged() { p.tracked_staged_count++ }
		}
	}
}

fn saturating_count_add(a int, b int) int {
	if b > 0 && a > 2147483647 - b { return 2147483647 }
	return a + b
}

pub fn (p &GitPanel) has_staged_changes() bool {
	return p.tracked_staged_count > 0 || p.new_staged_count > 0 || p.conflicted_staged_count > 0
}

pub fn (p &GitPanel) has_unstaged_changes() bool {
	for entry in p.change_entries { if entry.staging.has_unstaged() { return true } }
	return false
}

pub fn (p &GitPanel) primary_changes_action_stages() bool {
	return p.entry_count == 0 || p.has_unstaged_changes()
}

pub fn (p &GitPanel) has_tracked_changes() bool { return p.tracked_count > 0 }

pub fn (p &GitPanel) has_staged_tracked_changes() bool {
	return GitPanel.contains_staged_tracked_entry(p.change_entries)
}

pub fn (p &GitPanel) has_unstaged_conflicts() bool {
	for entry in p.change_entries {
		if entry.status.is_conflicted() && entry.staging.has_unstaged() { return true }
	}
	return false
}
