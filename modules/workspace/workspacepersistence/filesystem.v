// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

pub struct OwnedLease {
pub:
	value ?NativeLease
}

pub fn (lease &OwnedLease) clone() OwnedLease {
	if value := lease.value { return OwnedLease{ value: value.clone() } }
	return OwnedLease{}
}

pub fn (lease &OwnedLease) identity() !u64 {
	if value := lease.value {
		if value.native_id() != 0 { return value.native_id() }
	}
	return error('Filesystem adapter has no owning native lease')
}

pub enum FsOperation {
	metadata
	repository_group_path
}

pub struct FsRequest implements IClone {
pub:
	id        u64
	operation FsOperation
	path      string
	lease     OwnedLease
}

pub struct FsReply implements IClone {
pub:
	request_id      u64
	operation       FsOperation
	error           ?string
	exists          bool
	is_dir          bool
	discovered_path ?string
}

// Native filesystem and git-store discovery are the only asynchronous external
// calls. The bridge consumes requests and supplies actual terminal replies.
// V owns every continuation and every decision after a reply.
pub struct FsContext {
pub:
	lease OwnedLease
pub mut:
	next_request_id u64 = 1
	requests        map[u64]FsRequest
	replies         map[u64]FsReply
	cancellations   []u64
}

pub fn new_fs_context(lease NativeLease) FsContext {
	return FsContext{ lease: OwnedLease{ value: lease } }
}

pub fn (mut fs FsContext) request(operation FsOperation, path string) !u64 {
	fs.lease.identity()!
	id := fs.next_request_id
	fs.next_request_id++
	fs.requests[id] = FsRequest{ id: id, operation: operation, path: path, lease: fs.lease.clone() }
	return id
}

pub fn (mut fs FsContext) complete(reply FsReply) ! {
	request := fs.requests[reply.request_id] or { return error('Unknown or canceled filesystem request ${reply.request_id}') }
	if request.operation != reply.operation {
		return error('Filesystem reply kind does not match its request')
	}
	if reply.request_id in fs.replies { return error('Filesystem request already completed') }
	fs.replies[reply.request_id] = reply.clone()
}

pub fn (mut fs FsContext) take_reply(request_id u64) ?FsReply {
	reply := fs.replies[request_id] or { return none }
	fs.replies.delete(request_id)
	fs.requests.delete(request_id)
	return reply.clone()
}

pub fn (mut fs FsContext) cancel(request_id u64) {
	if request_id in fs.requests { fs.cancellations << request_id }
	fs.requests.delete(request_id)
	fs.replies.delete(request_id)
}

pub struct PathCheckTask implements IClone {
pub mut:
	paths      []string
	lease      OwnedLease
	index      int
	any_dir    bool
	request_id ?u64
	done       bool
	result     bool
	error      ?string
}

// Rust: persistence.rs:2093
pub fn all_paths_exist_with_a_directory(paths []string, mut fs FsContext) PathCheckTask {
	mut task := PathCheckTask{ paths: paths.clone(), lease: fs.lease.clone() }
	task.advance(mut fs)
	return task
}

pub fn (mut task PathCheckTask) advance(mut fs FsContext) {
	if task.done { return }
	for {
		if id := task.request_id {
			reply := fs.take_reply(id) or { return }
			task.request_id = none
			// Source maps an actual metadata error or missing file to false.
			if reply.error != none || !reply.exists {
				task.done = true
				task.result = false
				task.lease = OwnedLease{}
				return
			}
			task.any_dir = task.any_dir || reply.is_dir
			task.index++
		}
		if task.index == task.paths.len {
			task.done = true
			task.result = task.any_dir
			task.lease = OwnedLease{}
			return
		}
		id := fs.request(.metadata, task.paths[task.index].clone()) or {
			task.error = err.msg()
			task.done = true
			task.lease = OwnedLease{}
			return
		}
		task.request_id = id
		return
	}
}

pub fn (mut task PathCheckTask) cancel(mut fs FsContext) {
	if id := task.request_id { fs.cancel(id) }
	task.request_id = none
	task.done = true
	task.lease = OwnedLease{}
}

pub struct DiscoveryResult implements IClone {
pub:
	ready bool
	path  ?string
}

pub struct IdentityTask implements IClone {
pub mut:
	paths          PathList
	hint           ?PathList
	lease          OwnedLease
	root_paths     []string
	requests       []u64
	discovered     []DiscoveryResult
	apply_fallback bool
	done           bool
	result         ?PathList
	error          ?string
}

// Rust: persistence.rs:2919
pub fn local_workspace_identity(paths PathList, hint ?PathList, mut fs FsContext) IdentityTask {
	if contains_wsl_path(paths.clone()) {
		return IdentityTask{ paths: paths.clone(), hint: hint, apply_fallback: true, done: true, result: hint or { paths.clone() } }
	}
	mut task := resolve_local_workspace_identity(paths, hint, mut fs)
	task.apply_fallback = true
	if task.done && task.error == none { task.apply_identity_fallback() }
	return task
}

// Rust: persistence.rs:2934
pub fn resolve_local_workspace_identity(paths PathList, hint ?PathList, mut fs FsContext) IdentityTask {
	roots := paths.ordered_paths()
	mut task := IdentityTask{ paths: paths.clone(), hint: hint, root_paths: roots.clone(), lease: fs.lease.clone() }
	// join_all starts every root discovery before waiting, and preserves source
	// input order regardless of native completion order.
	for root in roots {
		id := fs.request(.repository_group_path, root) or {
			for request in task.requests { fs.cancel(request) }
			task.error = err.msg()
			task.done = true
			task.lease = OwnedLease{}
			return task
		}
		task.requests << id
		task.discovered << DiscoveryResult{}
	}
	task.advance(mut fs)
	return task
}

pub fn (mut task IdentityTask) advance(mut fs FsContext) {
	if task.done { return }
	mut all_ready := true
	for index, request in task.requests {
		if task.discovered[index].ready { continue }
		if reply := fs.take_reply(request) {
			task.discovered[index] = DiscoveryResult{
				ready: true
				path:  if reply.error == none {
					reply.discovered_path
				} else {
					none
				}
			}
		} else {
			all_ready = false
		}
	}
	if !all_ready { return }
	mut any_discovered := false
	for item in task.discovered {
		if item.path != none {
			any_discovered = true
			break
		}
	}
	if any_discovered {
		mut hinted_paths := []string{}
		if hint := task.hint {
			if hint.paths.len == task.root_paths.len { hinted_paths = hint.ordered_paths() }
		}
		mut identity_paths := []string{}
		for index, root in task.root_paths {
			identity_paths << task.discovered[index].path or {
				if index < hinted_paths.len {
					hinted_paths[index].clone()
				} else {
					root.clone()
				}
			}
		}
		task.result = new_path_list(identity_paths)
	}
	task.done = true
	task.lease = OwnedLease{}
	if task.apply_fallback { task.apply_identity_fallback() }
}

fn (mut task IdentityTask) apply_identity_fallback() {
	if task.result == none { task.result = task.hint or { task.paths.clone() } }
}

pub fn (mut task IdentityTask) cancel(mut fs FsContext) {
	for request in task.requests { fs.cancel(request) }
	task.done = true
	task.lease = OwnedLease{}
}
