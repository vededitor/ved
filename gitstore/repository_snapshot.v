// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn (mut repo Repository) apply_remote_update(update UpdateRepository, mut cx GitContext) ! {
	if path := update.repository_dir_abs_path {
		repo.snapshot_data.repository_dir_abs_path = path.clone()
	}
	if path := update.common_dir_abs_path { repo.snapshot_data.common_dir_abs_path = path.clone() }
	new_branch := if branch := update.branch_summary {
		?Branch(proto_to_branch(&branch))
	} else {
		?Branch(none)
	}
	new_head := if head := update.head_commit_details {
		?CommitDetails(proto_to_commit_details(&head))
	} else {
		?CommitDetails(none)
	}
	if repo.snapshot_data.branch != new_branch || repo.snapshot_data.head_commit != new_head {
		repo.emit_repository_event(RepositoryEvent{ kind: .head_changed }, mut cx)
	}
	repo.snapshot_data.branch = new_branch
	repo.snapshot_data.head_commit = new_head
	if update.is_last_update {
		branches := update.branch_list.map(proto_to_branch(&it))
		if repo.snapshot_data.branch_list != branches || repo.snapshot_data.branch_list_error != update.branch_list_error {
			repo.emit_repository_event(RepositoryEvent{ kind: .branch_list_changed }, mut cx)
		}
		repo.snapshot_data.branch_list = branches
		repo.snapshot_data.branch_list_error = update.branch_list_error
	}
	// Downstream projects keep conflicts, not merge-head state. The upstream
	// tracks heads and sends the resulting conflict paths on each update.
	mut heads := map[string][]OptionalString{}
	for path in update.current_merge_conflicts {
		valid := repo_path_from_proto(path) or { continue }
		heads[valid] = []OptionalString{}
	}
	conflicts_changed := repo.snapshot_data.merge.merge_heads_by_conflicted_path != heads
	repo.snapshot_data.merge.merge_heads_by_conflicted_path = heads
	repo.snapshot_data.merge.message = update.merge_message
	mut stash := GitStash{}
	for entry in update.stash_entries { stash.entries << proto_to_stash(&entry) or { continue } }
	if repo.snapshot_data.stash_entries != stash {
		repo.emit_repository_event(RepositoryEvent{ kind: .stash_entries_changed }, mut cx)
	}
	repo.snapshot_data.stash_entries = stash
	worktrees := update.linked_worktrees.map(proto_to_worktree(&it))
	if repo.snapshot_data.linked_worktrees != worktrees {
		repo.emit_repository_event(RepositoryEvent{ kind: .git_worktree_list_changed }, mut cx)
	}
	repo.snapshot_data.linked_worktrees = worktrees
	repo.snapshot_data.remote_upstream_url = update.remote_upstream_url
	repo.snapshot_data.remote_origin_url = update.remote_origin_url
	repo.snapshot_data.remote_default_branch = update.remote_default_branch
	mut removed := []string{}
	for path in update.removed_statuses {
		removed << repo_path_from_proto(path) or {
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			continue
		}
	}
	mut updated := []StatusEntry{}
	for status in update.updated_statuses {
		updated << StatusEntry.from_proto(status) or {
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			continue
		}
	}
	if conflicts_changed || removed.len > 0 || updated.len > 0 {
		repo.emit_repository_event(RepositoryEvent{ kind: .statuses_changed }, mut cx)
	}
	mut entries := map[string]StatusEntry{}
	for entry in repo.snapshot_data.statuses_by_path { entries[entry.repo_path] = entry.clone() }
	for path in removed { entries.delete(path) }
	for entry in updated { entries[entry.repo_path] = entry.clone() }
	repo.snapshot_data.statuses_by_path = sorted_status_entries(entries)
	if update.is_last_update { repo.snapshot_data.scan_id = update.scan_id }
	repo.clear_pending_ops(mut cx)
}

fn sorted_status_entries(entries map[string]StatusEntry) []StatusEntry {
	mut keys := entries.keys()
	keys.sort()
	mut result := []StatusEntry{}
	for key in keys { result << entries[key].clone() }
	return result
}

