// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub fn (mut cx WorktreeContext) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (cx &WorktreeContext) state(id u64) ?WorktreeState {
	if !cx.alive(id) { return none }
	if state := cx.states[id] { return state.clone() }
	return none
}

pub fn (cx &WorktreeContext) task(id u64) ?WorktreeTask {
	if task := cx.tasks[id] { return task.clone() }
	return none
}

// Taking a terminal future result transfers its File owners out of the
// context. A read-only task() inspection clones them without consuming it.
pub fn (mut cx WorktreeContext) take_task(id u64) ?WorktreeTask {
	cx.drain_file_releases()
	task := cx.task(id) or { return none }
	if task.status == .pending { return none }
	cx.tasks.delete(id)
	return task
}

pub fn (mut cx WorktreeContext) drop_task(id u64) {
	cx.cancel_task(id)
	cx.tasks.delete(id)
	cx.drain_file_releases()
}

pub fn (cx &WorktreeContext) alive(id u64) bool {
	return !cx.closed && (cx.strong_refs[id] or { 0 }) > cx.pending_file_releases(id)
}

pub fn (mut cx WorktreeContext) retain(id u64) !u64 {
	cx.drain_file_releases()
	if !cx.alive(id) { return error('worktree was dropped') }
	lease := cx.allocate_id()
	cx.entity_leases[lease] = id
	cx.strong_refs[id] = (cx.strong_refs[id] or { 0 }) + 1
	return lease
}

pub fn (mut cx WorktreeContext) release_lease(lease u64) {
	if id := cx.entity_leases[lease] {
		cx.entity_leases.delete(lease)
		cx.release(id)
	}
}

pub fn (mut cx WorktreeContext) release(id u64) {
	cx.drain_file_releases()
	count := cx.strong_refs[id] or { return }
	if count > 1 {
		cx.strong_refs[id] = count - 1
		return
	}
	cx.strong_refs.delete(id)
	state := (cx.states[id] or { return }).clone()
	Worktree{ id: id, kind: state.handle.kind }.stop_observing_updates(mut cx)
	cx.stop_scanner(id)
	for subscription in state.snapshot_subscriptions {
		cx.fail_task(subscription.task_id, 'worktree was dropped')
	}
	for waiter in state.scan_waiters { cx.finish_task(waiter) }
	if state.handle.kind == .remote { state.fs.release(state.client) or { cx.logs << err.msg() } }
	for task_id in cx.tasks.keys() {
		task := cx.task(task_id) or { continue }
		if task.worktree_id != id || task.status != .pending { continue }
		match task.kind {
			.barrier, .scan_complete { cx.finish_task(task_id) }
			.wait_snapshot, .refresh_entry, .remote_insert {
				cx.fail_task(task_id, 'worktree was dropped')
			}
			else {
				// FS/client captures belong to these futures independently of the
				// weak entity. Their continuations check the next actual upgrade.
			}
		}
	}
	cx.states.delete(id)
}

fn (mut cx WorktreeContext) stop_scanner(id u64) {
	if scanner := cx.scanners[id] {
		for request in scanner.scan_requests {
			for barrier in request.done { cx.finish_task(barrier) }
		}
		for request in scanner.prefix_requests {
			for barrier in request.done { cx.finish_task(barrier) }
		}
		for barrier in scanner.after_scan_barriers { cx.finish_task(barrier) }
		for status in scanner.statuses {
			for barrier in status.barriers { cx.finish_task(barrier) }
		}
		if lease := scanner.watcher.lease { scanner.fs.release(lease) or { cx.logs << err.msg() } }
		if lease := scanner.global_ignore_watcher {
			scanner.fs.release(lease) or { cx.logs << err.msg() }
		}
		cx.scanners.delete(id)
	}
}

pub fn (mut cx WorktreeContext) emit(event Event) { cx.events << event }

