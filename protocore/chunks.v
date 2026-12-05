// SPDX-License-Identifier: GPL-3.0-or-later
module protocore

pub const max_worktree_update_max_chunk_size = 256

pub struct WorktreeChunks {
mut:
	message UpdateWorktree
	done    bool
	limit   int = max_worktree_update_max_chunk_size
}

pub fn split_worktree_update(message UpdateWorktree) WorktreeChunks {
	return WorktreeChunks{ message: message }
}

// The Rust test-support feature sets the same constant to two.
pub fn split_worktree_update_for_test(message UpdateWorktree) WorktreeChunks {
	return WorktreeChunks{ message: message, limit: 2 }
}

pub fn (mut chunks WorktreeChunks) next() ?UpdateWorktree {
	if chunks.done { return none }
	mut entries := []Entry{}
	for entries.len < chunks.limit && chunks.message.updated_entries.len > 0 {
		entries << chunks.message.updated_entries.pop_left()
	}
	mut removed := []u64{}
	for removed.len < chunks.limit && chunks.message.removed_entries.len > 0 {
		removed << chunks.message.removed_entries.pop_left()
	}
	mut repositories := []RepositoryEntry{}
	mut budget := chunks.limit
	for chunks.message.updated_repositories.len > 0 {
		mut repository := chunks.message.updated_repositories.pop_left()
		updated_limit := if repository.updated_statuses.len < budget {
			repository.updated_statuses.len
		} else {
			budget
		}
		removed_limit := if repository.removed_statuses.len < budget {
			repository.removed_statuses.len
		} else {
			budget
		}
		mut statuses := []StatusEntry{}
		for _ in 0 .. updated_limit { statuses << repository.updated_statuses.pop_left() }
		mut removed_statuses := []string{}
		for _ in 0 .. removed_limit { removed_statuses << repository.removed_statuses.pop_left() }
		repositories << RepositoryEntry{ repository_id: repository.repository_id, branch_summary: clone_optional(repository.branch_summary), current_merge_conflicts: repository.current_merge_conflicts.clone(), updated_statuses: statuses, removed_statuses: removed_statuses }
		if repository.updated_statuses.len > 0 || repository.removed_statuses.len > 0 {
			chunks.message.updated_repositories.insert(0, repository)
		}
		used := updated_limit + removed_limit
		budget = if used >= budget { 0 } else { budget - used }
		if budget == 0 { break }
	}
	chunks.done = chunks.message.updated_entries.len == 0 && chunks.message.removed_entries.len == 0 && chunks.message.updated_repositories.len == 0
	mut removed_repositories := []u64{}
	if chunks.done {
		for chunks.message.removed_repositories.len > 0 {
			removed_repositories << chunks.message.removed_repositories.pop_left()
		}
	}
	return UpdateWorktree{ project_id: chunks.message.project_id, worktree_id: chunks.message.worktree_id, root_name: chunks.message.root_name.clone(), abs_path: chunks.message.abs_path.clone(), root_repo_common_dir: clone_optional(chunks.message.root_repo_common_dir), root_repo_is_linked_worktree: chunks.message.root_repo_is_linked_worktree, scan_id: chunks.message.scan_id, is_last_update: chunks.done && chunks.message.is_last_update, updated_entries: entries, removed_entries: removed, updated_repositories: repositories, removed_repositories: removed_repositories }
}

pub struct RepositoryChunks {
mut:
	message UpdateRepository
	done    bool
	limit   int = max_worktree_update_max_chunk_size
}

pub fn split_repository_update(message UpdateRepository) RepositoryChunks {
	return RepositoryChunks{ message: message }
}

pub fn split_repository_update_for_test(message UpdateRepository) RepositoryChunks {
	return RepositoryChunks{ message: message, limit: 2 }
}

pub fn (mut chunks RepositoryChunks) next() ?UpdateRepository {
	if chunks.done { return none }
	mut statuses := []StatusEntry{}
	for statuses.len < chunks.limit && chunks.message.updated_statuses.len > 0 {
		statuses << chunks.message.updated_statuses.pop_left()
	}
	mut removed := []string{}
	for removed.len < chunks.limit && chunks.message.removed_statuses.len > 0 {
		removed << chunks.message.removed_statuses.pop_left()
	}
	chunks.done = statuses.len == 0 && removed.len == 0
	mut branches := []Branch{}
	mut branch_error := ?string(none)
	if chunks.done {
		for chunks.message.branch_list.len > 0 { branches << chunks.message.branch_list.pop_left() }
		branch_error = clone_optional(chunks.message.branch_list_error)
		chunks.message.branch_list_error = none
	}
	return UpdateRepository{ project_id: chunks.message.project_id, id: chunks.message.id, abs_path: chunks.message.abs_path.clone(), entry_ids: chunks.message.entry_ids.clone(), branch_summary: clone_optional(chunks.message.branch_summary), current_merge_conflicts: chunks.message.current_merge_conflicts.clone(), scan_id: chunks.message.scan_id, is_last_update: chunks.done, head_commit_details: clone_optional(chunks.message.head_commit_details), merge_message: clone_optional(chunks.message.merge_message), stash_entries: chunks.message.stash_entries.clone(), remote_upstream_url: clone_optional(chunks.message.remote_upstream_url), remote_origin_url: clone_optional(chunks.message.remote_origin_url), linked_worktrees: chunks.message.linked_worktrees.clone(), repository_dir_abs_path: clone_optional(chunks.message.repository_dir_abs_path), common_dir_abs_path: clone_optional(chunks.message.common_dir_abs_path), remote_default_branch: clone_optional(chunks.message.remote_default_branch), updated_statuses: statuses, removed_statuses: removed, branch_list: branches, branch_list_error: branch_error }
}

fn clone_optional[T](value ?T) ?T {
	if value != none { return value.clone() }
	return none
}
