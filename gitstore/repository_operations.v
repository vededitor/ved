// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

fn (mut repo Repository) queue_repository_operation(kind string, input RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut request := input.clone()
	if kind == 'remove_worktree' {
		request.data['repository_anchor_path'] = repo.snapshot_data.linked_worktree_anchor_path()
	}
	if kind == 'spawn_set_index_text_job' {
		request.data['abs_path'] = repo.snapshot_data.repo_path_to_abs_path(request.path)
	}
	if kind in ['open_commit_buffer', 'open_local_commit_buffer'] {
		if id := repo.commit_message_buffer() {
			return repo.immediate_result(RepositoryResult{ id: id })
		}
	}
	mut key := ?GitJobKey(none)
	if kind == 'spawn_set_index_text_job' {
		key = GitJobKey{ kind: .write_index, paths: [request.path.clone()] }
	}
	status := repository_operation_status(kind, &request)
	pending := repo.send_keyed_job(kind, key, status, kind, request.clone(), mut cx)
	if kind in ['commit', 'fetch', 'push', 'pull'] {
		mut op := repo.operation_snapshot(pending.request_id) or { return pending }
		op.askpass_delegate = request.askpass_id
		op.reserved_askpass_id = repo.latest_askpass_id
		repo.latest_askpass_id++
		repo.operations[op.id] = op.clone()
	}
	if kind == 'reset' && repo.state.kind == .local && repo.store_alive {
		repo.schedule_scan(repo.downstream_enabled, mut cx)
	}
	return pending
}

fn repository_operation_status(kind string, request &RepositoryRequest) ?string {
	return match kind {
		'run_hook' { 'git hook ' + request.name }
		'commit' { 'git commit' }
		'fetch' {
			if request.askpass_id != none { ?string('git fetch') } else { ?string(none) }
		}
		'push' {
			args := match request.push_options {
				.set_upstream { ' --set-upstream' }
				.force { ' --force-with-lease' }
				.none { '' }
			}
			'git push ${args} ${request.remote} ${request.branch}:${request.remote_branch}'
		}
		'pull' {
			'git pull' + if request.rebase { ' --rebase' } else { '' } + ' ' + request.remote + if branch := request.optional_branch {
				' ' + branch
			} else {
				''
			}
		}
		'create_remote' { 'git remote add ${request.name} ${request.url}' }
		'remove_remote' { 'git remote remove ' + request.name }
		'create_worktree' {
			if request.detach {
				'git worktree add (detached)'
			} else {
				'git worktree add: ' + request.branch
			}
		}
		'remove_worktree' { 'git worktree remove: ' + request.path }
		'rename_worktree' { 'git worktree move: ' + request.path }
		'create_ref' { 'git update-ref ${request.name} ${request.revision}' }
		'create_branch' {
			'git switch -c ' + request.branch + if base := request.commit {
				' ' + base
			} else {
				''
			}
		}
		'change_branch' { 'git switch ' + request.branch }
		'delete_branch' {
			flag := if request.is_remote {
				if request.force { '-Dr' } else { '-dr' }
			} else {
				if request.force { '-D' } else { '-d' }
			}
			'git branch ${flag} ${request.branch}'
		}
		'rename_branch' { 'git branch -m ${request.branch} ${request.new_name}' }
		else { none }
	}
}

pub fn (mut repo Repository) checkout_files(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	status := if request.commit != none {
		PendingGitStatus.reverted
	} else {
		PendingGitStatus.reverted_unstaged
	}
	label := if commit := request.commit { 'git checkout ' + commit } else { 'git checkout' }
	return repo.spawn_job_with_tracking('checkout_files', request, status, none, label, mut cx)
}

pub fn (mut repo Repository) show_commit(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.detached_operation('show_internal', request, true, mut cx)
}

pub fn (mut repo Repository) load_commit_diff(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.detached_operation('load_commit_diff', request, true, mut cx)
}

pub fn (mut repo Repository) load_blob_content(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.detached_operation('load_blob_content', request, true, mut cx)
}

