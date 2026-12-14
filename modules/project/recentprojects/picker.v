// SPDX-License-Identifier: GPL-3.0-or-later
module recentprojects

import encoding.utf8

// Rust trim_start uses Unicode White_Space, while V trim_space_left is ASCII.
pub fn trim_query(query &string) string {
	mut offset := 0
	for r in query.runes() {
		if !utf8.is_space(r) { break }
		offset += r.str().len
	}
	return (*query)[offset..].clone()
}

pub fn get_branch_for_worktree(host &Host, worktree &WorktreeSnapshot, repositories &[]RepositorySnapshot) Text {
	core := host.core.get()
	mut longest := -1
	mut selected := -1
	for i, repo in repositories {
		if repo.path.raw == worktree.path.raw || core.api.path_starts_with(core.id, &worktree.path, &repo.path) {
			// Iterator.max_by_key chooses the last item on a tie.
			if repo.path.native_len >= longest {
				longest = repo.path.native_len
				selected = i
			}
		}
	}
	if selected < 0 { return Text{} }
	return repositories[selected].branch.clone()
}

pub fn get_open_folders(host &Host, workspace &WorkspaceSnapshot) ![]OpenFolderEntry {
	if workspace.worktrees.len <= 1 { return []OpenFolderEntry{} }
	core := host.core.get()
	mut active := ?u64(none)
	if repo_index := workspace.active_repository {
		if repo_index >= 0 && repo_index < workspace.repositories.len {
			repo := &workspace.repositories[repo_index]
			for worktree in workspace.worktrees {
				if worktree.path.raw == repo.path.raw || core.api.path_starts_with(core.id, &worktree.path, &repo.path) {
					active = worktree.id
					break
				}
			}
		}
	} else {
		active = workspace.worktrees[0].id
	}
	mut all_paths := []Path{}
	for worktree in workspace.worktrees { all_paths << worktree.path.clone() }
	all_paths.sort(a.raw < b.raw)
	mut unique := []Path{}
	for p in all_paths {
		if unique.len == 0 || unique[unique.len - 1].raw != p.raw { unique << p.clone() }
	}
	details := core.api.disambiguation_details(core.id, &unique)!
	if details.len != unique.len {
		return error('disambiguation helper returned a mismatched detail count')
	}
	mut detail_by_path := map[string]int{}
	for i, p in unique { detail_by_path[p.raw.clone()] = details[i] }
	mut entries := []OpenFolderEntry{}
	for worktree in workspace.worktrees {
		detail := detail_by_path[worktree.path.raw] or { 0 }
		name := core.api.path_suffix(core.id, &worktree.path, detail)!
		entries << OpenFolderEntry{
			worktree_id: worktree.id
			name:        name
			path:        worktree.path.clone()
			branch:      get_branch_for_worktree(host, &worktree, &workspace.repositories)
			is_active:   active == ?u64(worktree.id)
			connection:  workspace.connection.clone()
		}
	}
	// stable sort_by_key preserves worktree order for equal lower-case names.
	mut keyed := []SortedFolder{}
	for i, entry in entries {
		keyed << SortedFolder{ entry: entry.clone(), key: core.api.lowercase(core.id, &entry.name)!, original: i }
	}
	keyed.sort_with_compare(compare_sorted_folder)
	mut result := []OpenFolderEntry{}
	for item in keyed { result << item.entry.clone() }
	return result
}

struct SortedFolder {
	entry    OpenFolderEntry
	key      string
	original int
}

pub fn (delegate &RecentProjectsDelegate) entry_is_remote_project(entry &ProjectPickerEntry) bool {
	match entry.kind {
		.header { return false }
		.open_folder {
			return entry.index >= 0 && entry.index < delegate.open_folders.len && delegate.open_folders[entry.index].connection.kind != .local
		}
		.project_group {
			i := entry.hit.candidate_id
			return i >= 0 && i < delegate.window_project_groups.len && delegate.window_project_groups[i].host.kind != .local
		}
		.recent_project {
			i := entry.hit.candidate_id
			return i >= 0 && i < delegate.workspaces.len && delegate.workspaces[i].connection.kind != .local
		}
	}
}

pub fn (delegate &RecentProjectsDelegate) filtered_entries_include_remote_project() bool {
	for entry in delegate.filtered_entries {
		if delegate.entry_is_remote_project(&entry) { return true }
	}
	return false
}

pub fn (delegate &RecentProjectsDelegate) is_current_workspace(id i64, current &WorkspaceSnapshot) bool {
	return current.database_id == ?i64(id)
}

pub fn (delegate &RecentProjectsDelegate) is_active_project_group(key &ProjectGroupKey, current &WorkspaceSnapshot) bool {
	return current.project_group_key == *key
}

