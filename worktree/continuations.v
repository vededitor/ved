// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

fn (cx &WorktreeContext) completed_child(id ?u64) !OptionalValue[WorktreeTask] {
	child_id := id or { return OptionalValue[WorktreeTask]{} }
	child := cx.task(child_id) or { return error('dependent task was dropped') }
	if child.status == .pending { return OptionalValue[WorktreeTask]{} }
	if child.status == .cancelled { return error('dependent task was cancelled') }
	if child.status == .failed { return error(child.failure) }
	return OptionalValue[WorktreeTask]{ value: child }
}

pub fn (mut cx WorktreeContext) advance_task(id u64) {
	mut task := cx.task(id) or { return }
	if task.status != .pending || task.kind in [.barrier, .wait_snapshot, .scan_complete] { return }
	// Native/background work owns its captured filesystem or client independently
	// of the weak worktree. Check the entity only at the Rust upgrade/update step.
	state := cx.state(task.worktree_id) or {
		WorktreeState{
			handle:          Worktree{ id: task.worktree_id, kind: task.worktree_kind }
			fs:              task.native_fs.clone()
			project_id:      task.rpc_project_id
			local_snapshot:  LocalSnapshot{ snapshot: Snapshot{ root_path: task.root_path.clone(), style: task.native_fs.style } }
			remote_snapshot: Snapshot{ worktree_id: task.rpc_worktree_id, root_path: task.root_path.clone(), style: task.native_fs.style }
		}
	}
	mut reply := NativeReply{}
	mut has_reply := false
	if request := task.waiting {
		value := cx.take_reply(request) or { return }
		task.waiting = none
		if value.cancelled {
			cx.cancel_task(id)
			return
		}
		if value.failure.len > 0 {
			if task.kind == .copy_external_entries && state.handle.kind == .local {
				cx.logs << value.failure
				task.stage = 1
			} else {
				cx.fail_task(id, value.failure)
				return
			}
		} else {
			reply = value
			has_reply = true
		}
	}
	cx.advance_task_body(mut task, state, reply, has_reply) or {
		task.status = .failed
		task.failure = err.msg()
	}
	if task.status != .pending { cx.finalize_task(mut task) }
	cx.tasks[id] = task
}