pub fn (mut repo Repository) git_binary_path(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.detached_operation('git_binary_path', request, false, mut cx)
}

pub fn (mut repo Repository) barrier(mut cx GitContext) Pending[RepositoryResult] {
	return repo.send_job('barrier', none, 'barrier', RepositoryRequest{}, mut cx)
}

pub fn (mut repo Repository) create_worktree_detached(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.detach = true
	args.commit = args.revision.clone()
	return repo.create_worktree(args, mut cx)
}

pub fn (mut repo Repository) checkout_branch_in_worktree(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	label := if request.check_exists {
		'git checkout -b ' + request.branch
	} else {
		'git checkout ' + request.branch
	}
	return repo.send_job('checkout_branch_in_worktree', label, 'checkout_branch_in_worktree', request, mut cx)
}

pub fn (mut repo Repository) create_tag(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.name = 'refs/tags/' + request.name
	return repo.create_ref(args, mut cx)
}

pub fn (mut repo Repository) update_ref(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.commit = request.revision.clone()
	return repo.edit_ref(args, mut cx)
}

pub fn (mut repo Repository) delete_ref(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.commit = none
	return repo.edit_ref(args, mut cx)
}

pub fn (mut repo Repository) add_path_to_gitignore(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.name = repo_join(repo.snapshot_data.work_directory_abs_path, '.gitignore', repo.snapshot_data.path_style)
	return repo.send_job('add_path_to_gitignore', none, 'add_path_to_gitignore', args, mut cx)
}

pub fn (mut repo Repository) add_path_to_git_info_exclude(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.name = repo_join(repo.snapshot_data.common_dir_abs_path, 'info/exclude', repo.snapshot_data.path_style)
	return repo.send_job('add_path_to_git_info_exclude', none, 'add_path_to_git_info_exclude', args, mut cx)
}

pub fn (repo &Repository) save_buffers(paths []string, mut cx GitContext) []u64 {
	if repo.buffer_store() == none { return []u64{} }
	mut requests := []u64{}
	for path in paths {
		project_path := repo.repo_path_to_project_path(path, cx) or { continue }
		for id, buffer in cx.buffers {
			file := buffer.file_snapshot() or { continue }
			if file.worktree_id == project_path.worktree_id && file.path == project_path.path && file.exists && buffer.dirty {
				requests << cx.request(HostRequest{ kind: 'buffer_store.save_buffer', repository_id: repo.snapshot_data.id, buffer_id: id })
				break
			}
		}
	}
	return requests
}

pub fn (mut repo Repository) stage_entries(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.stage_or_unstage_entries(true, request, mut cx)
}

pub fn (mut repo Repository) unstage_entries(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.stage_or_unstage_entries(false, request, mut cx)
}

pub fn (mut repo Repository) stage_or_unstage_entries(stage bool, input RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	if input.paths.len == 0 || !repo.store_alive {
		return repo.immediate_result(RepositoryResult{})
	}
	mut args := input.clone()
	args.staged = stage
	id := cx.allocate_id()
	saves := repo.save_buffers(args.paths.clone(), mut cx)
	tracked := repo.new_pending_ops_for_paths(args.paths.clone(), if stage {
		.staged
	} else {
		.unstaged
	})
	repo.operations[id] = RepositoryOperation{ id: id, kind: 'stage_or_unstage_entries', request: args, phase: 'save_wait', waits: saves, tracked: tracked, worker_generation: repo.worker_generation }
	return Pending[RepositoryResult]{ request_id: id }
}

fn (repo &Repository) paths_for_staging(stage bool) []string {
	mut result := []string{}
	for entry in repo.snapshot_data.statuses_by_path {
		if ops := repo.pending_ops_for_path(entry.repo_path) {
			if ops.ops.len > 0 {
				last := ops.ops.last()
				if last.job_status != .error {
					is_staged := last.git_status == .staged
					if is_staged == stage { continue }
					result << entry.repo_path.clone()
					continue
				}
			}
		}
		staging := entry.status.staging()
		if (stage && staging == .staged) || (!stage && staging == .unstaged) { continue }
		result << entry.repo_path.clone()
	}
	return result
}