pub fn (mut cx WorktreeContext) notify(id u64) { cx.notifications << id }

pub fn (mut cx WorktreeContext) request(input NativeRequest) u64 {
	if cx.closed { panic('worktree context is closed') }
	id := cx.allocate_id()
	mut request := input.clone()
	request.id = id
	cx.live_requests[id] = request.clone()
	cx.requests << request
	return id
}

pub fn (mut cx WorktreeContext) take_requests() []NativeRequest {
	requests := cx.requests.clone()
	cx.requests.clear()
	return requests
}

pub fn (mut cx WorktreeContext) complete_request(id u64, reply NativeReply) ! {
	cx.drain_file_releases()
	if id !in cx.live_requests || id in cx.replies {
		return error('unknown, cancelled, or already completed request')
	}
	cx.replies[id] = reply
}

fn (mut cx WorktreeContext) take_reply(id u64) ?NativeReply {
	reply := cx.replies[id] or { return none }
	cx.replies.delete(id + u64(0))
	cx.live_requests.delete(id + u64(0))
	cx.requests = cx.requests.filter(it.id != id)
	return reply.clone()
}

pub fn (mut cx WorktreeContext) cancel_request(id u64) {
	if id !in cx.live_requests { return }
	cx.cancelled_requests << id + u64(0)
	cx.live_requests.delete(id + u64(0))
	cx.replies.delete(id + u64(0))
	cx.requests = cx.requests.filter(it.id != id)
}

fn (mut cx WorktreeContext) begin_task(worktree_id u64, kind TaskKind) !WorktreeTask {
	cx.drain_file_releases()
	state := cx.state(worktree_id) or { return error('worktree was dropped') }
	resource := if state.handle.kind == .local { state.fs.resource } else { state.client }
	retained := if kind in [.barrier, .wait_snapshot, .scan_complete, .refresh_entry, .remote_insert] {
		[]NativeLease{}
	} else {
		[state.fs.retain(resource)!]
	}
	captured_resource := if state.handle.kind == .local && retained.len > 0 {
		retained[0]
	} else {
		NativeLease{}
	}
	captured := FsBridge{ resource: captured_resource, style: state.fs.style, execute: state.fs.execute, retain_native: state.fs.retain_native, release_native: state.fs.release_native }
	return WorktreeTask{
		id:              cx.allocate_id()
		worktree_id:     worktree_id
		worktree_kind:   state.handle.kind
		kind:            kind
		retained:        retained
		native_fs:       captured
		rpc_project_id:  state.project_id
		rpc_worktree_id: state.remote_snapshot.worktree_id
		root_path:       if state.handle.kind == .local {
			state.local_snapshot.snapshot.root_path.clone()
		} else {
			state.remote_snapshot.root_path.clone()
		}
	}
}

fn (mut cx WorktreeContext) store_task(task WorktreeTask) u64 {
	id := task.id
	cx.tasks[id] = task
	return id
}

pub fn (mut cx WorktreeContext) finish_task(id u64) {
	mut task := cx.task(id) or { return }
	if task.status != .pending { return }
	task.status = .ready
	cx.finalize_task(mut task)
	cx.tasks[id] = task
}

pub fn (mut cx WorktreeContext) fail_task(id u64, message string) {
	mut task := cx.task(id) or { return }
	if task.status != .pending { return }
	task.status = .failed
	task.failure = message
	if waiting := task.waiting { cx.cancel_request(waiting) }
	cx.finalize_task(mut task)
	cx.tasks[id] = task
}

pub fn (mut cx WorktreeContext) cancel_task(id u64) {
	mut task := cx.task(id) or { return }
	if task.status != .pending { return }
	task.status = .cancelled
	if waiting := task.waiting { cx.cancel_request(waiting) }
	cx.finalize_task(mut task)
	cx.tasks[id] = task
}

