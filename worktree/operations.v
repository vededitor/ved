// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub fn (tree &Worktree) load_file(path string, mut cx WorktreeContext) !u64 {
	local := tree.as_local() or { return error("remote worktrees can't yet load files") }
	return local.load_file(path, mut cx)
}

pub fn (tree &Worktree) load_binary_file(path string, mut cx WorktreeContext) !u64 {
	local := tree.as_local() or { return error("remote worktrees can't yet load binary files") }
	return local.load_binary_file(path, mut cx)
}

pub fn (tree &Worktree) write_file(path string, text string, ending LineEnding, encoding string, bom bool, mut cx WorktreeContext) !u64 {
	local := tree.as_local() or { return error("remote worktree can't yet write files") }
	return local.write_file(path, text, ending, encoding, bom, mut cx)
}

pub fn (tree &LocalWorktree) load_binary_file(path string, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .load_binary_file)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	task.path = path.clone()
	task.file_private = tree.is_path_private(path.clone(), cx)
	task.abs_path = state.local_snapshot.snapshot.absolutize(path.clone())
	task.child = tree.refresh_entry(path, none, mut cx)!
	cx.request_fs(mut task, FsRequest{ operation: .load_bytes, path: task.abs_path.clone() })
	return cx.store_task(task)
}

pub fn (tree &LocalWorktree) load_file(path string, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .load_file)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	task.path = path.clone()
	task.file_private = tree.is_path_private(path.clone(), cx)
	task.abs_path = state.local_snapshot.snapshot.absolutize(path.clone())
	task.child = tree.refresh_entry(path, none, mut cx)!
	cx.request_fs(mut task, FsRequest{ operation: .metadata, path: task.abs_path.clone() })
	return cx.store_task(task)
}

pub fn (tree &LocalWorktree) lowest_ancestor(path string, cx &WorktreeContext) string {
	state := cx.state(tree.id) or { return '' }
	for ancestor in path_ancestors(path) {
		if state.local_snapshot.snapshot.entry_for_path(ancestor.clone()) != none {
			return ancestor
		}
	}
	return ''
}

pub fn (tree &Worktree) create_entry(path string, directory bool, content ?[]u8, mut cx WorktreeContext) !u64 {
	if tree.is_local() {
		return LocalWorktree{ id: tree.id }.create_entry(path, directory, content, mut cx)
	}
	mut task := cx.begin_task(tree.id, .create_entry)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	task.path = path.clone()
	task.is_directory = directory
	cx.request_rpc(mut task, RpcRequest{
		operation:    .create_entry
		project_id:   state.project_id
		worktree_id:  state.remote_snapshot.worktree_id
		path:         path
		content:      content
		is_directory: directory
	})
	return cx.store_task(task)
}

pub fn (tree &LocalWorktree) create_entry(path string, directory bool, content ?[]u8, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .create_entry)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	task.path = path.clone()
	task.is_directory = directory
	task.path_excluded = state.settings.is_path_excluded(path.clone())
	task.abs_path = state.local_snapshot.snapshot.absolutize(path.clone())
	task.old_path = tree.lowest_ancestor(path, cx)
	cx.request_fs(mut task, FsRequest{
		operation: if directory { .create_dir } else { .write }
		path:      task.abs_path.clone()
		bytes:     content or { []u8{} }
	})
	return cx.store_task(task)
}

pub fn (tree &LocalWorktree) write_file(path string, text string, ending LineEnding, encoding string, bom bool, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .write_file)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	task.path = path.clone()
	task.file_private = tree.is_path_private(path.clone(), cx)
	task.abs_path = state.local_snapshot.snapshot.absolutize(path)
	task.line_ending = ending
	task.encoding = encoding.clone()
	task.has_bom = bom
	if encoding == 'UTF-8' && !bom {
		cx.request_fs(mut task, FsRequest{ operation: .save, path: task.abs_path.clone(), text: text, line_ending: ending })
	} else {
		task.stage = -1
		cx.request_fs(mut task, FsRequest{
			operation: .encode_text
			path:      task.abs_path.clone()
			text:      if ending == .windows { text.replace('\n', '\r\n') } else { text.clone() }
			encoding:  encoding
			has_bom:   bom
		})
	}
	return cx.store_task(task)
}

