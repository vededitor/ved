// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn AutoFetchState.default() AutoFetchState { return AutoFetchState{ interval_secs: 60 } }

pub fn (repo &Repository) deref() RepositorySnapshot { return repo.snapshot_data.clone() }

pub fn (repo &Repository) snapshot() RepositorySnapshot { return repo.snapshot_data.clone() }

pub fn (repo &Repository) is_trusted() bool {
	return repo.state.ready && repo.state.failure == none && repo.state.kind == .local && repo.state.local.trusted
}

pub fn (repo &Repository) git_store() ?u64 {
	if !repo.store_alive { return none }
	return repo.git_store_id
}

pub fn (repo &Repository) buffer_store() ?u64 {
	if !repo.store_alive { return none }
	return repo.buffer_store_id
}

pub fn (repo &Repository) commit_message_buffer() ?u64 { return repo.commit_buffer }

pub fn (repo &Repository) cached_status() []StatusEntry {
	return repo.snapshot_data.statuses_by_path.clone()
}

pub fn (repo &Repository) cached_stash() GitStash {
	return repo.snapshot_data.stash_entries.clone()
}

pub fn (repo &Repository) diff_stat_for_path(path string) ?DiffStat {
	return repo.snapshot_data.diff_stat_for_path(path)
}

pub fn (repo &Repository) linked_worktree_path() ?string {
	if repo.snapshot_data.is_linked_worktree() {
		return repo.snapshot_data.work_directory_abs_path.clone()
	}
	return none
}

pub fn (repo &Repository) default_remote_url() ?string {
	if url := repo.snapshot_data.remote_upstream_url { return url.clone() }
	if url := repo.snapshot_data.remote_origin_url { return url.clone() }
	return none
}

pub fn (repo &Repository) unshallow_state() UnshallowState { return repo.unshallow }

pub fn (repo &Repository) current_job() ?JobInfo {
	for _, job in repo.active_jobs { return job.clone() }
	return none
}

pub fn (repo &Repository) job_debug_queue() []GitJobDebugEntry { return repo.debug_jobs.clone() }

pub fn (repo &Repository) pending_ops() []PendingOps {
	mut paths := repo.pending_operations.keys()
	paths.sort()
	mut result := []PendingOps{}
	for path in paths { result << repo.pending_operations[path].clone() }
	return result
}

pub fn (repo &Repository) pending_ops_for_path(path string) ?PendingOps {
	if ops := repo.pending_operations[path] { return ops.clone() }
	return none
}

pub fn (repo &Repository) pending_ops_summary() PendingOpsPathSummary {
	mut summary := PendingOpsSummary{}
	mut max_path := ''
	for path, ops in repo.pending_operations {
		if path > max_path { max_path = path }
		if ops.staged() { summary.staged_count++ }
		if ops.staging() { summary.staging_count++ }
		for op in ops.ops {
			match op.job_status {
				.running { summary.running++ }
				.finished { summary.finished++ }
				.skipped { summary.skipped++ }
				.error { summary.errors++ }
			}
		}
	}
	return PendingOpsPathSummary{ max_path: max_path, item_summary: summary }
}

pub fn (repo &Repository) repo_path_to_project_path(path string, cx &GitContext) ?ProjectPath {
	if !repo.store_alive { return none }
	abs := repo.snapshot_data.repo_path_to_abs_path(path)
	mut best := ?ProjectPath(none)
	mut best_len := -1
	for id, worktree in cx.worktrees {
		root := worktree.abs_path.trim_right('/\\')
		if abs == root && root.len > best_len {
			best = ProjectPath{ worktree_id: id, path: '' }
			best_len = root.len
		} else if (abs.starts_with(root + '/') || abs.starts_with(root + '\\')) && root.len > best_len {
			best = ProjectPath{ worktree_id: id, path: abs[root.len + 1..].replace('\\', '/') }
			best_len = root.len
		}
	}
	return best
}

pub fn (repo &Repository) project_path_to_repo_path(path ProjectPath, cx &GitContext) ?string {
	if !repo.store_alive { return none }
	worktree := cx.worktree(path.worktree_id) or { return none }
	abs := repo_join(worktree.abs_path, path.path, worktree.path_style)
	return repo.snapshot_data.abs_path_to_repo_path(abs)
}