pub fn (delegate &RecentProjectsDelegate) is_in_current_window_groups(workspace &RecentWorkspace) bool {
	key := workspace.project_group_key()
	for group in delegate.window_project_groups { if group.matches_identity(&key) { return true } }
	return false
}

pub fn (delegate &RecentProjectsDelegate) is_open_folder(workspace &RecentWorkspace) bool {
	for p in workspace.paths {
		for folder in delegate.open_folders {
			if p.raw == folder.path.raw && workspace.connection.kind == folder.connection.kind && workspace.connection.identity == folder.connection.identity {
				return true
			}
		}
	}
	return false
}

pub fn (delegate &RecentProjectsDelegate) is_valid_recent_candidate(workspace &RecentWorkspace, current &WorkspaceSnapshot) bool {
	return !delegate.is_current_workspace(workspace.workspace_id, current) && !delegate.is_in_current_window_groups(workspace) && !delegate.is_open_folder(workspace)
}

pub fn (delegate &RecentProjectsDelegate) path_style_for_project_group(host &Host, key &ProjectGroupKey) PathStyle {
	core := host.core.get()
	local := core.api.local_path_style(core.id)
	if key.host.kind == .local { return local }
	// Prefer a loaded workspace's live connection, then persisted style for a
	// restored group that has not connected, then the local platform's style.
	if style := core.api.live_path_style(core.id, key) { return style }
	for workspace in delegate.workspaces {
		other := workspace.project_group_key()
		if key.matches_identity(&other) { return workspace.path_style or { local } }
	}
	return local
}

fn combined_paths(paths &[]Path) string {
	mut text := ''
	for p in paths { text += p.compact }
	return text
}

pub fn (mut delegate RecentProjectsDelegate) update_matches(host &Host, query string, current &WorkspaceSnapshot) ! {
	trimmed := trim_query(&query)
	core := host.core.get()
	empty := trimmed.len == 0
	mut folders := []Candidate{}
	for i, folder in delegate.open_folders {
		folders << Candidate{ id: i, text: folder.name.clone() }
	}
	folder_matches := if folders.len == 0 {
		[]StringMatch{}
	} else {
		core.api.fuzzy_match(core.id, &folders, &trimmed, 100)!
	}
	mut groups := []Candidate{}
	for i, key in delegate.window_project_groups {
		groups << Candidate{ id: i, text: combined_paths(&key.ordered_paths) }
	}
	group_matches := core.api.fuzzy_match(core.id, &groups, &trimmed, 100)!
	// Build recent candidates only after excluding the current workspace,
	// sibling project identities, and already-open folders on the same host.
	mut recent := []Candidate{}
	for i, workspace in delegate.workspaces {
		if delegate.is_valid_recent_candidate(&workspace, current) {
			recent << Candidate{ id: i, text: combined_paths(&workspace.ordered_identity_paths) }
		}
	}
	recent_matches := core.api.fuzzy_match(core.id, &recent, &trimmed, 100)!
	mut entries := []ProjectPickerEntry{}
	if delegate.open_folders.len > 0 {
		if empty || folder_matches.len > 0 {
			entries << ProjectPickerEntry{ kind: .header, title: 'Current Folders' }
			if empty {
				for i in 0 .. delegate.open_folders.len {
					entries << ProjectPickerEntry{ kind: .open_folder, index: i }
				}
			} else {
				for hit in folder_matches {
					entries << ProjectPickerEntry{ kind: .open_folder, index: hit.candidate_id, hit: hit.clone() }
				}
			}
		}
	}
	if (empty && groups.len > 0) || (!empty && group_matches.len > 0) {
		entries << ProjectPickerEntry{ kind: .header, title: 'This Window' }
		if empty {
			for i in 0 .. delegate.window_project_groups.len {
				entries << ProjectPickerEntry{ kind: .project_group, hit: StringMatch{ candidate_id: i } }
			}
		} else {
			for hit in group_matches {
				entries << ProjectPickerEntry{ kind: .project_group, hit: hit.clone() }
			}
		}
	}
	if (empty && recent.len > 0) || (!empty && recent_matches.len > 0) {
		entries << ProjectPickerEntry{ kind: .header, title: 'Recent Projects' }
		if empty {
			for candidate in recent {
				entries << ProjectPickerEntry{ kind: .recent_project, hit: StringMatch{ candidate_id: candidate.id } }
			}
		} else {
			for hit in recent_matches {
				entries << ProjectPickerEntry{ kind: .recent_project, hit: hit.clone() }
			}
		}
	}
	delegate.query = query
	delegate.filtered_entries = entries
	if delegate.snap_selection_to_first_non_header_match {
		delegate.selected = 0
		for i, entry in delegate.filtered_entries {
			if entry.kind != .header {
				delegate.selected = i
				break
			}
		}
	}
	delegate.snap_selection_to_first_non_header_match = true
}