pub fn (tree &Worktree) get_children_ids_recursive(path string, mut ids []ProjectEntryId, cx &WorktreeContext) {
	snapshot := tree.snapshot(cx) or { return }
	mut children := snapshot.child_entries(path)
	for {
		child := children.next() or { break }
		ids << child.id
		tree.get_children_ids_recursive(child.path, mut ids, cx)
	}
}

pub fn (tree &Worktree) trash_entry(entry_id ProjectEntryId, mut cx WorktreeContext) !OptionalValue[u64] {
	snapshot := tree.snapshot(cx) or { return OptionalValue[u64]{} }
	entry := snapshot.entry_for_id(entry_id) or { return OptionalValue[u64]{} }
	task := if tree.is_local() {
		LocalWorktree{ id: tree.id }.trash_entry(entry.clone(), mut cx)!
	} else {
		RemoteWorktree{ id: tree.id }.trash_entry(entry_id, mut cx)!
	}
	mut ids := [entry_id]
	tree.get_children_ids_recursive(entry.path, mut ids, cx)
	for id in ids { cx.emit(Event{ worktree_id: tree.id, kind: .deleted_entry, entry_id: id }) }
	return OptionalValue[u64]{ value: task }
}

pub fn (tree &Worktree) delete_entry(entry_id ProjectEntryId, mut cx WorktreeContext) !OptionalValue[u64] {
	snapshot := tree.snapshot(cx) or { return OptionalValue[u64]{} }
	entry := snapshot.entry_for_id(entry_id) or { return OptionalValue[u64]{} }
	task := if tree.is_local() {
		LocalWorktree{ id: tree.id }.delete_entry(entry.clone(), mut cx)!
	} else {
		RemoteWorktree{ id: tree.id }.delete_entry(entry_id, mut cx)!
	}
	mut ids := [entry_id]
	tree.get_children_ids_recursive(entry.path, mut ids, cx)
	for id in ids { cx.emit(Event{ worktree_id: tree.id, kind: .deleted_entry, entry_id: id }) }
	return OptionalValue[u64]{ value: task }
}

pub fn (tree &LocalWorktree) trash_entry(entry Entry, mut cx WorktreeContext) !u64 {
	return tree.start_remove(entry, .trash_entry, mut cx)
}

pub fn (tree &LocalWorktree) delete_entry(entry Entry, mut cx WorktreeContext) !u64 {
	return tree.start_remove(entry, .delete_entry, mut cx)
}

fn (tree &LocalWorktree) start_remove(entry Entry, kind TaskKind, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, kind)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	task.path = entry.path.clone()
	task.entry_id = entry.id
	task.abs_path = state.local_snapshot.snapshot.absolutize(entry.path.clone())
	cx.request_fs(mut task, FsRequest{
		operation: if kind == .trash_entry {
			.trash
		} else if entry.is_file() {
			.remove_file
		} else {
			.remove_dir
		}
		path:      task.abs_path.clone()
		recursive: entry.is_dir()
	})
	return cx.store_task(task)
}

pub fn (tree &RemoteWorktree) trash_entry(entry_id ProjectEntryId, mut cx WorktreeContext) !u64 {
	return tree.start_remote_remove(entry_id, .trash_entry, mut cx)
}

pub fn (tree &RemoteWorktree) delete_entry(entry_id ProjectEntryId, mut cx WorktreeContext) !u64 {
	return tree.start_remote_remove(entry_id, .delete_entry, mut cx)
}

fn (tree &RemoteWorktree) start_remote_remove(entry_id ProjectEntryId, kind TaskKind, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, kind)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	task.entry_id = entry_id
	cx.request_rpc(mut task, RpcRequest{
		operation:  if kind == .trash_entry {
			.trash_entry
		} else {
			.delete_entry
		}
		project_id: state.project_id
		entry_id:   entry_id.value
	})
	return cx.store_task(task)
}

pub fn (tree &Worktree) restore_entry(trash_id string, mut cx WorktreeContext) !u64 {
	return if tree.is_local() {
		LocalWorktree{ id: tree.id }.restore_entry(trash_id, mut cx)!
	} else {
		RemoteWorktree{ id: tree.id }.restore_entry(trash_id, mut cx)!
	}
}

