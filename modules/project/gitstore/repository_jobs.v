// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn (repo &Repository) operation_snapshot(id u64) ?RepositoryOperation {
	if operation := repo.operations[id] { return operation.clone() }
	return none
}

fn repo_reply_result(reply HostReply) !RepositoryResult {
	if reply.cancelled { return error('operation canceled') }
	if failure := reply.failure { return error(failure) }
	if reply.payload == '' { return RepositoryResult{} }
	return json2.decode[RepositoryResult](reply.payload)!
}

fn (mut repo Repository) native_request(kind string, request RepositoryRequest, mut cx GitContext) u64 {
	mut args := request.clone()
	key := args.data['repository_state_key'] or { repo.state_key() }
	state := repository_context_state(&cx, key.clone()) or { repo.state.clone() }
	args.data['repository_state_key'] = key.clone()
	args.data['backend_id'] = state.local.backend_id.str()
	args.data['fs_id'] = state.local.fs_id.str()
	if state.kind == .local { args.environment = state.local.environment.clone() }
	payload := if kind.starts_with('rpc.') {
		json2.encode(repository_rpc_payload(kind.clone(), &args, repo.snapshot_data.id, state.remote.project_id),
			escape_unicode: true
			time_as_unix:   true
		)
	} else {
		json2.encode(args.clone(), escape_unicode: true, time_as_unix: true)
	}
	return cx.request(HostRequest{ kind: kind, repository_id: repo.snapshot_data.id, project_id: state.remote.project_id, client_id: state.remote.client_id, backend_id: state.local.backend_id, fs_id: state.local.fs_id, buffer_id: args.buffer_id, paths: args.paths.clone(), payload: payload })
}

fn (mut repo Repository) native_operation_request(op &RepositoryOperation, kind string, request RepositoryRequest, mut cx GitContext) u64 {
	mut args := request.clone()
	args.data['repository_state_key'] = op.state_key.clone()
	return repo.native_request(kind, args, mut cx)
}

fn (mut repo Repository) store_request(kind string, operation &RepositoryOperation, mut cx GitContext) u64 {
	id := cx.allocate_id()
	repo.store_continuations << StoreContinuation{
		id:              id
		kind:            kind
		operation_id:    operation.id
		paths:           operation.request.paths.clone()
		buffer_id:       operation.request.buffer_id
		operation_count: operation.request.hunk_staging_operation_count
		stage:           operation.request.staged
		success:         operation.failure == none
		payload:         json2.encode(operation.request.clone(),
			escape_unicode: true
			time_as_unix:   true
		)
	}
	return id
}

pub fn (mut repo Repository) complete_store_continuation(id u64, reply HostReply, mut cx GitContext) {
	cx.complete(id, reply)
	repo.advance(mut cx)
}

pub fn (mut repo Repository) send_job(description string, status ?string, kind string, request RepositoryRequest, mut cx GitContext) Pending[RepositoryResult] {
	return repo.send_keyed_job(description, none, status, kind, request, mut cx)
}

pub fn (mut repo Repository) send_keyed_job(description string, key ?GitJobKey, status ?string, kind string, request RepositoryRequest, mut cx GitContext) Pending[RepositoryResult] {
	id := cx.allocate_id()
	op := RepositoryOperation{
		id:                    id
		kind:                  kind
		request:               request.clone()
		phase:                 'queued'
		worker_generation:     repo.worker_generation
		state_key:             repo.state_key()
		downstream_generation: cx.downstream_generations[repo.git_store_id]
		downstream_enabled:    if kind in [
			'schedule_scan',
			'paths_changed',
		] {
			request.force
		} else {
			cx.downstream_enabled[repo.git_store_id] or { repo.downstream_enabled }
		}
	}
	repo.operations[id] = op
	repo.enqueue_existing_operation(id, description, key, status)
	return Pending[RepositoryResult]{ request_id: id }
}

fn (mut repo Repository) enqueue_existing_operation(operation_id u64, description string, key ?GitJobKey, status ?string) {
	job_id := repo.job_id
	repo.job_id++
	mut op := repo.operation_snapshot(operation_id) or { return }
	op.job_id = job_id
	op.worker_generation = repo.worker_generation
	op.state_key = repo.state_key()
	op.phase = 'queued'
	repo.operations[operation_id] = op.clone()
	job := GitJob{ id: job_id, operation_id: operation_id, key: key, status: status, description: description.clone() }
	label := if k := (&job).key { ?string(format_job_key(k)) } else { ?string(none) }
	repo.debug_jobs << GitJobDebugEntry{ id: job_id, description: description, key: label }
	repo.jobs << job.clone()
}