// Choose the nearest entry in the deleted row's section, preferring the previous
// row when pinned to the bottom. Fall back to another selectable entry, never a
// header; returning none preserves the existing selection in an empty picker.
pub fn (delegate &RecentProjectsDelegate) replacement_index_after_deletion(deleted int, prefer_previous bool, section EntryKind) ?int {
	for same_section in [true, false] {
		mut next := ?int(none)
		mut previous := ?int(none)
		for i, entry in delegate.filtered_entries {
			matches := if same_section {
				entry.kind == section
			} else {
				is_selectable_entry(&entry)
			}
			if !matches { continue }
			if i < deleted {
				previous = i
			} else if next == none {
				next = i
			}
		}
		if prefer_previous {
			if index := previous { return index }
			if index := next { return index }
		} else {
			if index := next { return index }
			if index := previous { return index }
		}
	}
	return none
}

pub fn (mut delegate RecentProjectsDelegate) update_picker_after_recent_project_deletion(host &Host, deleted int, workspaces []RecentWorkspace, current &WorkspaceSnapshot, scrolled_to_end bool, picker_id u64) ! {
	delegate.set_workspaces(workspaces)
	delegate.snap_selection_to_first_non_header_match = false
	query := delegate.query.clone()
	delegate.update_matches(host, query, current)!
	notice(host, Notice{ kind: .preserve_scroll, target: picker_id })!
	if index := delegate.replacement_index_after_deletion(deleted, scrolled_to_end, .recent_project) {
		delegate.selected = index
		notice(host, Notice{ kind: .select_index, target: picker_id, value: u64(index) })!
	}
}

// Compute the highlighted file name and full path. Match offsets are byte offsets
// into the concatenation of compact path texts; they are not rune indices.
pub fn highlights_for_path(path_text &string, style PathStyle, positions &[]int, start_offset int) PathHighlights {
	mut path_positions := []int{}
	// Select positions inside this path and rebase them to its first byte.
	for position in *positions {
		if position < start_offset { continue }
		if position >= start_offset + path_text.len { break }
		path_positions << position - start_offset
	}
	name := file_name(path_text, style)
	mut name_positions := []int{}
	mut name_text := path_text.clone()
	if name.present {
		if start := path_text.last_index(name.value) {
			name_text = name.value.clone()
			// Subset again to the file name and rebase its highlight offsets.
			for position in path_positions {
				if position < start { continue }
				if position >= start + name.value.len { break }
				name_positions << position - start
			}
		} else {
			name_positions = path_positions.clone()
		}
	} else {
		name_positions = path_positions.clone()
	}
	return PathHighlights{ name: HighlightedMatch{ text: name_text, highlight_positions: name_positions }, path: HighlightedMatch{ text: path_text.clone(), highlight_positions: path_positions } }
}

// PathStyle.file_name semantics: trailing separators and '.' components are
// ignored; roots, drive prefixes, and '..' have no file name. UNC server/share
// prefixes are roots too. Rust's lossless OsStr-to-lossy-string conversion is
// already reflected in path_text by the external Path snapshot adapter.
fn file_name(text &string, style PathStyle) Text {
	mut end := text.len
	for end > 0 && is_separator((*text)[end - 1], style) { end-- }
	for end > 0 {
		mut start := end
		for start > 0 && !is_separator((*text)[start - 1], style) { start-- }
		piece := (*text)[start..end]
		if piece == '.' {
			end = start
			for end > 0 && is_separator((*text)[end - 1], style) { end-- }
			continue
		}
		if piece == '..' { return Text{} }
		if style == .windows {
			if start == 0 && end >= 2 && (*text)[1] == `:` {
				if end == 2 { return Text{} }
				return Text{ present: true, value: (*text)[2..end].clone() }
			}
			if text.len >= 2 && is_separator((*text)[0], style) && is_separator((*text)[1], style) {
				mut separators := 0
				for i in 2 .. start { if is_separator((*text)[i], style) { separators++ } }
				if separators < 2 { return Text{} }
			}
		}
		return Text{ present: true, value: piece.clone() }
	}
	return Text{}
}

fn is_separator(byte u8, style PathStyle) bool {
	return byte == `/` || (style == .windows && byte == `\\`)
}

fn compare_sorted_folder(a &SortedFolder, b &SortedFolder) int {
	if a.key < b.key { return -1 }
	if a.key > b.key { return 1 }
	return a.original - b.original
}
