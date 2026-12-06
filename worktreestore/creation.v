// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

pub fn (value &WorktreeStore) find_or_create_worktree(path &string, visible bool) Task {
	if found := value.find_worktree(path) {
		result := ready_task(Output{ worktrees: [found.worktree.clone()], relative_path: found.relative_path.clone() })
		drop_owned(found)
		return result
	}
	return value.create_worktree(path, visible)
}

pub fn (value &WorktreeStore) create_worktree(path &string, visible bool) Task {
	sanitized := path_call(value.api(), Call{ kind: .sanitize_path, text: path.clone(), style: value.path_style() }) or { return failed_task(error('invalid worktree path')) }
	mut guard := read_recover(value.state())
	if task := guard.get().loading[sanitized] {
		mut tasks := [task.clone()]
		guard.drop()
		return tasks.pop()
	}
	remote := guard.get().kind == .remote
	client := if remote { guard.get().upstream[0].clone() } else { guard.get().fs[0].clone() }
	style := guard.get().style
	scanning := guard.get().scanning_enabled
	guard.drop()
	collab := remote && value.api().borrow().is_via_collab(&client)
	result := pending_task()
	mut update := write_recover(value.state())
	mut state := unsafe { update.get() }
	state.loading[sanitized.clone()] = result.clone()
	mut scan := state.initial_scan.clone()
	update.drop()
	if visible && scanning { scan.set(false) }
	scan.drop()
	if collab {
		drop_owned(client)
		// Even a ready rejection flows through Rust's shared queued loading task.
		value.api().borrow().spawn(Job{ kind: .create_remote, api: value.api().clone(), stores: [value.downgrade()], completion: [result.clone()], request: JobRequest{ path: sanitized.clone(), key: sanitized.clone(), visible: visible, collab: true } })
	} else if remote {
		value.create_remote_worktree(client, sanitized.clone(), style, visible, &result)
	} else {
		value.create_local_worktree(client, sanitized.clone(), visible, &result)
	}
	return result
}

// Source line 937: // If we start with `/~` that means the ssh path was something like `ssh://user@host/~/home-dir-folder/`
// Source line 938: // in which case want to strip the leading the `/`.
// Source line 939: // On the host-side, the `~` will get expanded.
// Source line 940: // That's what git does too: https://github.com/libgit2/libgit2/issues/3345#issuecomment-127050850
pub fn (value &WorktreeStore) create_remote_worktree(client Resource, path string, style PathStyle, visible bool, completion &Task) {
	value.api().borrow().spawn(Job{ kind: .create_remote, api: value.api().clone(), stores: [value.downgrade()], completion: [completion.clone()], resources: [client], request: JobRequest{ path: path.clone(), key: path, style: style, visible: visible } })
}

// Source line 1016: // Before the worktree starts scanning, so that neither a trust check nor a scan
// Source line 1017: // event happens before the worktree joins the store with the corrected grants.
pub fn (value &WorktreeStore) create_local_worktree(fs Resource, path string, visible bool, completion &Task) {
	mut guard := read_recover(value.state())
	state := guard.get()
	mut resources := [fs]
	mut id := u64(0)
	mut allocate_remote := false
	if state.kind == .local && state.downstream.len > 0 && state.downstream[0].project_id == remote_server_project_id {
		resources << state.downstream[0].client.clone()
		allocate_remote = true
	} else {
		id = state.next_worktree_id.next()
	}
	counter := state.next_entry_id.clone()
	scanning := state.scanning_enabled
	guard.drop()
	value.api().borrow().spawn(Job{ kind: .create_local, api: value.api().clone(), stores: [value.downgrade()], completion: [completion.clone()], resources: resources, counters: [counter], request: JobRequest{ path: path.clone(), key: path, id: id, allocate_remote: allocate_remote, visible: visible, scanning: scanning } })
}