fn (mut repo Repository) detached_operation(kind string, request RepositoryRequest, limited bool, mut cx GitContext) Pending[RepositoryResult] {
	id := cx.allocate_id()
	repo.operations[id] = RepositoryOperation{
		id:                id
		kind:              kind
		request:           request.clone()
		phase:             if limited {
			'permit'
		} else {
			'start'
		}
		worker_generation: repo.worker_generation
		state_key:         repo.state_key()
		limited:           limited
	}
	return Pending[RepositoryResult]{ request_id: id }
}

fn (mut repo Repository) immediate_result(result RepositoryResult) Pending[RepositoryResult] {
	return Pending[RepositoryResult]{ value: result.clone() }
}

pub fn (mut repo Repository) spawn_job_with_tracking(kind string, request RepositoryRequest, status PendingGitStatus, job_key ?GitJobKey, description ?string, mut cx GitContext) Pending[RepositoryResult] {
	tracked := repo.new_pending_ops_for_paths(request.paths.clone(), status)
	result := repo.send_keyed_job(kind, job_key, description, kind, request, mut cx)
	mut op := repo.operation_snapshot(result.request_id) or { return result }
	op.tracked = tracked
	repo.operations[op.id] = op.clone()
	return result
}

pub fn (mut repo Repository) finish_operation(id u64, mut cx GitContext) !Pending[RepositoryResult] {
	repo.advance(mut cx)
	op := repo.operation_snapshot(id) or { return error('repository operation no longer exists') }
	if !op.complete { return Pending[RepositoryResult]{ request_id: id } }
	if failure := op.failure { return error(failure) }
	if result := op.result {
		return Pending[RepositoryResult]{ request_id: id, value: result.clone() }
	}
	return Pending[RepositoryResult]{ request_id: id, value: RepositoryResult{} }
}

pub fn (mut repo Repository) complete_operation(native_request_id u64, reply HostReply, mut cx GitContext) {
	cx.complete(native_request_id, reply)
	repo.advance(mut cx)
}

fn (mut repo Repository) finish_repository_operation(id u64, result RepositoryResult, failure ?string, cancelled bool, mut cx GitContext) {
	mut op := repo.operation_snapshot(id) or { return }
	if op.complete { return }
	op.complete = true
	op.cancelled = cancelled
	op.failure = failure
	op.result = result.clone()
	// A canceled tracked oneshot is a skipped operation, not an error returned
	// to callers; genuine failures retain Error on each affected path.
	if op.tracked.len > 0 && cancelled { op.failure = none }
	if op.kind == 'load_diff_bases' && (cancelled || op.failure != none) {
		if loads := repo.diff_base_loads[id] {
			for load in loads { cx.complete(load.completion_id, HostReply{ cancelled: true }) }
			repo.diff_base_loads.delete(id)
		}
		if op.phase == 'diff_bases' && op.waits.len > 0 {
			if batch := cx.diff.base_load_jobs[op.waits[0]] {
				for load in batch.loads {
					if cx.reply(load.completion_id) == none {
						cx.complete(load.completion_id, HostReply{ cancelled: true })
					}
				}
				cx.diff.base_load_jobs.delete(op.waits[0])
				cx.emit(HostEffect{ kind: 'task.cancel', id: batch.id, repository_id: repo.snapshot_data.id })
			}
		}
	}
	status := if cancelled {
		PendingJobStatus.skipped
	} else if op.failure != none {
		PendingJobStatus.error
	} else {
		PendingJobStatus.finished
	}
	for tracked in op.tracked {
		if current := repo.pending_ops_for_path(tracked.path.clone()) {
			mut ops := current.clone()
			for mut pending in ops.ops {
				if pending.id == tracked.id { pending.job_status = status }
			}
			repo.pending_operations[tracked.path] = ops.clone()
		}
	}
	if askpass := op.askpass_operation {
		mut guard := RemoteAskPassOperation{ askpass_id: askpass }
		guard.drop(mut repo, mut cx)
	}
	if job_id := op.job_id {
		if !(cancelled && repo.worker_closed) {
			for mut entry in repo.debug_jobs {
				if entry.id == job_id {
					entry.status = if cancelled { .skipped } else { .finished }
				}
			}
		}
		if repo.active_job == ?u64(job_id) { repo.active_job = none }
		repo.active_jobs.delete(job_id)
	}
	if op.limited && op.phase != 'permit' {
		count := cx.object_reads_running[repo.git_store_id] or { 0 }
		if count > 0 { cx.object_reads_running[repo.git_store_id] = count - 1 }
	}
	if op.kind == 'auto_fetch' {
		if generation := op.request.index {
			if generation == repo.auto_fetch_state.generation && repo.auto_fetch_state.enabled && repo.alive {
				if message := (&op).failure {
					cx.emit(HostEffect{ kind: 'log.debug', message: 'auto-fetch failed: ' + message })
				}
				repo.schedule_auto_fetch_tick(mut cx)
			}
		}
	}
	if op.kind == 'fetch_unshallow' {
		repo.unshallow = if op.failure == none && !cancelled { .unshallowed } else { .idle }
		repo.notify(mut cx)
	}
	repo.operations[id] = op.clone()
	repo.notify(mut cx)
}