fn (mut cx WorktreeContext) finalize_task(mut task WorktreeTask) {
	mut children := task.waits.clone()
	if child := task.child { children << child }
	task.waits.clear()
	task.child = none
	retained := task.retained.clone()
	entity_lease := task.entity_lease
	retain_worktree := task.retain_worktree
	native_fs := task.native_fs.clone()
	source_fs := task.source_fs.clone()
	task.retained.clear()
	task.entity_lease = 0
	task.retain_worktree = false
	task.native_fs = FsBridge{}
	task.source_fs = FsBridge{}
	// Publish the settled state before dropping the last strong reference: the
	// resulting worktree destruction can revisit pending task records.
	cx.tasks[task.id] = task.clone()
	if task.status in [.failed, .cancelled] {
		for child in children { cx.cancel_task(child) }
	}
	for index, lease in retained {
		if task.kind == .copy_external_entries && task.worktree_kind == .remote && index > 0 {
			source_fs.release(lease) or { cx.logs << err.msg() }
		} else {
			native_fs.release(lease) or { cx.logs << err.msg() }
		}
	}
	if entity_lease != 0 { cx.release_lease(entity_lease) }
	if retain_worktree { cx.release(task.worktree_id) }
}

fn (mut cx WorktreeContext) request_fs(mut task WorktreeTask, request FsRequest) {
	mut fs_request := request.clone()
	if fs_request.resource.token == 0 {
		fs_request.resource = if task.retained.len > 0 {
			task.retained[0]
		} else {
			task.native_fs.resource
		}
	}
	task.waiting = cx.request(NativeRequest{ kind: .filesystem, worktree_id: task.worktree_id, resource: fs_request.resource, fs: fs_request, fs_execute: task.native_fs.execute })
}

fn (mut cx WorktreeContext) request_rpc(mut task WorktreeTask, request RpcRequest) {
	resource := if task.retained.len > 0 { task.retained[0] } else { NativeLease{} }
	task.waiting = cx.request(NativeRequest{ kind: .rpc, worktree_id: task.worktree_id, resource: resource, rpc: request })
}

pub fn (mut cx WorktreeContext) poll_native_synchronously() {
	cx.drain_file_releases()
	// This optional host pump runs only the primitive FsBridge calls. Source-local
	// task continuations still advance separately and RPC/observer work stays pending.
	requests := cx.take_requests()
	for request in requests {
		if request.kind != .filesystem {
			cx.requests << request
			continue
		}
		if request.id !in cx.live_requests { continue }
		reply := request.fs_execute(request.fs) or {
			cx.complete_request(request.id, NativeReply{ failure: err.msg() }) or {}
			continue
		}
		cx.complete_request(request.id, NativeReply{ fs: reply }) or {}
	}
}

pub fn (mut cx WorktreeContext) advance(now_ms i64) {
	cx.drain_file_releases()
	if cx.closed { return }
	cx.now_ms = now_ms
	cx.advance_detached_observers()
	for id in cx.states.keys() {
		cx.apply_remote_updates(id)
		cx.advance_observer(id)
	}
	for id in cx.scanners.keys() {
		mut scanner := cx.scanners[id] or { continue }
		scanner.next_entry_id = cx.next_entry_id
		scanner.run(now_ms)
		generation := scanner.generation
		cx.next_entry_id = scanner.next_entry_id
		statuses := scanner.statuses.clone()
		scanner.statuses.clear()
		cx.logs << scanner.logs
		scanner.logs.clear()
		cx.scanners[id] = scanner
		for status in statuses {
			current := cx.state(id) or {
				for barrier in status.barriers { cx.finish_task(barrier) }
				continue
			}
			if current.scanner_generation != generation {
				for barrier in status.barriers { cx.finish_task(barrier) }
				continue
			}
			cx.apply_scan_state(id, status)
		}
	}
	mut task_ids := cx.tasks.keys()
	task_ids.sort()
	for id in task_ids { cx.advance_task(id) }
}
