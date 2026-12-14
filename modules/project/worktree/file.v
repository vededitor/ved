// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.gitstore

pub struct ExternalFile implements IClone {
pub:
	native_type string
}

pub type LanguageFile = ExternalFile | File

fn (file &File) validate_context(cx &WorktreeContext) ! {
	owner := file.ownership.owner or { return error('file reference was released') }
	identity := owner.get()
	if identity.context_id != cx.file_release_context || (cx.entity_leases[identity.entity_lease] or { u64(0) }) != file.worktree {
		return error('file reference belongs to a different worktree context')
	}
	if !cx.alive(file.worktree) { return error('worktree was dropped') }
}

fn (file &File) entity_context_id() u64 {
	if owner := file.ownership.owner { return owner.get().context_id }
	return 0
}

pub fn (left File) == (right File) bool {
	return left.worktree == right.worktree && left.entity_context_id() == right.entity_context_id()
		&& left.relative_path == right.relative_path && left.entry_id == right.entry_id
		&& left.state == right.state && left.local == right.local && left.private == right.private
}

pub fn (file &File) debug_string() string {
	return 'File { worktree: Entity(${file.entity_context_id()}:${file.worktree}), path: ${file.relative_path}, disk_state: ${file.state}, entry_id: ${file.entry_id}, is_local: ${file.local}, is_private: ${file.private} }'
}

pub fn (file &File) str() string { return file.debug_string() }

pub fn (left DiskState) == (right DiskState) bool {
	if left.kind != right.kind { return false }
	return match left.kind {
		.present { left.mtime == right.mtime && left.size == right.size }
		.historic { left.was_deleted == right.was_deleted }
		.new_file, .deleted { true }
	}
}

pub fn (file &File) as_local() ?File {
	if file.local && file.ownership.owner != none { return file.clone() }
	return none
}

pub fn (file &File) disk_state() DiskState { return file.state.clone() }

pub fn (file &File) path() string { return file.relative_path.clone() }

pub fn (file &File) full_path(cx &WorktreeContext) ?string {
	file.validate_context(cx) or { return none }
	state := cx.state(file.worktree) or { return none }
	return state.handle.full_path(file.relative_path, cx)
}

pub fn (file &File) file_system_abs_path(cx &WorktreeContext) ?string {
	file.validate_context(cx) or { return none }
	state := cx.state(file.worktree) or { return none }
	snapshot := state.handle.snapshot(cx) or { return none }
	return snapshot.absolutize(file.relative_path)
}

pub fn (file &File) file_name(cx &WorktreeContext) ?string {
	file.validate_context(cx) or { return none }
	if file.relative_path.len > 0 { return path_name(file.relative_path) }
	state := cx.state(file.worktree) or { return none }
	return (state.handle.snapshot(cx) or { return none }).root_label.clone()
}

pub fn (file &File) worktree_id(cx &WorktreeContext) u64 {
	file.validate_context(cx) or { return 0 }
	state := cx.state(file.worktree) or { return 0 }
	return (state.handle.snapshot(cx) or { return 0 }).worktree_id
}

pub fn (file &File) to_proto(cx &WorktreeContext) ProtoFile {
	file.validate_context(cx) or { panic(err.msg()) }
	return ProtoFile{
		worktree_id: file.worktree_id(cx)
		entry_id:    if id := file.entry_id { ?u64(id.value) } else { none }
		path:        file.relative_path
		mtime:       if file.state.kind == .present { ?i64(file.state.mtime) } else { none }
		is_deleted:  file.state.kind == .deleted || (file.state.kind == .historic && file.state.was_deleted)
		is_historic: file.state.kind == .historic
		private:     file.private
	}
}

pub fn (file &File) is_private() bool { return file.private }

pub fn (file &File) path_style(cx &WorktreeContext) ?gitstore.PathStyle {
	file.validate_context(cx) or { return none }
	state := cx.state(file.worktree) or { return none }
	return (state.handle.snapshot(cx) or { return none }).style
}

pub fn (_ &File) can_open() bool { return true }

pub fn (file &File) abs_path(cx &WorktreeContext) ?string { return file.file_system_abs_path(cx) }

pub fn (file &File) load(mut cx WorktreeContext) !u64 {
	return file.start_raw_load(.raw_load, mut cx)
}

pub fn (file &File) load_bytes(mut cx WorktreeContext) !u64 {
	return file.start_raw_load(.raw_load_bytes, mut cx)
}

fn (file &File) start_raw_load(kind TaskKind, mut cx WorktreeContext) !u64 {
	file.validate_context(cx)!
	if !file.local { return error('file is not local') }
	mut task := cx.begin_task(file.worktree, kind)!
	task.path = file.relative_path.clone()
	task.abs_path = file.abs_path(cx) or { return error('worktree was dropped') }
	cx.request_fs(mut task, FsRequest{ operation: .load_bytes, path: task.abs_path })
	return cx.store_task(task)
}

pub fn file_for_entry(entry Entry, tree Worktree, mut cx WorktreeContext) !File {
	ownership := cx.own_file(tree.id)!
	return File{
		worktree:      tree.id
		relative_path: entry.path
		entry_id:      entry.id
		state:         if mtime := entry.mtime {
			DiskState{ kind: .present, mtime: mtime, size: entry.size }
		} else {
			DiskState{}
		}
		local:         true
		private:       entry.is_private
		ownership:     ownership
	}
}

pub fn file_from_proto(proto ProtoFile, tree Worktree, mut cx WorktreeContext) !File {
	if !tree.is_remote() { return error('not remote') }
	snapshot := tree.snapshot(cx) or { return error('worktree was dropped') }
	if snapshot.worktree_id != proto.worktree_id { return error('worktree id does not match file') }
	path := valid_rel_path(proto.path)!
	state := if proto.is_historic {
		DiskState{ kind: .historic, was_deleted: proto.is_deleted }
	} else if proto.is_deleted {
		DiskState{ kind: .deleted }
	} else if mtime := proto.mtime {
		DiskState{ kind: .present, mtime: mtime }
	} else {
		DiskState{}
	}
	ownership := cx.own_file(tree.id)!
	return File{
		worktree:      tree.id
		relative_path: path
		state:         state
		entry_id:      if id := proto.entry_id {
			?ProjectEntryId(project_entry_id_from_proto(id))
		} else {
			none
		}
		local:         false
		private:       proto.private
		ownership:     ownership
	}
}

pub fn file_from_dyn(input ?LanguageFile) ?File {
	if value := input {
		if value is File { return value.clone() }
	}
	return none
}

pub fn (file &File) project_entry_id() ?ProjectEntryId {
	if file.state.kind == .deleted { return none }
	return file.entry_id
}

pub fn (file &File) retain(mut cx WorktreeContext) !File {
	cx.drain_file_releases()
	file.validate_context(cx)!
	return file.clone()
}

pub fn (mut file File) release(mut cx WorktreeContext) {
	file.ownership = FileOwnership{}
	cx.drain_file_releases()
}
