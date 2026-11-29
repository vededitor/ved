// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

pub fn RepositorySnapshot.empty(id u64, work_directory_abs_path string, repository_dir_abs_path ?string, dot_git_abs_path ?string, common_dir_abs_path ?string, path_style PathStyle) RepositorySnapshot {
	repository_dir := repository_dir_abs_path or { PathStyle.local().join(work_directory_abs_path, '.git') }
	return RepositorySnapshot{
		id:                      id
		work_directory_abs_path: work_directory_abs_path.clone()
		repository_dir_abs_path: repository_dir.clone()
		dot_git_abs_path:        dot_git_abs_path or { PathStyle.local().join(work_directory_abs_path, '.git') }
		common_dir_abs_path:     common_dir_abs_path or { repository_dir.clone() }
		path_style:              path_style
	}
}

fn (snapshot &RepositorySnapshot) update_envelope(project_id u64) UpdateRepository {
	mut conflicts := snapshot.merge.merge_heads_by_conflicted_path.keys()
	conflicts.sort()
	return UpdateRepository{
		project_id:              project_id
		id:                      snapshot.id
		abs_path:                snapshot.work_directory_abs_path.clone()
		branch_summary:          if branch := snapshot.branch {
			?ProtoBranch(branch_to_proto(&branch))
		} else {
			none
		}
		branch_list:             snapshot.branch_list.map(branch_to_proto(&it))
		branch_list_error:       snapshot.branch_list_error
		remote_default_branch:   snapshot.remote_default_branch
		head_commit_details:     if commit := snapshot.head_commit {
			?ProtoCommitDetails(commit_details_to_proto(&commit))
		} else {
			none
		}
		current_merge_conflicts: conflicts
		merge_message:           snapshot.merge.message
		scan_id:                 snapshot.scan_id
		is_last_update:          true
		stash_entries:           snapshot.stash_entries.entries.map(stash_to_proto(&it))
		remote_upstream_url:     snapshot.remote_upstream_url
		remote_origin_url:       snapshot.remote_origin_url
		repository_dir_abs_path: snapshot.repository_dir_abs_path.clone()
		common_dir_abs_path:     snapshot.common_dir_abs_path.clone()
		linked_worktrees:        snapshot.linked_worktrees.map(worktree_to_proto(&it))
	}
}

pub fn (snapshot &RepositorySnapshot) initial_update(project_id u64) UpdateRepository {
	mut result := snapshot.update_envelope(project_id)
	result.entry_ids = [snapshot.id]
	result.updated_statuses = snapshot.statuses_by_path.map(it.to_proto())
	return result
}

pub fn (snapshot &RepositorySnapshot) build_update(old &RepositorySnapshot, project_id u64) UpdateRepository {
	mut result := snapshot.update_envelope(project_id)
	mut ni := 0
	mut oi := 0
	// SumTree order is the repo-path order. In particular, the source compares
	// total diff_stat here, not the separately staged/unstaged stat fields.
	for ni < snapshot.statuses_by_path.len || oi < old.statuses_by_path.len {
		if ni >= snapshot.statuses_by_path.len {
			result.removed_statuses << old.statuses_by_path[oi].repo_path.clone()
			oi++
			continue
		}
		if oi >= old.statuses_by_path.len {
			result.updated_statuses << snapshot.statuses_by_path[ni].to_proto()
			ni++
			continue
		}
		new_entry := &snapshot.statuses_by_path[ni]
		old_entry := &old.statuses_by_path[oi]
		if new_entry.repo_path < old_entry.repo_path {
			result.updated_statuses << new_entry.to_proto()
			ni++
		} else if new_entry.repo_path == old_entry.repo_path {
			if new_entry.status != old_entry.status || new_entry.diff_stat != old_entry.diff_stat {
				result.updated_statuses << new_entry.to_proto()
			}
			ni++
			oi++
		} else {
			result.removed_statuses << old_entry.repo_path.clone()
			oi++
		}
	}
	return result
}

// Linked worktrees backed by a bare repository do not have a main worktree.
pub fn (snapshot &RepositorySnapshot) main_worktree_abs_path() ?string {
	if snapshot.is_linked_worktree() {
		if snapshot.path_style.file_name(snapshot.common_dir_abs_path) == ?string('.git') {
			return snapshot.path_style.parent(snapshot.common_dir_abs_path)
		}
		return none
	}
	return snapshot.work_directory_abs_path.clone()
}

pub fn (snapshot &RepositorySnapshot) linked_worktree_anchor_path() string {
	return snapshot.main_worktree_abs_path() or { repo_identity_path(snapshot.common_dir_abs_path, snapshot.path_style) }
}

pub fn (snapshot &RepositorySnapshot) path_for_new_linked_worktree(name string, setting string) !string {
	if snapshot.path_style.has_root(name) {
		return error('worktree name must not contain a root directory component')
	}
	anchor := snapshot.linked_worktree_anchor_path()
	project_name := snapshot.path_style.file_name(anchor.clone()) or { return error('git repo must have a directory name') }
	directory := worktrees_directory_for_repo(anchor, setting, snapshot.path_style)!
	worktree_directory := snapshot.path_style.normalize_lexically(snapshot.path_style.join(directory, name))
	if !snapshot.path_style.starts_with(worktree_directory.clone(), directory.clone()) {
		return error('Worktree name ${name} resolves to ${worktree_directory}, which is outside the configured worktree directory ${directory}')
	}
	return snapshot.path_style.join(worktree_directory, project_name)
}