pub fn (tree &LocalWorktree) restore_entry(trash_id string, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .restore_entry)!
	cx.request_fs(mut task, FsRequest{ operation: .restore, trash_id: trash_id })
	return cx.store_task(task)
}

pub fn (tree &RemoteWorktree) restore_entry(trash_id string, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .restore_entry)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	cx.request_rpc(mut task, RpcRequest{ operation: .restore_entry, project_id: state.project_id, worktree_id: state.remote_snapshot.worktree_id, trash_id: trash_id })
	return cx.store_task(task)
}

pub fn (tree &Worktree) expand_entry(entry_id ProjectEntryId, mut cx WorktreeContext) !OptionalValue[u64] {
	if tree.is_local() { return LocalWorktree{ id: tree.id }.expand_entry(entry_id, mut cx) }
	return OptionalValue[u64]{ value: cx.start_remote_expand(tree.id, entry_id, .expand_entry)! }
}

pub fn (tree &Worktree) expand_all_for_entry(entry_id ProjectEntryId, mut cx WorktreeContext) !OptionalValue[u64] {
	if tree.is_local() {
		return LocalWorktree{ id: tree.id }.expand_all_for_entry(entry_id, mut cx)
	}
	return OptionalValue[u64]{ value: cx.start_remote_expand(tree.id, entry_id, .expand_all_for_entry)! }
}

fn (mut cx WorktreeContext) start_remote_expand(id u64, entry_id ProjectEntryId, kind TaskKind) !u64 {
	mut task := cx.begin_task(id, kind)!
	state := cx.state(id) or { return error('worktree was dropped') }
	cx.request_rpc(mut task, RpcRequest{
		operation:  if kind == .expand_entry {
			.expand_entry
		} else {
			.expand_all_for_entry
		}
		project_id: state.project_id
		entry_id:   entry_id.value
	})
	return cx.store_task(task)
}

pub fn (tree &LocalWorktree) expand_entry(entry_id ProjectEntryId, mut cx WorktreeContext) !OptionalValue[u64] {
	state := cx.state(tree.id) or { return OptionalValue[u64]{} }
	entry := state.local_snapshot.snapshot.entry_for_id(entry_id) or { return OptionalValue[u64]{} }
	return OptionalValue[u64]{ value: tree.refresh_entries_for_paths([entry.path], mut cx)! }
}

pub fn (tree &LocalWorktree) expand_all_for_entry(entry_id ProjectEntryId, mut cx WorktreeContext) !OptionalValue[u64] {
	state := cx.state(tree.id) or { return OptionalValue[u64]{} }
	entry := state.local_snapshot.snapshot.entry_for_id(entry_id) or { return error('no such entry') }
	return OptionalValue[u64]{ value: tree.add_path_prefix_to_scan(entry.path, mut cx)! }
}

pub fn (tree &LocalWorktree) refresh_entries_for_paths(paths []string, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .barrier)!
	if mut scanner := cx.scanners[tree.id] {
		scanner.scan_requests << ScanRequest{ relative_paths: paths, done: [task.id] }
		cx.scanners[tree.id] = scanner
	} else {
		task.status = .ready
	}
	return cx.store_task(task)
}

pub fn (tree &LocalWorktree) add_path_prefix_to_scan(path string, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .barrier)!
	if mut scanner := cx.scanners[tree.id] {
		scanner.prefix_requests << PathPrefixScanRequest{ path: path, done: [task.id] }
		cx.scanners[tree.id] = scanner
	} else {
		task.status = .ready
	}
	return cx.store_task(task)
}

pub fn (tree &LocalWorktree) refresh_entry(path string, old_path ?string, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .refresh_entry)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	task.path = path.clone()
	if state.settings.is_path_excluded(path.clone()) {
		task.status = .ready
	} else {
		paths := if old := old_path { [old, path] } else { [path] }
		task.child = tree.refresh_entries_for_paths(paths, mut cx)!
	}
	return cx.store_task(task)
}

pub fn (tree &RemoteWorktree) insert_entry(entry ProtoEntry, scan_id u64, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .remote_insert)!
	task.proto_entry = entry
	task.child = tree.wait_for_snapshot(scan_id, mut cx)!
	return cx.store_task(task)
}

