// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

fn (value &WorktreeStore) authorized_entry(id u64, missing string) !WorktreeAndEntry {
	mut guard := read_recover(value.state())
	if guard.get().downstream.len == 0 {
		guard.drop()
		return error('no downstream client')
	}
	project_id := guard.get().downstream[0].project_id
	guard.drop()
	found := value.worktree_and_entry_for_id(id) or { return error(missing) }
	if found.entry.borrow().is_private && project_id != remote_server_project_id {
		drop_owned(found)
		return error('entry is private')
	}
	return found
}

fn (value &WorktreeStore) direct_response(tree Worktree, request ProtocolRequest, kind TreeCallKind) Task {
	result := pending_task()
	value.api().borrow().spawn(Job{ kind: .protocol, api: value.api().clone(), completion: [result.clone()], retained_stores: [value.clone()], trees: [tree], request: JobRequest{ protocol: [request], tree_call: kind } })
	return result
}

fn (value &WorktreeStore) response_after(task Task, scan_id u64) Task {
	result := pending_task()
	value.api().borrow().spawn(Job{ kind: .protocol, api: value.api().clone(), completion: [result.clone()], retained_stores: [value.clone()], dependencies: [task], request: JobRequest{ scan_id: scan_id } })
	return result
}

fn (job &Job) execute_protocol() !Output {
	if job.dependencies.len > 0 {
		poll := job.dependencies[0].poll()!
		if poll.pending { return error('dependent task is not ready') }
		result := Output{ protocol: [ProtocolReply{ entries: poll.output.entries.clone(), worktree_scan_id: job.request.scan_id }] }
		drop_owned(poll)
		return result
	}
	reply := tree_invoke(&job.trees[0], TreeCall{ kind: job.request.tree_call, protocol: job.request.protocol.clone() })!
	if reply.protocol.len == 0 {
		drop_owned(reply)
		return error('native worktree protocol response missing')
	}
	result := Output{ protocol: reply.protocol.clone() }
	drop_owned(reply)
	return result
}

pub fn (value &WorktreeStore) handle_create_project_entry(request ProtocolRequest) Task {
	tree := value.worktree_for_id(request.worktree_id) or { return failed_task(error('worktree not found')) }
	return value.direct_response(tree, request, .handle_create)
}

pub fn (value &WorktreeStore) handle_copy_project_entry(request ProtocolRequest) Task {
	path := path_call(value.api(), Call{ kind: .validate_relative_path, text: request.new_path.clone(), style: .unix }) or { return failed_task(error('invalid relative path')) }
	found := value.authorized_entry(request.entry_id, 'no such entry') or { return failed_task(err) }
	drop_owned(found)
	mut target := value.worktree_for_id(request.new_worktree_id) or { return failed_task(error('no such worktree')) }
	mut snapshot := target.snapshot()
	scan_id := snapshot.borrow().scan_id
	snapshot.drop()
	target.drop()
	task := value.copy_entry(request.entry_id, ProjectPath{ worktree_id: request.new_worktree_id, path: path })
	return value.response_after(task, scan_id)
}

pub fn (value &WorktreeStore) handle_trash_project_entry(request ProtocolRequest) Task {
	found := value.authorized_entry(request.entry_id, 'no entry') or { return failed_task(err) }
	tree := found.worktree.clone()
	drop_owned(found)
	return value.direct_response(tree, request, .handle_trash)
}

pub fn (value &WorktreeStore) handle_delete_project_entry(request ProtocolRequest) Task {
	found := value.authorized_entry(request.entry_id, 'no entry') or { return failed_task(err) }
	tree := found.worktree.clone()
	drop_owned(found)
	return value.direct_response(tree, request, .handle_delete)
}

pub fn (value &WorktreeStore) handle_restore_project_entry(request ProtocolRequest) Task {
	tree := value.worktree_for_id(request.worktree_id) or { return failed_task(error('worktree not found')) }
	return value.direct_response(tree, request, .handle_restore)
}

pub fn (value &WorktreeStore) handle_rename_project_entry(request ProtocolRequest) Task {
	path := path_call(value.api(), Call{ kind: .validate_relative_path, text: request.new_path.clone(), style: .unix }) or { return failed_task(error('received invalid relative path ${request.new_path}')) }
	mut source := value.worktree_for_entry(request.entry_id) or { return failed_task(error('no such worktree')) }
	found := value.authorized_entry(request.entry_id, 'missing entry') or {
		source.drop()
		return failed_task(err)
	}
	drop_owned(found)
	mut snapshot := source.snapshot()
	scan_id := snapshot.borrow().scan_id
	snapshot.drop()
	source.drop()
	task := value.rename_entry(request.entry_id, ProjectPath{ worktree_id: request.new_worktree_id, path: path })
	return value.response_after(task, scan_id)
}

pub fn (value &WorktreeStore) handle_expand_project_entry(request ProtocolRequest) Task {
	tree := value.worktree_for_entry(request.entry_id) or { return failed_task(error('invalid request')) }
	return value.direct_response(tree, request, .handle_expand)
}

pub fn (value &WorktreeStore) handle_expand_all_for_project_entry(request ProtocolRequest) Task {
	tree := value.worktree_for_entry(request.entry_id) or { return failed_task(error('invalid request')) }
	return value.direct_response(tree, request, .handle_expand_all)
}

pub fn (_ &WorktreeStore) handle_allocate_worktree_id(app &AppIds) Task {
	mut counter := get_counter(app)
	id := counter.next()
	counter.drop()
	return ready_task(Output{ protocol: [ProtocolReply{ id: id }] })
}