// The serial worker drains queued jobs before executing the next one. A keyed
// job is skipped if a newer queued job has the same key, even across unkeyed jobs.
pub fn (mut repo Repository) advance(mut cx GitContext) {
	repo.advance_worker_initialization(mut cx)
	repo.advance_graphs(mut cx)
	repo.advance_commit_data_reader(mut cx)
	ids := repo.operations.keys()
	for id in ids {
		op := repo.operation_snapshot(id) or { continue }
		if !op.complete && op.job_id == none { repo.advance_repository_operation(id, mut cx) }
	}
	if active := repo.active_job {
		for id in ids {
			op := repo.operation_snapshot(id) or { continue }
			if op.job_id == ?u64(active) && !op.complete {
				repo.advance_repository_operation(id, mut cx)
				break
			}
		}
	}
	if repo.active_job != none || !repo.state.ready || repo.initialization_phase == 'providers' {
		return
	}
	for repo.jobs.len > 0 {
		job := repo.jobs[0].clone()
		repo.jobs.delete(0)
		if repo.worker_closed {
			repo.finish_repository_operation(job.operation_id, RepositoryResult{}, 'operation canceled', true, mut cx)
			continue
		}
		mut skipped := false
		if key := (&job).key {
			for next in repo.jobs {
				if next.key == ?GitJobKey(key) {
					skipped = true
					break
				}
			}
		}
		if skipped {
			repo.finish_repository_operation(job.operation_id, RepositoryResult{}, 'operation canceled', true, mut cx)
			continue
		}
		if failure := (&repo.state).failure {
			repo.finish_repository_operation(job.operation_id, RepositoryResult{}, failure, false, mut cx)
			continue
		}
		repo.active_job = job.id
		for mut entry in repo.debug_jobs { if entry.id == job.id { entry.status = .running } }
		if status := (&job).status {
			repo.active_jobs[job.id] = JobInfo{ start: cx.now_ms, message: status.clone() }
		}
		mut op := repo.operation_snapshot(job.operation_id) or { continue }
		op.phase = 'start'
		repo.operations[op.id] = op.clone()
		repo.notify(mut cx)
		repo.advance_repository_operation(op.id, mut cx)
		if repo.active_job != none { break }
	}
}

fn (mut repo Repository) advance_worker_initialization(mut cx GitContext) {
	if repo.state.kind != .local { return }
	if repo.initialization_phase == 'providers' {
		id := repo.worker_initialization or { return }
		reply := cx.take_reply(id) or { return }
		repo_reply_result(reply) or {
			cx.emit(HostEffect{ kind: 'log.error', repository_id: repo.snapshot_data.id, message: err.msg() })
			RepositoryResult{}
		}
		repo.worker_initialization = none
		repo.initialization_phase = 'ready'
		return
	}
	if repo.state.ready {
		if repo.state.failure != none { repo.worker_closed = true }
		return
	}
	pending := advance_repository_initialization(repo.state_key(), mut cx) or {
		repo.state.ready = true
		repo.state.failure = err.msg()
		repo.worker_closed = true
		repo.worker_initialization = none
		cx.emit(HostEffect{ kind: 'log.error', repository_id: repo.snapshot_data.id, message: err.msg() })
		return
	}
	if state := pending.value {
		repo.state = state.clone()
		repo.worker_initialization = none
		if failure := (&repo.state).failure {
			repo.worker_closed = true
			cx.emit(HostEffect{ kind: 'log.error', repository_id: repo.snapshot_data.id, message: failure })
		} else if cx.provider_registry_id != 0 {
			repo.initialization_phase = 'providers'
			repo.worker_initialization = repo.native_request('hosting.register_additional_providers', RepositoryRequest{ index: cx.provider_registry_id }, mut cx)
		} else {
			repo.initialization_phase = 'ready'
		}
	} else if initialization := repository_initialization_snapshot(&cx, repo.state_key()) {
		repo.worker_initialization = initialization.request_id
		repo.initialization_phase = initialization.phase.clone()
	}
}

