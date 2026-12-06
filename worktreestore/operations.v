// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

pub fn (value &WorktreeStore) copy_entry(entry_id u64, destination ProjectPath) Task {
	mut old_tree := value.worktree_for_entry(entry_id) or { return failed_task(error('no such worktree')) }
	defer { old_tree.drop() }
	mut old_entry := old_tree.entry_ref(entry_id) or { return failed_task(error('no such entry')) }
	defer { old_entry.drop() }
	mut target := value.worktree_for_id(destination.worktree_id) or { return failed_task(error('no such worktree')) }
	defer { target.drop() }
	mut guard := read_recover(value.state())
	state := guard.get()
	remote := state.kind == .remote
	project_id := state.upstream_project_id
	mut resource := if remote { state.upstream[0].clone() } else { state.fs[0].clone() }
	guard.drop()
	defer { resource.drop() }
	mut source_snapshot := old_tree.snapshot()
	mut target_snapshot := target.snapshot()
	defer {
		source_snapshot.drop()
		target_snapshot.drop()
	}
	old_path := if !remote {
		path_call(value.api(), Call{ kind: .join_path, text: source_snapshot.borrow().abs_path.clone(), other_text: old_entry.borrow().path.clone(), style: source_snapshot.borrow().path_style }) or { return failed_task(error('invalid source path')) }
	} else {
		''
	}
	new_path := if !remote {
		path_call(value.api(), Call{ kind: .join_path, text: target_snapshot.borrow().abs_path.clone(), other_text: destination.path.clone(), style: target_snapshot.borrow().path_style }) or { return failed_task(error('invalid destination path')) }
	} else {
		''
	}
	source_snapshot.drop()
	target_snapshot.drop()
	result := pending_task()
	value.api().borrow().spawn(Job{ kind: .copy, api: value.api().clone(), completion: [result.clone()], trees: [target.clone()], resources: [resource.clone()], request: JobRequest{ id: entry_id, destination: destination, old_path: old_path, new_path: new_path, remote: remote, project_id: project_id } })
	return result
}

// Source line 745: // If we're on a case-insensitive FS and we're doing a case-only rename (i.e. `foobar` to `FOOBAR`)
// Source line 746: // we want to overwrite, because otherwise we run into a file-already-exists error.
// Source line 752: // The directory we're renaming into might not exist yet
// Source line 784: // We eagerly update `abs_path` and refresh this worktree.
// Source line 785: // Otherwise, the FS watcher would do it on the `RootUpdated` event,
// Source line 786: // but with a noticeable delay, so we handle it proactively.
// Source line 793: // First refresh the parent directory (in case it was newly created)
// Source line 797: // Then refresh the new path
pub fn (value &WorktreeStore) rename_entry(entry_id u64, destination ProjectPath) Task {
	mut old_tree := value.worktree_for_entry(entry_id) or { return failed_task(error('no such worktree')) }
	defer { old_tree.drop() }
	mut old_entry := old_tree.entry_ref(entry_id) or { return failed_task(error('no such entry')) }
	defer { old_entry.drop() }
	mut target := value.worktree_for_id(destination.worktree_id) or { return failed_task(error('no such worktree')) }
	defer { target.drop() }
	mut guard := read_recover(value.state())
	state := guard.get()
	remote := state.kind == .remote
	project_id := state.upstream_project_id
	mut resource := if remote { state.upstream[0].clone() } else { state.fs[0].clone() }
	guard.drop()
	defer { resource.drop() }
	mut source_snapshot := old_tree.snapshot()
	mut target_snapshot := target.snapshot()
	defer {
		source_snapshot.drop()
		target_snapshot.drop()
	}
	old_path := if !remote {
		path_call(value.api(), Call{ kind: .join_path, text: source_snapshot.borrow().abs_path.clone(), other_text: old_entry.borrow().path.clone(), style: source_snapshot.borrow().path_style }) or { return failed_task(error('invalid source path')) }
	} else {
		''
	}
	root_entry := target_snapshot.borrow().root_entry_id == ?u64(entry_id)
	style := target_snapshot.borrow().path_style
	case_sensitive := target_snapshot.borrow().case_sensitive
	mut root := target_snapshot.borrow().abs_path.clone()
	if root_entry && !remote {
		root = path_call(value.api(), Call{ kind: .parent_path, text: root.clone(), style: style }) or { return failed_task(error('no parent for path ${root}')) }
	}
	new_path := if !remote {
		path_call(value.api(), Call{ kind: .join_path, text: root, other_text: destination.path.clone(), style: style }) or { return failed_task(error('invalid destination path')) }
	} else {
		''
	}
	source_snapshot.drop()
	target_snapshot.drop()
	result := pending_task()
	value.api().borrow().spawn(Job{ kind: .rename, api: value.api().clone(), completion: [result.clone()], trees: [target.clone()], resources: [resource.clone()], request: JobRequest{ id: entry_id, old_entry: old_entry.borrow().clone(), destination: destination, old_path: old_path, new_path: new_path, remote: remote, project_id: project_id, root_entry: root_entry, case_sensitive: case_sensitive, style: style } })
	return result
}