fn repo_join(base string, path string, style PathStyle) string {
	sep := if style == .windows { '\\' } else { '/' }
	if path == '' || path == '.' { return base.clone() }
	return base.trim_right('/\\') + sep + path.replace('/', sep)
}

pub fn Repository.local(options RepositoryOptions, mut cx GitContext) Repository {
	$if !ownership ? {
		$compile_error('Build gitstore with -ownership')
	}
	mut repo := Repository{ snapshot_data: options.snapshot.clone(), options: options.clone(), git_store_id: options.store_id, buffer_store_id: options.buffer_store_id, object_read_limit: options.object_read_limit, auto_fetch_state: AutoFetchState.default() }
	repo.respawn_local_worker(options.clone(), mut cx)
	cx.emit(HostEffect{ kind: 'settings.observe', repository_id: repo.snapshot_data.id, message: 'restart_auto_fetch_timer' })
	cx.emit(HostEffect{ kind: 'defer', repository_id: repo.snapshot_data.id, message: 'restart_auto_fetch_timer' })
	cx.emit(HostEffect{ kind: 'repository.subscribe_self', repository_id: repo.snapshot_data.id })
	return repo.clone()
}

pub fn Repository.remote(options RepositoryOptions, mut cx GitContext) Repository {
	mut repo := Repository{ snapshot_data: options.snapshot.clone(), options: options.clone(), git_store_id: options.store_id, buffer_store_id: options.buffer_store_id, object_read_limit: options.object_read_limit, state: RepositoryState{ kind: .remote, ready: true, remote: RemoteRepositoryState{ project_id: options.project_id, client_id: options.client_id } }, auto_fetch_state: AutoFetchState.default() }
	repo.spawn_remote_git_worker(mut cx)
	cx.emit(HostEffect{ kind: 'repository.subscribe_self', repository_id: repo.snapshot_data.id })
	return repo.clone()
}

pub fn (mut repo Repository) reinitialize_local_backend(options RepositoryOptions, mut cx GitContext) {
	repo.snapshot_data.work_directory_abs_path = options.snapshot.work_directory_abs_path.clone()
	repo.snapshot_data.dot_git_abs_path = options.snapshot.dot_git_abs_path.clone()
	repo.snapshot_data.repository_dir_abs_path = options.snapshot.repository_dir_abs_path.clone()
	repo.snapshot_data.common_dir_abs_path = options.snapshot.common_dir_abs_path.clone()
	repo.respawn_local_worker(options, mut cx)
}

pub fn (mut repo Repository) respawn_local_worker(options RepositoryOptions, mut cx GitContext) {
	repo.worker_generation++
	mut canceled_operations := []u64{}
	for id in repo.operations.keys() {
		op := repo.operation_snapshot(id) or { continue }
		if !op.complete && op.job_id != none {
			canceled_operations << id
			for wait in op.waits {
				cx.emit(HostEffect{ kind: 'task.cancel', id: wait, repository_id: repo.snapshot_data.id })
			}
			repo.finish_repository_operation(id, RepositoryResult{}, 'operation canceled', true, mut cx)
		}
	}
	repo.store_continuations = repo.store_continuations.filter(it.operation_id !in canceled_operations)
	repo.jobs.clear()
	repo.active_job = none
	repo.active_jobs.clear()
	for mut entry in repo.debug_jobs {
		if entry.status in [.queued, .running] { entry.status = .skipped }
	}
	repo.pending_diff_base_job = none
	repo.pending_diff_base_next_job_id = 0
	repo.diff_base_loads.clear()
	repo.options = options.clone()
	repo.state = RepositoryState{ kind: .local, local: LocalRepositoryState{ fs_id: options.fs_id, trusted: options.is_trusted } }
	repo.worker_initialization = LocalRepositoryState.new(options, mut cx)
	repo.worker_closed = false
	repo.initialization_phase = 'environment'
	cx.repository_initializations[repo.state_key()] = RepositoryInitialization{ options: repo.options.clone(), state: repo.state.clone(), phase: 'environment', request_id: repo.worker_initialization or { 0 } }
	repo.spawn_local_git_worker(mut cx)
	repo.notify(mut cx)
}

// Initialization is a native environment lookup followed by PATH lookup and
// repository opening; advance_worker preserves every asynchronous boundary.
pub fn LocalRepositoryState.new(options RepositoryOptions, mut cx GitContext) u64 {
	return cx.request(HostRequest{
		kind:          'environment.local_directory'
		repository_id: options.snapshot.id
		project_id:    options.environment_id
		payload:       json2.encode(options.clone(),
			escape_unicode: true
			time_as_unix:   true
		)
		paths:         [options.snapshot.work_directory_abs_path.clone()]
	})
}