pub fn (snapshot &RepositorySnapshot) is_linked_worktree() bool {
	return snapshot.repository_dir_abs_path != snapshot.common_dir_abs_path
}

pub fn (snapshot &RepositorySnapshot) linked_worktrees() []GitWorktree {
	return snapshot.linked_worktrees.clone()
}

pub fn (snapshot &RepositorySnapshot) status() []StatusEntry {
	return snapshot.statuses_by_path.clone()
}

pub fn (snapshot &RepositorySnapshot) status_summary() GitSummary {
	mut result := GitSummary{}
	for entry in snapshot.statuses_by_path { result.add(entry.status.summary()) }
	return result
}

pub fn (snapshot &RepositorySnapshot) status_for_path(path string) ?StatusEntry {
	for entry in snapshot.statuses_by_path { if entry.repo_path == path { return entry.clone() } }
	return none
}

pub fn (snapshot &RepositorySnapshot) diff_stat_for_path(path string) ?DiffStat {
	entry := snapshot.status_for_path(path) or { return none }
	return entry.diff_stat
}

pub fn (snapshot &RepositorySnapshot) abs_path_to_repo_path(path string) ?string {
	return RepositorySnapshot.abs_path_to_repo_path_inner(snapshot.work_directory_abs_path, path, snapshot.path_style)
}

pub fn (snapshot &RepositorySnapshot) repo_path_to_abs_path(path string) string {
	return snapshot.path_style.join(snapshot.work_directory_abs_path, if snapshot.path_style == .windows {
		path.replace('/', '\\')
	} else {
		path
	})
}

pub fn RepositorySnapshot.abs_path_to_repo_path_inner(work_directory string, path string, style PathStyle) ?string {
	relative := style.strip_prefix(path, work_directory) or { return none }
	return repo_path_from_native(relative, style) or { return none }
}

pub fn (snapshot &RepositorySnapshot) had_conflict_on_last_merge_head_change(path string) bool {
	return path in snapshot.merge.merge_heads_by_conflicted_path
}

pub fn (snapshot &RepositorySnapshot) has_conflict(path string) bool {
	if snapshot.had_conflict_on_last_merge_head_change(path) { return true }
	entry := snapshot.status_for_path(path) or { return false }
	return entry.status.is_conflicted()
}

pub fn (snapshot &RepositorySnapshot) display_name() string {
	// Source uses the host Path here, rather than the remote path-style field.
	return PathStyle.local().file_name(snapshot.work_directory_abs_path) or { '' }
}

fn path_label(components []string, detail int, style PathStyle) string {
	count := if detail + 1 < components.len { detail + 1 } else { components.len }
	mut selected := components[..count].clone()
	selected.reverse_in_place()
	return selected.join(style.primary_separator())
}

pub fn disambiguated_display_names(paths []string, style PathStyle) []string {
	mut components := [][]string{}
	for path in paths {
		clean := if style == .windows { path.replace('\\', '/') } else { path.clone() }
		mut parts := clean.split('/').filter(it !in ['', '.', '..'])
		if style == .windows && parts.len > 0 && parts[0].ends_with(':') { parts.delete(0) }
		parts.reverse_in_place()
		components << if parts.len == 0 { [path.clone()] } else { parts.clone() }
	}
	mut details := []int{len: components.len}
	mut current := components.map(path_label(it, 0, style))
	// This is the pinned compute_disambiguation_details support algorithm:
	// once a label cannot grow, skip it so identical full paths terminate.
	for {
		mut groups := map[string][]int{}
		for i, parts in components {
			if details[i] > 0 {
				next := path_label(parts, details[i], style)
				if next == current[i] { continue }
				current[i] = next.clone()
			}
			groups[current[i]] << i
		}
		mut collided := false
		for _, indices in groups {
			if indices.len > 1 {
				collided = true
				for i in indices { details[i]++ }
			}
		}
		if !collided { break }
	}
	return current.clone()
}

// merge_message/revparse_batch are native backend requests owned by the
// repository's scan continuation. This applies their actual joined results.
pub fn (mut merge MergeDetails) update(input MergeDetailsInput, current_conflicted_paths []string) bool {
	merge.message = input.message
	heads := if input.heads_failure != none { []OptionalString{} } else { input.heads.clone() }
	mut changed := false
	for path in current_conflicted_paths {
		if path !in merge.merge_heads_by_conflicted_path {
			changed = true
			merge.merge_heads_by_conflicted_path[path] = heads.clone()
		}
	}
	for path, old_heads in merge.merge_heads_by_conflicted_path.clone() {
		keep := path in current_conflicted_paths || (old_heads == heads && old_heads.any(it.value != none))
		if !keep {
			changed = true
			merge.merge_heads_by_conflicted_path.delete(path)
		}
	}
	return changed
}