fn (job &Job) execute_copy() !Output {
	if !job.request.remote {
		copied := invoke(&job.api, Call{ kind: .copy_recursive, text: job.request.old_path.clone(), other_text: job.request.new_path.clone(), resources: [job.resources[0].clone()] })!
		drop_owned(copied)
		reply := tree_invoke(&job.trees[0], TreeCall{ kind: .refresh_entry, path: job.request.destination.path.clone() })!
		return Output{ entries: reply.entries.clone() }
	}
	request := ProtocolRequest{ kind: .copy, project_id: job.request.project_id, entry_id: job.request.id, new_worktree_id: job.request.destination.worktree_id, new_path: job.request.destination.path.clone() }
	mut reply := invoke(&job.api, Call{ kind: .rpc_copy, resources: [job.resources[0].clone()], protocol: [request] })!
	if reply.protocol.len == 0 { return error('copy response missing') }
	response := reply.protocol.pop()
	if response.entries.len == 0 { return Output{} }
	inserted := tree_invoke(&job.trees[0], TreeCall{ kind: .insert_entry, entries: response.entries.clone(), scan_id: response.worktree_scan_id })!
	return Output{ entries: inserted.entries.clone() }
}

fn (job &Job) rename_native(overwrite bool) ! {
	reply := invoke(&job.api, Call{ kind: .rename, text: job.request.old_path.clone(), other_text: job.request.new_path.clone(), overwrite: overwrite, resources: [job.resources[0].clone()] })!
	drop_owned(reply)
}

fn (job &Job) execute_rename() !Output {
	if job.request.remote {
		request := ProtocolRequest{ kind: .rename, project_id: job.request.project_id, entry_id: job.request.id, new_worktree_id: job.request.destination.worktree_id, new_path: job.request.destination.path.clone() }
		mut reply := invoke(&job.api, Call{ kind: .rpc_rename, resources: [job.resources[0].clone()], protocol: [request] })!
		if reply.protocol.len == 0 { return error('rename response missing') }
		response := reply.protocol.pop()
		if response.entries.len == 0 {
			mut snapshot := job.trees[0].snapshot()
			path := path_call(&job.api, Call{ kind: .join_path, text: snapshot.borrow().abs_path.clone(), other_text: job.request.destination.path.clone(), style: snapshot.borrow().path_style }) or {
				snapshot.drop()
				return error('invalid destination path')
			}
			snapshot.drop()
			return Output{ excluded_path: [path] }
		}
		inserted := tree_invoke(&job.trees[0], TreeCall{ kind: .insert_entry, entries: response.entries.clone(), scan_id: response.worktree_scan_id })!
		return Output{ entries: inserted.entries.clone() }
	}
	overwrite := !job.request.case_sensitive && job.request.old_path != job.request.new_path && job.api.borrow().unicode_lowercase(&job.request.old_path) == job.api.borrow().unicode_lowercase(&job.request.new_path)
	mut failures := []IError{}
	job.rename_native(overwrite) or { failures << err }
	if failures.len > 0 {
		failure := failures.pop()
		if job.api.borrow().is_not_found(&failure) {
			if parent := path_call(&job.api, Call{ kind: .parent_path, text: job.request.new_path.clone(), style: job.request.style }) {
				drop_owned(failure)
				created := invoke(&job.api, Call{ kind: .create_dir, text: parent.clone(), resources: [job.resources[0].clone()] }) or { return contextual(err, 'creating parent directory ${parent}') }
				drop_owned(created)
				job.rename_native(overwrite) or { return contextual(err, 'renaming ${job.request.old_path} into ${job.request.new_path}') }
			} else {
				return contextual(failure, 'renaming ${job.request.old_path} into ${job.request.new_path}')
			}
		} else {
			return contextual(failure, 'renaming ${job.request.old_path} into ${job.request.new_path}')
		}
	}
	mut entries := []Entry{}
	if job.request.root_entry {
		updated := tree_invoke(&job.trees[0], TreeCall{ kind: .update_abs_path_refresh, path: job.request.new_path.clone() })!
		drop_owned(updated)
		mut snapshot := job.trees[0].snapshot()
		if root_id := snapshot.borrow().root_entry_id {
			for i in 0 .. snapshot.borrow().entries.len {
				if snapshot.borrow().entries[i].id == root_id {
					entries << snapshot.borrow().entries[i].clone()
					break
				}
			}
		}
		snapshot.drop()
	} else {
		if parent := path_call(&job.api, Call{ kind: .parent_path, text: job.request.destination.path.clone(), style: job.request.style }) {
			refreshed := tree_invoke(&job.trees[0], TreeCall{ kind: .refresh_paths, paths: [parent.clone()] }) or {
				drop_owned(err)
				TreeReply{}
			}
			drop_owned(refreshed)
		}
		refreshed := tree_invoke(&job.trees[0], TreeCall{ kind: .refresh_entry, path: job.request.destination.path.clone(), old_path: [job.request.old_entry.path.clone()] })!
		entries = refreshed.entries.clone()
	}
	return if entries.len > 0 {
		Output{ entries: entries }
	} else {
		Output{ excluded_path: [job.request.new_path.clone()] }
	}
}

// Anyhow context retains its original error payload until the final error owner.
struct ContextError implements IError, Owned, Drop {
mut:
	prefix string
	source SharedError
}

fn (value &ContextError) msg() string { return '${value.prefix}: ${value.source.msg()}' }

fn (value &ContextError) code() int { return value.source.code() }

@[markused]
fn (mut value ContextError) drop() {
	value.source.drop()
	value.prefix = ''
}

fn contextual(failure IError, prefix string) IError {
	return ContextError{ prefix: prefix, source: shared_error(failure) }
}