fn (mut cx WorktreeContext) advance_task_body(mut task WorktreeTask, state WorktreeState, reply &NativeReply, has_reply bool) ! {
	if task.kind == .copy_external_entries {
		if state.handle.kind == .remote {
			cx.advance_remote_copy(mut task, reply, has_reply)!
		} else {
			cx.advance_local_copy(mut task, has_reply)!
		}
		return
	}
	if task.kind in [.raw_load, .raw_load_bytes] {
		if !has_reply { return }
		value := reply.clone()
		task.bytes = value.fs.bytes.clone()
		if task.kind == .raw_load {
			if utf8_prefix_length(task.bytes.clone(), true) != task.bytes.len {
				return error('invalid UTF-8 file: ${task.abs_path}')
			}
			task.text = task.bytes.bytestr()
		}
		task.status = .ready
		return
	}
	if task.kind == .refresh_entry {
		_ := (cx.completed_child(task.child)!).value or { return }
		current := cx.state(task.worktree_id) or { return error('worktree was dropped') }
		task.entry = current.local_snapshot.snapshot.entry_for_path(task.path.clone()) or { return error('Could not find entry in worktree for ${task.path} after refresh') }
		task.status = .ready
		return
	}
	if task.kind == .remote_insert {
		_ := (cx.completed_child(task.child)!).value or { return }
		proto := task.proto_entry or { return error('missing remote entry') }
		mut next := cx.state(task.worktree_id) or { return error('worktree was dropped') }
		task.entry = next.background_snapshot.insert_entry(proto, next.settings.parent_dir_scan_inclusions.clone())!
		next.remote_snapshot = next.background_snapshot.clone()
		cx.states[task.worktree_id] = next
		task.status = .ready
		return
	}
	if task.kind == .handle_response {
		child := (cx.completed_child(task.child)!).value or { return }
		match task.rpc_operation {
			.create_entry {
				if created := child.created {
					if entry := created.included { task.response_entry = entry_to_proto(entry) }
				}
			}
			.trash_entry { task.response_trash_id = child.trash_id.clone() }
			.restore_entry {
				entry := child.entry or { return error('Missing entry in response') }
				task.response_entry = entry_to_proto(entry)
			}
			.expand_entry, .expand_all_for_entry {
				task.response_scan_id = state.handle.scan_id(cx)
			}
			.delete_entry {}
		}
		task.status = .ready
		return
	}
	if state.handle.kind == .remote {
		cx.advance_remote_operation(mut task, state, reply, has_reply)!
		return
	}
	local := LocalWorktree{ id: task.worktree_id }
	match task.kind {
		.load_file, .load_binary_file, .write_file {
			if task.stage == -1 {
				if !has_reply { return }
				value := reply.clone()
				cx.request_fs(mut task, FsRequest{ operation: .write, path: task.abs_path.clone(), bytes: value.fs.bytes.clone() })
				task.stage = 0
				return
			}
			if task.stage == 0 {
				if !has_reply { return }
				value := reply.clone()
				if task.kind == .load_file {
					task.metadata = value.fs.metadata
					if metadata := task.metadata {
						if metadata.len >= u64(6) * 1024 * 1024 * 1024 {
							return error('File is too large to load')
						}
						task.is_writable = metadata.is_writable
					}
					decoded := decode_file_text_to_rope(task.native_fs.clone(), task.abs_path.clone())!
					task.text = decoded.text.clone()
					task.line_ending = decoded.line_ending
					task.encoding = decoded.encoding.clone()
					task.has_bom = decoded.has_bom
				} else if task.kind == .load_binary_file {
					task.bytes = value.fs.bytes.clone()
				} else {
					task.child = local.refresh_entry(task.path.clone(), none, mut cx)!
				}
				if task.kind in [.load_file, .load_binary_file] {
					// The source upgrades before awaiting the scan or excluded metadata.
					task.entity_lease = cx.retain(task.worktree_id)!
				}
				task.stage = 1
			}
			if task.stage == 1 {
				child := (cx.completed_child(task.child)!).value or { return }
				if task.kind == .write_file && task.entity_lease == 0 {
					task.entity_lease = cx.retain(task.worktree_id)!
				}
				if entry := child.entry {
					task.file = file_for_entry(entry, state.handle, mut cx)!
					cx.complete_file_result(mut task)
				} else {
					cx.request_fs(mut task, FsRequest{ operation: .metadata, path: task.abs_path.clone() })
					task.stage = 2
				}
				return
			}
			if task.stage == 2 {
				if !has_reply { return }
				value := reply.clone()
				metadata := value.fs.metadata or { return error('Excluded file ${task.abs_path} got removed during loading or saving') }
				ownership := cx.own_file(task.worktree_id)!
				task.file = File{
					worktree:      task.worktree_id
					relative_path: task.path.clone()
					state:         DiskState{ kind: .present, mtime: metadata.mtime, size: metadata.len }
					local:         true
					private:       task.file_private
					ownership:     ownership
				}
				cx.complete_file_result(mut task)
			}
		}
		.create_entry {
			if task.stage == 0 {
				if !has_reply { return }
				if task.path_excluded {
					task.created = CreatedEntry{ abs_path: task.abs_path.clone() }
					task.status = .ready
					return
				}
				lowest := task.old_path or { '' }
				relative := if lowest.len == 0 {
					task.path.clone()
				} else if task.path == lowest {
					''
				} else {
					task.path[lowest.len + 1..].clone()
				}
				for refresh in path_ancestors(relative) {
					if refresh.len == 0 { continue }
					task.waits << local.refresh_entry(path_join(lowest.clone(), refresh), none, mut cx)!
				}
				task.child = local.refresh_entry(task.path.clone(), none, mut cx)!
				task.stage = 1
			}
			for waiting in task.waits {
				if child := cx.task(waiting) {
					if child.status == .pending { return }
					if child.status == .failed { cx.logs << child.failure }
				}
			}
			child := (cx.completed_child(task.child)!).value or { return }
			task.created = CreatedEntry{ included: child.entry, abs_path: task.abs_path.clone() }
			task.status = .ready
		}
		.trash_entry, .delete_entry {
			if task.stage == 0 {
				if !has_reply { return }
				value := reply.clone()
				task.trash_id = value.fs.trash_id.clone()
				task.child = local.refresh_entries_for_paths([task.path.clone()], mut cx)!
				task.stage = 1
			}
			_ := (cx.completed_child(task.child)!).value or { return }
			task.status = .ready
		}
		.restore_entry {
			if task.stage == 0 {
				if !has_reply { return }
				value := reply.clone()
				relative := native_strip_prefix(value.fs.path.clone(), task.root_path.clone(), task.native_fs.style) or { return error('Could not strip prefix') }
				task.path = native_rel_path(relative, task.native_fs.style)!
				task.child = local.refresh_entry(task.path.clone(), none, mut cx)!
				task.stage = 1
			}
			child := (cx.completed_child(task.child)!).value or { return }
			task.entry = child.clone().entry or { return error('Entry not found after restore') }
			task.status = .ready
		}
		else {}
	}
}