pub fn (mut repo Repository) stage_all(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.paths = repo.paths_for_staging(true)
	return repo.stage_or_unstage_entries(true, args, mut cx)
}

pub fn (mut repo Repository) unstage_all(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.paths = repo.paths_for_staging(false)
	return repo.stage_or_unstage_entries(false, args, mut cx)
}

pub fn (mut repo Repository) stash_all(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.paths = repo.snapshot_data.statuses_by_path.map(it.repo_path.clone())
	return repo.stash_entries(args, mut cx)
}

pub fn (mut repo Repository) stash_tracked(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.paths = repo.snapshot_data.statuses_by_path.filter(!it.status.is_created()).map(it.repo_path.clone())
	// An empty pathspec stashes everything, so tracked-only emptiness is a no-op.
	if args.paths.len == 0 { return repo.immediate_result(RepositoryResult{}) }
	return repo.stash_entries(args, mut cx)
}

pub fn (mut repo Repository) load_staged_text(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.start_diff_base_load(request, .staged, mut cx)
}

pub fn (mut repo Repository) load_committed_text(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.start_diff_base_load(request, .committed, mut cx)
}

fn (mut repo Repository) start_diff_base_load(request RepositoryRequest, kind DiffBaseLoadKind, mut cx GitContext) Pending[RepositoryResult] {
	completion_id := cx.allocate_id()
	id := cx.allocate_id()
	repo.operations[id] = RepositoryOperation{ id: id, kind: 'diff_base_result', request: request.clone(), phase: 'diff_base_result', waits: [completion_id], worker_generation: repo.worker_generation }
	repo.queue_diff_base_load(DiffBaseLoad{ buffer_id: request.buffer_id, repo_path: request.path.clone(), kind: kind, completion_id: completion_id }, mut cx)
	return Pending[RepositoryResult]{ request_id: id }
}

pub fn (mut repo Repository) queue_diff_base_load(load DiffBaseLoad, mut cx GitContext) u64 {
	if job := repo.pending_diff_base_job {
		if repo.pending_diff_base_next_job_id == repo.job_id && job in repo.diff_base_loads {
			repo.diff_base_loads[job] << load.clone()
			return job
		}
	}
	pending := repo.send_job('load_diff_bases', none, 'load_diff_bases', RepositoryRequest{}, mut cx)
	repo.pending_diff_base_job = pending.request_id
	repo.pending_diff_base_next_job_id = repo.job_id
	repo.diff_base_loads[pending.request_id] = [load.clone()]
	return pending.request_id
}

pub fn (mut repo Repository) reload_buffer_diff_bases(mut cx GitContext) {
	repo.send_keyed_job('reload_buffer_diff_bases', GitJobKey{ kind: .reload_buffer_diff_bases }, none, 'reload_buffer_diff_bases', RepositoryRequest{}, mut cx)
}

pub fn (mut repo Repository) schedule_scan(downstream bool, mut cx GitContext) {
	repo.downstream_enabled = downstream
	repo.send_keyed_job('schedule_scan', GitJobKey{ kind: .reload_git_state }, none, 'schedule_scan', RepositoryRequest{ force: downstream }, mut cx)
}

pub fn (mut repo Repository) paths_changed(paths []string, downstream bool, mut cx GitContext) {
	if paths.len > 0 { repo.paths_needing_status_update << paths.clone() }
	repo.downstream_enabled = downstream
	repo.send_keyed_job('paths_changed', GitJobKey{ kind: .refresh_statuses }, none, 'paths_changed', RepositoryRequest{ force: downstream }, mut cx)
}

pub fn (mut repo Repository) reset(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('reset', request, mut cx)
}

pub fn (mut repo Repository) show(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('show', request, mut cx)
}

pub fn (mut repo Repository) show_internal(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.detached_operation('show_internal', request, false, mut cx)
}

