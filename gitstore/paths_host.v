// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

pub struct PathQuery[T] implements IClone {
pub mut:
	ready        bool
	value        ?T
	failure      ?string
	request_id   u64
	completed_at u64
}

pub struct PathMetadata {
pub mut:
	is_dir bool
}

pub struct ConfirmedRootRepoMetadata implements IClone {
pub mut:
	common_dir         string
	repository_dir     string
	is_linked_worktree bool
	source_common_dir  ?string
}

pub struct PathDirectoryEntry implements IClone {
pub mut:
	path    string
	failure ?string
}

pub struct PathNativeResult implements IClone {
pub mut:
	text                string
	flag                bool
	metadata            ?PathMetadata
	repository_metadata ?ConfirmedRootRepoMetadata
	entries             []PathDirectoryEntry
	data                map[string]string
	failure             ?string
	// The host supplies completion order for buffer_unordered streams.
	completed_at u64
}

pub struct PathRequest implements IClone {
pub mut:
	id      u64
	kind    string
	path    string
	payload string
	// Native hosts honor this bound within a stream's group. Enqueuing a
	// request is not evidence that the filesystem operation has executed.
	max_parallel int
	group        string
}

pub struct PathLog implements IClone {
pub mut:
	level   string
	message string
}

pub struct AncestorRemoval implements IClone {
pub mut:
	id      u64
	current string
	base    string
	waiting u64
	parent  string
	done    bool
}

pub struct PathHost implements IClone {
pub mut:
	next_id          u64 = 1
	requests         []PathRequest
	results          map[string]PathNativeResult
	pending_ids      map[string]u64
	mutation_replies map[u64]PathNativeResult
	removals         map[u64]AncestorRemoval
	logs             []PathLog
	incomplete       bool
}

fn path_request_key(kind string, path string, payload string) string {
	return '${kind.len}:${kind}${path.len}:${path}${payload}'
}

fn (host &PathHost) result_snapshot(key string) ?PathNativeResult {
	if value := host.results[key] { return value.clone() }
	return none
}

pub fn (mut host PathHost) supply(kind string, path string, payload string, result PathNativeResult) {
	key := path_request_key(kind, path, payload)
	host.results[key] = result.clone()
	host.pending_ids.delete(key)
}

pub fn (mut host PathHost) complete(id u64, result PathNativeResult) {
	for request in host.requests {
		if request.id != id { continue }
		if request.kind == 'fs.remove_dir' {
			host.mutation_replies[id] = result.clone()
			return
		}
		host.supply(request.kind, request.path, request.payload, result)
		return
	}
}

fn (mut host PathHost) query(kind string, path string, payload string, max_parallel int, group string) PathQuery[PathNativeResult] {
	key := path_request_key(kind, path, payload)
	if value := host.result_snapshot(key) {
		return PathQuery[PathNativeResult]{ ready: true, value: value }
	}
	mut id := host.pending_ids[key] or { u64(0) }
	if id == 0 {
		id = host.next_id
		host.next_id++
		host.pending_ids[key] = id
		host.requests << PathRequest{ id: id, kind: kind.clone(), path: path.clone(), payload: payload.clone(), max_parallel: max_parallel, group: group.clone() }
	}
	host.incomplete = true
	return PathQuery[PathNativeResult]{ request_id: id }
}

fn (host &PathHost) removal_snapshot(id u64) ?AncestorRemoval {
	if operation := host.removals[id] { return operation.clone() }
	return none
}

fn (host &PathHost) mutation_reply_snapshot(id u64) ?PathNativeResult {
	if reply := host.mutation_replies[id] { return reply.clone() }
	return none
}

fn path_native(kind string, path string, mut host PathHost) PathQuery[PathNativeResult] {
	return host.query(kind, path, '', 0, 'path-probes')
}

// The mutating operation owns a continuation. Resume it by id rather than
// calling the constructor again, so native removals are never replayed.
pub fn remove_empty_managed_worktree_ancestors(child_path string, base_path string, mut host PathHost) PathQuery[bool] {
	id := host.next_id
	host.next_id++
	host.removals[id] = AncestorRemoval{ id: id, current: child_path.clone(), base: base_path.clone() }
	return resume_remove_empty_managed_worktree_ancestors(id, mut host)
}

pub fn resume_remove_empty_managed_worktree_ancestors(id u64, mut host PathHost) PathQuery[bool] {
	mut operation := host.removal_snapshot(id) or { return PathQuery[bool]{ ready: true, failure: 'unknown ancestor removal' } }
	if operation.done { return PathQuery[bool]{ ready: true, value: true, request_id: id } }
	for {
		if operation.waiting != 0 {
			if reply := host.mutation_reply_snapshot(operation.waiting) {
				host.mutation_replies.delete(operation.waiting)
				operation.waiting = 0
				failure_message := reply.failure or { '' }
				if reply.failure != none {
					host.logs << PathLog{ level: 'debug', message: 'Stopped removing managed worktree parent directories at ${operation.parent}: ${failure_message}' }
					operation.done = true
					host.removals[id] = operation.clone()
					return PathQuery[bool]{ ready: true, value: true, request_id: id }
				}
				host.logs << PathLog{ level: 'info', message: 'Removed empty managed worktree directory: ${operation.parent}' }
				operation.current = operation.parent.clone()
			} else {
				host.incomplete = true
				return PathQuery[bool]{ request_id: id }
			}
		}
		parent := PathStyle.local().parent(operation.current.clone()) or {
			operation.done = true
			host.removals[id] = operation.clone()
			return PathQuery[bool]{ ready: true, value: true, request_id: id }
		}
		if parent == operation.base || !PathStyle.local().starts_with(parent.clone(), operation.base) {
			operation.done = true
			host.removals[id] = operation.clone()
			return PathQuery[bool]{ ready: true, value: true, request_id: id }
		}
		request_id := host.next_id
		host.next_id++
		operation.parent = parent.clone()
		operation.waiting = request_id
		host.requests << PathRequest{ id: request_id, kind: 'fs.remove_dir', path: parent.clone(), payload: '{"recursive":false,"ignore_if_not_exists":true}', max_parallel: 1, group: 'remove-ancestors-${id}' }
		host.removals[id] = operation.clone()
		host.incomplete = true
		return PathQuery[bool]{ request_id: id }
	}
	return PathQuery[bool]{ request_id: id }
}