fn (mut cx WorktreeContext) complete_file_result(mut task WorktreeTask) {
	file := task.file or { return }
	if task.kind == .load_file {
		task.loaded = LoadedFile{
			file:        file.clone()
			text:        task.text.clone()
			line_ending: task.line_ending
			encoding:    task.encoding.clone()
			has_bom:     task.has_bom
			is_writable: task.is_writable
		}
	} else if task.kind == .load_binary_file {
		task.binary = LoadedBinaryFile{ file: file.clone(), content: task.bytes.clone() }
	}
	task.status = .ready
}

fn (mut cx WorktreeContext) advance_remote_operation(mut task WorktreeTask, state WorktreeState, reply &NativeReply, has_reply bool) ! {
	remote := RemoteWorktree{ id: task.worktree_id }
	if task.stage == 0 {
		if !has_reply { return }
		if !cx.alive(task.worktree_id) { return error('worktree was dropped') }
		value := reply.clone()
		task.scan_id = value.scan_id
		task.trash_id = value.trash_id.clone()
		task.proto_entry = value.entry
		if task.kind == .create_entry && task.proto_entry == none {
			task.created = CreatedEntry{ abs_path: state.remote_snapshot.absolutize(task.path.clone()) }
			task.status = .ready
			return
		}
		if task.kind in [.create_entry, .restore_entry] {
			entry := task.proto_entry or { return error('Missing entry in response') }
			task.child = remote.insert_entry(entry, value.scan_id, mut cx)!
		} else {
			task.child = remote.wait_for_snapshot(value.scan_id, mut cx)!
		}
		task.stage = 1
	}
	child := (cx.completed_child(task.child)!).value or { return }
	if task.kind in [.trash_entry, .delete_entry] {
		mut current := cx.state(task.worktree_id) or { return error('worktree was dropped') }
		current.background_snapshot.delete_entry(task.entry_id)
		current.remote_snapshot = current.background_snapshot.clone()
		cx.states[task.worktree_id] = current
	} else if task.kind == .create_entry {
		task.entry = child.clone().entry
		task.created = CreatedEntry{ included: child.entry }
	} else if task.kind == .restore_entry {
		task.entry = child.clone().entry
	}
	task.status = .ready
}

fn (mut cx WorktreeContext) advance_local_copy(mut task WorktreeTask, has_reply bool) ! {
	local := LocalWorktree{ id: task.worktree_id }
	if task.stage == 0 {
		if !has_reply { return }
		task.copy_index++
		if task.copy_index < task.paths.len {
			cx.request_fs(mut task, FsRequest{ operation: .copy_recursive, path: task.paths[task.copy_index].clone(), other_path: task.targets[task.copy_index].clone(), overwrite: true })
			return
		}
		task.stage = 1
	}
	if task.stage == 1 {
		mut paths := []string{}
		for target in task.targets {
			if relative := native_strip_prefix(target.clone(), task.root_path.clone(), task.native_fs.style) {
				if path := native_rel_path(relative, task.native_fs.style) { paths << path }
			}
		}
		task.paths = paths.clone()
		task.child = local.refresh_entries_for_paths(paths, mut cx)!
		task.stage = 2
	}
	_ := (cx.completed_child(task.child)!).value or { return }
	current := cx.state(task.worktree_id) or { return error('Dropped worktree') }
	for path in task.paths {
		if entry := current.local_snapshot.snapshot.entry_for_path(path.clone()) {
			task.entry_ids << entry.id
		}
	}
	task.status = .ready
}