pub fn (mut repo Repository) spawn_local_git_worker(mut cx GitContext) {
	cx.emit(HostEffect{ kind: 'worker.start', repository_id: repo.snapshot_data.id, message: 'local', payload: repo.worker_generation.str() })
}

pub fn (mut repo Repository) spawn_remote_git_worker(mut cx GitContext) {
	repo.worker_generation++
	repo.worker_closed = false
	cx.repository_states[repo.state_key()] = repo.state.clone()
	cx.emit(HostEffect{ kind: 'worker.start', repository_id: repo.snapshot_data.id, message: 'remote', payload: repo.worker_generation.str() })
}

pub fn (mut repo Repository) handle_subscribe_self(event RepositoryEvent) {
	match event.kind {
		.head_changed, .branch_list_changed {
			if repo.snapshot_data.scan_id > 2 { repo.initial_graph_data.clear() }
		}
		.tags_changed { repo.initial_graph_data.clear() }
		.stash_entries_changed {
			if repo.snapshot_data.scan_id > 2 {
				for key, source in repo.graph_sources {
					if source.kind == .all { repo.initial_graph_data.delete(key) }
				}
			}
		}
		else {}
	}
}

fn (mut repo Repository) emit_repository_event(event RepositoryEvent, mut cx GitContext) {
	previous_graphs := repo.initial_graph_data.clone()
	repo.handle_subscribe_self(event.clone())
	for key, graph in previous_graphs {
		if key !in repo.initial_graph_data && graph.loading {
			cx.emit(HostEffect{
				kind:          'task.cancel'
				id:            if graph.native_request_id != 0 {
					graph.native_request_id
				} else {
					graph.request_id
				}
				repository_id: repo.snapshot_data.id
			})
		}
	}
	repo.events << event.clone()
	cx.emit(HostEffect{
		kind:          'repository.event'
		repository_id: repo.snapshot_data.id
		payload:       json2.encode(event,
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

fn (repo &Repository) notify(mut cx GitContext) {
	cx.emit(HostEffect{ kind: 'notify', repository_id: repo.snapshot_data.id })
}

pub fn (mut repo Repository) set_as_active_repository(mut cx GitContext) {
	if !repo.store_alive { return }
	repo.store_continuations << StoreContinuation{ id: cx.allocate_id(), kind: 'set_active_repository' }
}

pub fn (mut repo Repository) clear_pending_ops(mut cx GitContext) {
	old := repo.pending_ops()
	mut updated := map[string]PendingOps{}
	for path, ops in repo.pending_operations {
		inner := ops.ops.filter(it.job_status == .running)
		if inner.len > 0 { updated[path] = PendingOps{ repo_path: path.clone(), ops: inner } }
	}
	if updated != repo.pending_operations {
		repo.emit_repository_event(RepositoryEvent{ kind: .pending_ops_changed, pending_ops: old }, mut cx)
	}
	repo.pending_operations = updated
}

pub fn (mut repo Repository) new_pending_ops_for_paths(paths []string, status PendingGitStatus) []PendingOpIdentity {
	mut result := []PendingOpIdentity{}
	mut edits := map[string]PendingOps{}
	// SumTree edits are applied only after collecting all paths. Duplicate
	// input paths therefore use the same old max id and do not add two ops.
	for path in paths {
		mut ops := repo.pending_ops_for_path(path.clone()) or { PendingOps{ repo_path: path.clone() } }
		id := if ops.ops.len > 0 { ops.ops.last().id + 1 } else { u64(1) }
		ops.ops << PendingOp{ id: id, git_status: status, job_status: .running }
		edits[path] = ops.clone()
		result << PendingOpIdentity{ id: id, path: path.clone() }
	}
	for path, ops in edits { repo.pending_operations[path] = ops.clone() }
	return result
}

pub fn format_job_key(key GitJobKey) string {
	return match key.kind {
		.write_index { 'WriteIndex(' + key.paths.join(', ') + ')' }
		.reload_buffer_diff_bases { 'ReloadBufferDiffBases' }
		.refresh_statuses { 'RefreshStatuses' }
		.reload_git_state { 'ReloadGitState' }
	}
}