pub fn (tree &Worktree) copy_external_entries(target string, paths []string, fs FsBridge, mut cx WorktreeContext) !u64 {
	return if tree.is_local() {
		LocalWorktree{ id: tree.id }.copy_external_entries(target, paths, mut cx)!
	} else {
		RemoteWorktree{ id: tree.id }.copy_external_entries(target, paths, fs, mut cx)!
	}
}

pub fn (tree &LocalWorktree) copy_external_entries(target string, paths []string, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .copy_external_entries)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	directory := state.local_snapshot.snapshot.absolutize(target)
	for source in paths {
		name := state.fs.style.file_name(source.clone()) or { continue }
		destination := state.fs.style.join(directory.clone(), name)
		if paths_component_equal(source.clone(), destination.clone(), state.fs.style) { continue }
		task.paths << source.clone()
		task.targets << destination
	}
	if task.paths.len > 0 {
		cx.request_fs(mut task, FsRequest{ operation: .copy_recursive, path: task.paths[0].clone(), other_path: task.targets[0].clone(), overwrite: true })
	} else {
		task.stage = 1
	}
	return cx.store_task(task)
}

pub fn (tree &RemoteWorktree) copy_external_entries(target string, paths []string, fs FsBridge, mut cx WorktreeContext) !u64 {
	mut task := cx.begin_task(tree.id, .copy_external_entries)!
	local_lease := fs.retain(fs.resource) or {
		task.status = .failed
		task.failure = err.msg()
		cx.finalize_task(mut task)
		return err
	}
	task.retained << local_lease
	task.source_fs = FsBridge{ resource: local_lease, style: fs.style, execute: fs.execute, retain_native: fs.retain_native, release_native: fs.release_native }
	task.path = target
	task.paths = paths
	task.stage = 10
	return cx.store_task(task)
}

fn (mut cx WorktreeContext) start_response(id u64, child u64, operation RpcOperation, scan_id u64) !u64 {
	mut task := cx.begin_task(id, .handle_response)!
	task.child = child
	task.response_scan_id = scan_id
	task.rpc_operation = operation
	task.entity_lease = cx.retain(id)!
	return cx.store_task(task)
}

pub fn (tree &Worktree) handle_create_entry(request RpcRequest, mut cx WorktreeContext) !u64 {
	path := valid_rel_path(request.path)!
	scan := tree.scan_id(cx)
	child := tree.create_entry(path, request.is_directory, request.content, mut cx)!
	return cx.start_response(tree.id, child, .create_entry, scan)
}

pub fn (tree &Worktree) handle_trash_entry(request RpcRequest, mut cx WorktreeContext) !u64 {
	scan := tree.scan_id(cx)
	child_optional := tree.trash_entry(project_entry_id_from_proto(request.entry_id), mut cx)!
	child := child_optional.value or { return error('invalid entry') }
	return cx.start_response(tree.id, child, .trash_entry, scan)
}

pub fn (tree &Worktree) handle_delete_entry(request RpcRequest, mut cx WorktreeContext) !u64 {
	scan := tree.scan_id(cx)
	child_optional := if request.use_trash {
		tree.trash_entry(project_entry_id_from_proto(request.entry_id), mut cx)!
	} else {
		tree.delete_entry(project_entry_id_from_proto(request.entry_id), mut cx)!
	}
	child := child_optional.value or { return error('invalid entry') }
	return cx.start_response(tree.id, child, .delete_entry, scan)
}

pub fn (tree &Worktree) handle_restore_entry(request RpcRequest, mut cx WorktreeContext) !u64 {
	scan := tree.scan_id(cx)
	child := tree.restore_entry(request.trash_id, mut cx)!
	return cx.start_response(tree.id, child, .restore_entry, scan)
}

pub fn (tree &Worktree) handle_expand_entry(request RpcRequest, mut cx WorktreeContext) !u64 {
	optional := tree.expand_entry(project_entry_id_from_proto(request.entry_id), mut cx)!
	child := optional.value or { return error('no such entry') }
	return cx.start_response(tree.id, child, .expand_entry, 0)
}

pub fn (tree &Worktree) handle_expand_all_for_entry(request RpcRequest, mut cx WorktreeContext) !u64 {
	optional := tree.expand_all_for_entry(project_entry_id_from_proto(request.entry_id), mut cx)!
	child := optional.value or { return error('no such entry') }
	return cx.start_response(tree.id, child, .expand_all_for_entry, 0)
}