fn (mut cx WorktreeContext) request_source_fs(mut task WorktreeTask, input FsRequest) {
	mut request := input.clone()
	request.resource = task.source_fs.resource
	task.waiting = cx.request(NativeRequest{
		kind:        .filesystem
		worktree_id: task.worktree_id
		resource:    request.resource
		fs:          request
		fs_execute:  task.source_fs.execute
	})
}

fn (mut cx WorktreeContext) advance_remote_copy(mut task WorktreeTask, reply &NativeReply, has_reply bool) ! {
	if task.stage == 11 {
		if !has_reply { return }
		value := reply.clone()
		task.source_items = value.fs.items.clone()
		task.source_item_index = 0
		task.stage = 12
	} else if task.stage == 14 {
		if !has_reply { return }
		value := reply.clone()
		cx.append_remote_copy_request(mut task, value.fs.bytes.clone())!
		task.source_item_index++
		task.stage = 12
	} else if task.stage == 16 {
		if !has_reply { return }
		value := reply.clone()
		if entry := value.entry { task.entry_ids << project_entry_id_from_proto(entry.id) }
		task.copy_index++
		task.stage = 15
	}
	for {
		if task.stage == 10 {
			for task.source_index < task.paths.len {
				root := task.paths[task.source_index].clone()
				name := task.source_fs.style.file_name(root.clone()) or {
					task.source_index++
					continue
				}
				if utf8_prefix_length(name.bytes(), true) != name.len {
					task.source_index++
					continue
				}
				_ := valid_rel_path(name) or {
					task.source_index++
					continue
				}
				cx.request_source_fs(mut task, FsRequest{ operation: .read_dir_items, path: root })
				task.stage = 11
				return
			}
			task.copy_requests.sort(a.path < b.path)
			mut unique := []RpcRequest{}
			for request in task.copy_requests {
				if unique.len == 0 || unique.last() != request { unique << request.clone() }
			}
			task.copy_requests = unique
			task.stage = 15
		}
		if task.stage == 12 {
			for task.source_item_index < task.source_items.len {
				item := task.source_items[task.source_item_index].clone()
				if item.failure.len > 0 { return error(item.failure) }
				root := task.paths[task.source_index].clone()
				relative := native_strip_prefix(item.path.clone(), root, task.source_fs.style) or {
					cx.logs << 'invalid copied path: ${item.path}'
					task.source_item_index++
					continue
				}
				_ := native_rel_path(relative, task.source_fs.style) or {
					cx.logs << err.msg()
					task.source_item_index++
					continue
				}
				if item.is_directory {
					cx.append_remote_copy_request(mut task, [])!
					task.source_item_index++
					continue
				}
				cx.request_source_fs(mut task, FsRequest{ operation: .load_bytes, path: item.path })
				task.stage = 14
				return
			}
			task.source_index++
			task.stage = 10
			continue
		}
		if task.stage == 15 {
			if task.copy_index >= task.copy_requests.len {
				task.status = .ready
				return
			}
			cx.request_rpc(mut task, task.copy_requests[task.copy_index].clone())
			task.stage = 16
			return
		}
		return
	}
}

fn (mut cx WorktreeContext) append_remote_copy_request(mut task WorktreeTask, bytes []u8) ! {
	item := task.source_items[task.source_item_index].clone()
	root := task.paths[task.source_index].clone()
	name := task.source_fs.style.file_name(root.clone()) or { return }
	relative := native_strip_prefix(item.path.clone(), root, task.source_fs.style) or {
		cx.logs << 'invalid copied path: ${item.path}'
		return
	}
	path := native_rel_path(relative, task.source_fs.style) or {
		cx.logs << err.msg()
		return
	}
	target := path_join(path_join(task.path.clone(), name), path)
	task.copy_requests << RpcRequest{
		operation:    .create_entry
		project_id:   task.rpc_project_id
		worktree_id:  task.rpc_worktree_id
		path:         target
		is_directory: item.is_directory
		content:      if item.is_directory { none } else { ?[]u8(bytes) }
	}
}