fn repo_path_contains(ancestor string, path string) bool {
	return ancestor == '' || ancestor == '.' || path == ancestor || path.starts_with(ancestor.trim_right('/') + '/')
}

// Run commands in the background, updating branch/head/remotes/worktrees first
// so the UI can react before the second phase computes file state and merges.
pub fn compute_snapshot(mut repo Repository, mut cx GitContext) Pending[RepositoryResult] {
	return repo.detached_operation('compute_snapshot', RepositoryRequest{}, false, mut cx)
}

fn snapshot_native_result(id u64, log_error bool, mut cx GitContext) RepositoryResult {
	if id == 0 { return RepositoryResult{} }
	reply := cx.take_reply(id) or { return RepositoryResult{} }
	return repo_reply_result(reply) or {
		if log_error { cx.emit(HostEffect{ kind: 'log.error', message: err.msg() }) }
		RepositoryResult{}
	}
}

fn (mut repo Repository) start_status_queries(mut op RepositoryOperation, include_stash bool, mut cx GitContext) {
	snapshot := (&op).snapshot or { repo.snapshot_data.clone() }
	paths := if op.kind == 'paths_changed' { op.paths.clone() } else { ['.'] }
	diff_paths := if op.kind == 'paths_changed' { op.paths.clone() } else { []string{} }
	mut waits := [repo.native_request('git.status', RepositoryRequest{ paths: paths }, mut cx)]
	for kind in ['head_to_worktree', 'head_to_index', 'index_to_worktree'] {
		waits << if snapshot.head_commit != none {
			repo.native_request('git.diff_stat', RepositoryRequest{ paths: diff_paths.clone(), diff_kind: kind.clone() }, mut cx)
		} else {
			u64(0)
		}
	}
	if include_stash {
		waits << repo.native_request('git.stash_entries', RepositoryRequest{}, mut cx)
	}
	op.waits = waits
	op.phase = if include_stash { 'snapshot_files' } else { 'scoped_statuses' }
	repo.operations[op.id] = op.clone()
}

