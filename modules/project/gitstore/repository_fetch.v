// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn (mut repo Repository) apply_branch_list(scan BranchesScanResult, mut cx GitContext) {
	mut branch := ?Branch(none)
	for candidate in scan.branches {
		if candidate.is_head {
			branch = candidate.clone()
			break
		}
	}
	head_changed := branch != repo.snapshot_data.branch
	list_changed := scan.branches != repo.snapshot_data.branch_list || scan.error != repo.snapshot_data.branch_list_error
	repo.snapshot_data.branch = branch
	repo.snapshot_data.branch_list = scan.branches.clone()
	repo.snapshot_data.branch_list_error = scan.error
	repo.snapshot_data.remote_default_branch = scan.remote_default_branch
	if head_changed { repo.emit_repository_event(RepositoryEvent{ kind: .head_changed }, mut cx) }
	if list_changed {
		repo.emit_repository_event(RepositoryEvent{ kind: .branch_list_changed }, mut cx)
	}
}

pub fn (mut repo Repository) refresh_branch_list(scan BranchesScanResult, mut cx GitContext) {
	repo.apply_branch_list(scan, mut cx)
	repo.emit_downstream_snapshot(mut cx)
}

fn (repo &Repository) emit_downstream_snapshot(mut cx GitContext) {
	if cx.downstream_enabled[repo.git_store_id] or { repo.downstream_enabled } {
		cx.emit(HostEffect{
			kind:          'store.downstream_snapshot'
			message:       cx.downstream_generations[repo.git_store_id].str()
			repository_id: repo.snapshot_data.id
			payload:       json2.encode(repo.snapshot_data.clone(),
				escape_unicode: true
				time_as_unix:   true
			)
		})
	}
}

pub fn (mut repo Repository) restart_auto_fetch_timer(mut cx GitContext) {
	enabled := repo.auto_fetch_enabled
	interval := repo.auto_fetch_interval_secs
	if repo.auto_fetch_state.enabled == enabled && repo.auto_fetch_state.interval_secs == interval {
		return
	}
	if task := repo.auto_fetch_state.task {
		cx.emit(HostEffect{ kind: 'task.cancel', id: task })
		if current := repo.operation_snapshot(task) {
			if current.kind == 'auto_fetch' && !current.complete {
				mut canceled := current.clone()
				canceled.complete = true
				canceled.cancelled = true
				canceled.failure = 'operation canceled'
				repo.operations[task] = canceled
			}
		}
	}
	repo.auto_fetch_state.enabled = enabled
	repo.auto_fetch_state.interval_secs = interval
	repo.auto_fetch_state.generation++
	repo.auto_fetch_state.task = none
	if !enabled { return }
	repo.auto_fetch_state.next_tick_ms = cx.now_ms + i64(interval) * 1000
	repo.auto_fetch_state.task = cx.emit(HostEffect{ kind: 'timer.schedule', repository_id: repo.snapshot_data.id, payload: repo.auto_fetch_state.next_tick_ms.str(), message: repo.auto_fetch_state.generation.str() })
}

fn (mut repo Repository) schedule_auto_fetch_tick(mut cx GitContext) {
	repo.auto_fetch_state.next_tick_ms = cx.now_ms + i64(repo.auto_fetch_state.interval_secs) * 1000
	repo.auto_fetch_state.task = cx.emit(HostEffect{ kind: 'timer.schedule', repository_id: repo.snapshot_data.id, payload: repo.auto_fetch_state.next_tick_ms.str(), message: repo.auto_fetch_state.generation.str() })
}

pub fn (mut repo Repository) auto_fetch_tick(generation u64, mut cx GitContext) !Pending[RepositoryResult] {
	repo.advance_worker_initialization(mut cx)
	if generation != repo.auto_fetch_state.generation || !repo.auto_fetch_state.enabled || !repo.alive {
		return repo.immediate_result(RepositoryResult{})
	}
	repo.auto_fetch_state.task = none
	// Recheck trust on every tick. The next interval starts only after this
	// fetch finishes, so a slow fetch cannot create overlapping timer rounds.
	if !repo.is_trusted() {
		repo.schedule_auto_fetch_tick(mut cx)
		return repo.immediate_result(RepositoryResult{})
	}
	pending := repo.auto_fetch(mut cx)!
	mut op := repo.operation_snapshot(pending.request_id) or { return pending }
	op.request.index = generation
	repo.operations[op.id] = op.clone()
	repo.auto_fetch_state.task = pending.request_id
	return pending
}