pub fn (repo &Repository) state_key() string {
	return '${repo.git_store_id}:${repo.snapshot_data.id}:${repo.worker_generation}'
}

fn repository_captured_state(key string, current &RepositoryState, mut cx GitContext) ?RepositoryState {
	if key == '' { return current.clone() }
	if state := repository_context_state(&cx, key.clone()) { return state.clone() }
	pending := advance_repository_initialization(key, mut cx) or {
		return RepositoryState{ kind: .local, ready: true, failure: err.msg() }
	}
	if state := pending.value { return state.clone() }
	return none
}

pub fn advance_repository_initialization(key string, mut cx GitContext) !Pending[RepositoryState] {
	if state := repository_context_state(&cx, key.clone()) {
		return Pending[RepositoryState]{ value: state.clone() }
	}
	mut init := repository_initialization_snapshot(&cx, key.clone()) or { return error('repository state is no longer available') }
	for !init.state.ready {
		reply := cx.take_reply(init.request_id) or {
			cx.repository_initializations[key] = init.clone()
			return Pending[RepositoryState]{ request_id: init.request_id }
		}
		result := repo_reply_result(reply) or {
			if init.phase in ['which_path', 'which_global'] {
				RepositoryResult{}
			} else {
				init.state.ready = true
				init.state.failure = if init.phase == 'open' {
					'opening repository at ' + init.options.snapshot.dot_git_abs_path + ': ' + err.msg()
				} else {
					err.msg()
				}
				cx.repository_initializations[key] = init.clone()
				cx.repository_states[key] = init.state.clone()
				return Pending[RepositoryState]{ value: init.state.clone() }
			}
		}
		if init.phase == 'environment' {
			if !result.flag {
				cx.emit(HostEffect{ kind: 'log.error', message: 'failed to get working directory environment for repository ' + init.options.snapshot.work_directory_abs_path })
			}
			init.state.local.environment = result.environment.clone()
			search := result.environment['PATH']
			has_path := 'PATH' in result.environment
			init.phase = if has_path { 'which_path' } else { 'which_global' }
			init.request_id = cx.request(HostRequest{
				kind:          'process.' + init.phase
				repository_id: init.options.snapshot.id
				payload:       json2.encode(RepositoryRequest{
					path: init.options.snapshot.work_directory_abs_path.clone()
					text: if has_path {
						?string(search)
					} else {
						?string(none)
					}
					name: 'git'
				},
					escape_unicode: true
					time_as_unix:   true
				)
			})
		} else if init.phase == 'which_path' && result.text == none {
			init.phase = 'which_global'
			init.request_id = cx.request(HostRequest{
				kind:          'process.which_global'
				repository_id: init.options.snapshot.id
				payload:       json2.encode(RepositoryRequest{ name: 'git' },
					escape_unicode: true
					time_as_unix:   true
				)
			})
		} else if init.phase in ['which_path', 'which_global'] {
			init.state.local.git_binary_path = result.text
			init.phase = 'open'
			init.request_id = cx.request(HostRequest{
				kind:          'fs.open_repo'
				repository_id: init.options.snapshot.id
				payload:       json2.encode(RepositoryRequest{
					path: init.options.snapshot.dot_git_abs_path.clone()
					text: result.text
					data: {
						'fs_id':                init.options.fs_id.str()
						'repository_state_key': key.clone()
					}
				},
					escape_unicode: true
					time_as_unix:   true
				)
			})
		} else if init.phase == 'open' {
			init.state.local.backend_id = result.id
			init.state.ready = true
			cx.emit(HostEffect{
				kind:          'git.set_trusted'
				repository_id: init.options.snapshot.id
				payload:       json2.encode(RepositoryRequest{
					index: result.id
					force: init.options.is_trusted
					data:  {
						'repository_state_key': key.clone()
					}
				},
					escape_unicode: true
					time_as_unix:   true
				)
			})
		}
		cx.repository_initializations[key] = init.clone()
	}
	cx.repository_states[key] = init.state.clone()
	return Pending[RepositoryState]{ value: init.state.clone() }
}

fn repository_context_state(cx &GitContext, key string) ?RepositoryState {
	if value := cx.repository_states[key] { return value.clone() }
	return none
}

fn repository_initialization_snapshot(cx &GitContext, key string) ?RepositoryInitialization {
	if value := cx.repository_initializations[key] { return value.clone() }
	return none
}