pub fn (mut repo Repository) file_history_changed_files(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('file_history_changed_files', request, mut cx)
}

pub fn (mut repo Repository) stash_entries(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('stash_entries', request, mut cx)
}

pub fn (mut repo Repository) stash_staged(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('stash_staged', request, mut cx)
}

pub fn (mut repo Repository) stash_pop(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('stash_pop', request, mut cx)
}

pub fn (mut repo Repository) stash_apply(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('stash_apply', request, mut cx)
}

pub fn (mut repo Repository) stash_drop(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('stash_drop', request, mut cx)
}

pub fn (mut repo Repository) run_hook(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('run_hook', request, mut cx)
}

pub fn (mut repo Repository) commit(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('commit', request, mut cx)
}

pub fn (mut repo Repository) fetch(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('fetch', request, mut cx)
}

pub fn (mut repo Repository) push(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('push', request, mut cx)
}

pub fn (mut repo Repository) pull(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('pull', request, mut cx)
}

pub fn (mut repo Repository) create_remote(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('create_remote', request, mut cx)
}

pub fn (mut repo Repository) remove_remote(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('remove_remote', request, mut cx)
}

pub fn (mut repo Repository) get_remotes(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('get_remotes', request, mut cx)
}

pub fn (mut repo Repository) remote_urls(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('remote_urls', request, mut cx)
}

pub fn (mut repo Repository) branches(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('branches', request, mut cx)
}

pub fn (mut repo Repository) worktrees(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('worktrees', request, mut cx)
}

pub fn (mut repo Repository) create_worktree(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('create_worktree', request, mut cx)
}

pub fn (mut repo Repository) worktree_created_at(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('worktree_created_at', request, mut cx)
}

pub fn (mut repo Repository) head_sha(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('head_sha', request, mut cx)
}

pub fn (mut repo Repository) create_ref(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('create_ref', request, mut cx)
}

pub fn (mut repo Repository) edit_ref(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('edit_ref', request, mut cx)
}

pub fn (mut repo Repository) repair_worktrees(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('repair_worktrees', request, mut cx)
}

pub fn (mut repo Repository) create_archive_checkpoint(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('create_archive_checkpoint', request, mut cx)
}

pub fn (mut repo Repository) restore_archive_checkpoint(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('restore_archive_checkpoint', request, mut cx)
}

pub fn (mut repo Repository) remove_worktree(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('remove_worktree', request, mut cx)
}

pub fn (mut repo Repository) rename_worktree(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('rename_worktree', request, mut cx)
}

pub fn (mut repo Repository) default_branch(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('default_branch', request, mut cx)
}

pub fn (mut repo Repository) diff_tree(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('diff_tree', request, mut cx)
}

pub fn (mut repo Repository) diff(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('diff', request, mut cx)
}

pub fn (mut repo Repository) create_branch(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('create_branch', request, mut cx)
}

pub fn (mut repo Repository) change_branch(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('change_branch', request, mut cx)
}

pub fn (mut repo Repository) delete_branch(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('delete_branch', request, mut cx)
}

pub fn (mut repo Repository) rename_branch(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('rename_branch', request, mut cx)
}

pub fn (mut repo Repository) check_for_pushed_commits(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('check_for_pushed_commits', request, mut cx)
}

pub fn (mut repo Repository) load_commit_template_text(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('load_commit_template_text', request, mut cx)
}

pub fn (mut repo Repository) blame_buffer_at_revision(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('blame_buffer_at_revision', request, mut cx)
}

pub fn (mut repo Repository) access(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('access', request, mut cx)
}

pub fn (mut repo Repository) open_commit_buffer(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('open_commit_buffer', request, mut cx)
}

pub fn (mut repo Repository) open_local_commit_buffer(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('open_local_commit_buffer', request, mut cx)
}

pub fn (mut repo Repository) spawn_set_index_text_job(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return repo.queue_repository_operation('spawn_set_index_text_job', request, mut cx)
}