fn (mut repo Repository) advance_snapshot_operation(id u64, mut cx GitContext) {
	mut op := repo.operation_snapshot(id) or { return }
	if op.phase == 'start' {
		if !repo.state.ready { return }
		if repo.state.kind != .local {
			repo.finish_repository_operation(id, RepositoryResult{}, 'not a local repository', false, mut cx)
			return
		}
		if failure := (&repo.state).failure {
			repo.finish_repository_operation(id, RepositoryResult{}, failure, false, mut cx)
			return
		}
		op.snapshot = repo.snapshot_data.clone()
		if op.kind == 'paths_changed' {
			mut paths := []string{}
			for group in repo.paths_needing_status_update { paths << group.clone() }
			repo.paths_needing_status_update.clear()
			if paths.len == 0 {
				repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
				return
			}
			op.paths = GitStore.limit_repo_paths(GitStore.coalesce_repo_paths(paths))
			repo.start_status_queries(mut op, false, mut cx)
			return
		}
		repo.paths_needing_status_update.clear()
		cx.emit(HostEffect{ kind: 'log.debug', message: 'starting compute snapshot' })
		op.waits = [repo.native_request('git.branches', RepositoryRequest{}, mut cx),
			repo.native_request('git.show', RepositoryRequest{ revision: 'HEAD' }, mut cx),
			repo.native_request('git.worktrees', RepositoryRequest{}, mut cx)]
		op.phase = 'snapshot_branches'
		repo.operations[id] = op.clone()
		return
	}
	if op.phase == 'scoped_statuses' && repo.operation_wait_error(&op, mut cx) { return }
	for wait in op.waits { if wait != 0 && cx.reply(wait) == none { return } }
	if op.phase == 'snapshot_branches' {
		branches := snapshot_native_result(op.waits[0], true, mut cx)
		head := snapshot_native_result(op.waits[1], false, mut cx)
		worktrees := snapshot_native_result(op.waits[2], true, mut cx)
		scan := branches.branch_scan or { BranchesScanResult{ branches: branches.branches.clone() } }
		mut snapshot := (&op).snapshot or { repo.snapshot_data.clone() }
		snapshot.branch = none
		for branch in scan.branches {
			if branch.is_head {
				snapshot.branch = branch.clone()
				break
			}
		}
		snapshot.branch_list = scan.branches.clone()
		snapshot.branch_list_error = scan.error
		snapshot.remote_default_branch = scan.remote_default_branch
		snapshot.head_commit = head.commit_details
		snapshot.linked_worktrees = worktrees.worktrees.filter(it.path != snapshot.work_directory_abs_path)
		snapshot.scan_id++
		op.snapshot = snapshot
		op.waits = [repo.native_request('git.remote_urls', RepositoryRequest{}, mut cx)]
		op.phase = 'snapshot_remotes'
		repo.operations[id] = op.clone()
		return
	}
	if op.phase == 'snapshot_remotes' {
		remotes := snapshot_native_result(op.waits[0], true, mut cx)
		mut snapshot := (&op).snapshot or { repo.snapshot_data.clone() }
		snapshot.remote_origin_url = if url := remotes.remote_urls['origin'] {
			?string(url.clone())
		} else {
			?string(none)
		}
		snapshot.remote_upstream_url = if url := remotes.remote_urls['upstream'] {
			?string(url.clone())
		} else {
			?string(none)
		}
		head_changed := snapshot.branch != repo.snapshot_data.branch || snapshot.head_commit != repo.snapshot_data.head_commit
		branches_changed := snapshot.branch_list != repo.snapshot_data.branch_list || snapshot.branch_list_error != repo.snapshot_data.branch_list_error
		worktrees_changed := snapshot.linked_worktrees != repo.snapshot_data.linked_worktrees
		repo.snapshot_data = snapshot.clone()
		if head_changed {
			repo.emit_repository_event(RepositoryEvent{ kind: .head_changed }, mut cx)
		}
		if branches_changed {
			repo.emit_repository_event(RepositoryEvent{ kind: .branch_list_changed }, mut cx)
		}
		if worktrees_changed {
			repo.emit_repository_event(RepositoryEvent{ kind: .git_worktree_list_changed }, mut cx)
		}
		op.snapshot = snapshot
		repo.start_status_queries(mut op, true, mut cx)
		return
	}
	if op.phase in ['snapshot_files', 'scoped_statuses'] {
		statuses := snapshot_native_result(op.waits[0], true, mut cx)
		stats := snapshot_native_result(op.waits[1], true, mut cx)
		staged := snapshot_native_result(op.waits[2], true, mut cx)
		unstaged := snapshot_native_result(op.waits[3], true, mut cx)
		mut entries := map[string]StatusEntry{}
		for entry in statuses.statuses {
			entries[entry.repo_path] = StatusEntry{
				repo_path:          entry.repo_path.clone()
				status:             entry.status
				diff_stat:          if stat := stats.diff_stats[entry.repo_path] {
					?DiffStat(stat)
				} else {
					?DiffStat(none)
				}
				staged_diff_stat:   if stat := staged.diff_stats[entry.repo_path] {
					?DiffStat(stat)
				} else {
					?DiffStat(none)
				}
				unstaged_diff_stat: if stat := unstaged.diff_stats[entry.repo_path] {
					?DiffStat(stat)
				} else {
					?DiffStat(none)
				}
			}
		}
		if op.phase == 'scoped_statuses' {
			previous := (&op).snapshot or { repo.snapshot_data.clone() }
			mut current := map[string]StatusEntry{}
			for entry in repo.snapshot_data.statuses_by_path {
				current[entry.repo_path] = entry.clone()
			}
			mut changed := false
			for entry in previous.statuses_by_path {
				if op.paths.any(repo_path_contains(it, entry.repo_path)) && entry.repo_path !in entries {
					current.delete(entry.repo_path)
					changed = true
				}
			}
			for path, entry in entries {
				mut equal := false
				for old in previous.statuses_by_path {
					if old.repo_path == path {
						equal = old == entry
						break
					}
				}
				if !equal {
					current[path] = entry.clone()
					changed = true
				}
			}
			if changed {
				repo.emit_repository_event(RepositoryEvent{ kind: .statuses_changed }, mut cx)
				repo.snapshot_data.statuses_by_path = sorted_status_entries(current)
				repo.snapshot_data.scan_id++
			}
			if op.downstream_enabled { repo.emit_captured_downstream_snapshot(&op, mut cx) }
			repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
			return
		}
		stash := snapshot_native_result(op.waits[4], true, mut cx)
		mut snapshot := (&op).snapshot or { repo.snapshot_data.clone() }
		snapshot.statuses_by_path = sorted_status_entries(entries)
		snapshot.stash_entries = stash.stash or { GitStash{} }
		op.snapshot = snapshot
		cx.emit(HostEffect{ kind: 'log.debug', message: 'load merge details' })
		op.waits = [repo.native_request('git.merge_message', RepositoryRequest{}, mut cx)]
		op.phase = 'snapshot_merge_message'
		repo.operations[id] = op.clone()
		return
	}
	if op.phase == 'snapshot_merge_message' {
		result := snapshot_native_result(op.waits[0], false, mut cx)
		mut snapshot := (&op).snapshot or { repo.snapshot_data.clone() }
		snapshot.merge.message = result.text
		op.snapshot = snapshot
		op.waits = [repo.native_request('git.revparse_batch', RepositoryRequest{
			paths: ['MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REBASE_HEAD', 'REVERT_HEAD', 'APPLY_HEAD']
		}, mut cx)]
		op.phase = 'snapshot_merge_heads'
		repo.operations[id] = op.clone()
		return
	}
	if op.phase == 'snapshot_merge_heads' {
		reply := cx.take_reply(op.waits[0]) or { return }
		mut head_failure := ?string(none)
		result := repo_reply_result(reply) or {
			head_failure = err.msg()
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			RepositoryResult{}
		}
		mut snapshot := (&op).snapshot or { repo.snapshot_data.clone() }
		conflicts := snapshot.statuses_by_path.filter(it.status.is_conflicted()).map(it.repo_path.clone())
		// merge_message was read before revparse_batch, just as MergeDetails.update.
		conflicts_changed := snapshot.merge.update(MergeDetailsInput{ message: (&snapshot.merge).message, heads: result.optional_strings.clone(), heads_failure: head_failure }, conflicts)
		if conflicts_changed || snapshot.statuses_by_path != repo.snapshot_data.statuses_by_path {
			repo.emit_repository_event(RepositoryEvent{ kind: .statuses_changed }, mut cx)
		}
		if snapshot.stash_entries != repo.snapshot_data.stash_entries {
			repo.emit_repository_event(RepositoryEvent{ kind: .stash_entries_changed }, mut cx)
		}
		repo.snapshot_data.scan_id++
		repo.snapshot_data.merge = snapshot.merge.clone()
		repo.snapshot_data.statuses_by_path = snapshot.statuses_by_path.clone()
		repo.snapshot_data.stash_entries = snapshot.stash_entries.clone()
		if op.kind == 'schedule_scan' { repo.clear_pending_ops(mut cx) }
		if op.downstream_enabled { repo.emit_captured_downstream_snapshot(&op, mut cx) }
		repo.finish_repository_operation(id, RepositoryResult{ snapshot: repo.snapshot_data.clone() }, none, false, mut cx)
	}
}

fn (repo &Repository) emit_captured_downstream_snapshot(op &RepositoryOperation, mut cx GitContext) {
	cx.emit(HostEffect{
		kind:          'store.downstream_snapshot'
		repository_id: repo.snapshot_data.id
		message:       op.downstream_generation.str()
		payload:       json2.encode(repo.snapshot_data.clone(),
			escape_unicode: true
			time_as_unix:   true
		)
	})
}