pub fn (mut repo Repository) auto_fetch(mut cx GitContext) !Pending[RepositoryResult] {
	branch := repo.default_branch(RepositoryRequest{ include_remote_name: true }, mut cx)!
	remotes := repo.get_remotes(RepositoryRequest{}, mut cx)!
	id := cx.allocate_id()
	repo.operations[id] = RepositoryOperation{
		id:        id
		kind:      'auto_fetch'
		phase:     'auto_initial'
		child_ids: [
			branch.request_id,
			remotes.request_id,
		]
	}
	return Pending[RepositoryResult]{ request_id: id }
}

pub fn (mut repo Repository) fetch_unshallow(request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	mut args := request.clone()
	args.fetch_options = .unshallow
	fetch := repo.fetch(args, mut cx)!
	id := cx.allocate_id()
	repo.unshallow = .in_progress
	repo.notify(mut cx)
	repo.operations[id] = RepositoryOperation{ id: id, kind: 'fetch_unshallow', phase: 'unshallow_wait', child_ids: [fetch.request_id] }
	return Pending[RepositoryResult]{ request_id: id }
}

fn branch_name(ref_name string) string {
	if ref_name.starts_with('refs/heads/') { return ref_name['refs/heads/'.len..] }
	if ref_name.starts_with('refs/remotes/') { return ref_name['refs/remotes/'.len..] }
	return ref_name.clone()
}

fn (mut repo Repository) advance_fetch_continuation(id u64, mut cx GitContext) {
	mut op := repo.operation_snapshot(id) or { return }
	if op.phase == 'unshallow_wait' {
		child := repo.operation_snapshot(op.child_ids[0]) or { return }
		if !child.complete { return }
		repo.finish_repository_operation(id, child.result or { RepositoryResult{} }, child.failure, child.cancelled, mut cx)
		return
	}
	if op.phase == 'auto_initial' {
		for child_id in op.child_ids {
			child := repo.operation_snapshot(child_id) or { return }
			if !child.complete { return }
			if failure := child.failure {
				repo.finish_repository_operation(id, RepositoryResult{}, failure, child.cancelled, mut cx)
				return
			}
		}
		branch_op := repo.operation_snapshot(op.child_ids[0]) or { return }
		remote_op := repo.operation_snapshot(op.child_ids[1]) or { return }
		branch_result := branch_op.result or { RepositoryResult{} }
		remote_result := remote_op.result or { RepositoryResult{} }
		mut default_remote := ?string(none)
		if name := branch_result.text {
			mut found := ?Branch(none)
			for candidate in repo.snapshot_data.branch_list {
				if candidate.ref_name.starts_with('refs/remotes/') && branch_name(candidate.ref_name) == name {
					found = candidate.clone()
					break
				}
			}
			if found == none {
				for candidate in repo.snapshot_data.branch_list {
					if !candidate.ref_name.starts_with('refs/remotes/') && branch_name(candidate.ref_name) == name {
						found = candidate.clone()
						break
					}
				}
			}
			if branch := found {
				default_remote = branch.remote_name()
				if default_remote == none {
					if upstream := branch.upstream {
						default_remote = upstream.remote_name()
					}
				}
			}
		}
		mut head_remote := ?string(none)
		if head := (&repo.snapshot_data).branch {
			if upstream := head.upstream { head_remote = upstream.remote_name() }
		}
		op.paths.clear()
		for remote in remote_result.remotes {
			if ?string(remote.name) == default_remote || ?string(remote.name) == head_remote {
				op.paths << remote.name.clone()
			}
		}
		op.phase = 'auto_next'
		op.child_ids.clear()
		repo.operations[id] = op.clone()
	}
	if op.phase == 'auto_wait' {
		child := repo.operation_snapshot(op.child_ids[0]) or { return }
		if !child.complete { return }
		if failure := child.failure {
			cx.emit(HostEffect{ kind: 'log.debug', message: 'auto-fetch failed: ' + failure })
		}
		op.phase = 'auto_next'
		op.child_ids.clear()
	}
	if op.phase == 'auto_next' {
		if op.paths.len == 0 {
			repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
			return
		}
		remote := op.paths[0].clone()
		op.paths.delete(0)
		pending := repo.fetch(RepositoryRequest{ remote: remote, fetch_options: .remote }, mut cx) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		op.child_ids = [pending.request_id]
		op.phase = 'auto_wait'
		repo.operations[id] = op.clone()
	}
}
