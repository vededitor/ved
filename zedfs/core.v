// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

import sync.arc

pub fn new_real_fs(host Host, executor NativeHandle, git_binary_path []Path) Fs {
	native_watcher := host.new_watcher(&host.owner, .native, &executor)
	poll_watcher := host.new_watcher(&host.owner, .poll, &executor)
	fs := Fs{
		core: arc.new(FsCore{
			host:                    host
			executor:                executor
			bundled_git_binary_path: git_binary_path
			native_watcher:          native_watcher
			poll_watcher:            poll_watcher
			next_job_id:             arc.new_atomic(u64(0))
			subscribers:             arc.new(SubscriberCore{ state: Subscribers{} })
			case_sensitive:          arc.new_atomic(u8(0))
			state:                   FsStorage{ trash: [TrashSlot{ generation: 0 }] }
		})
	}
	core := fs.core.get()
	lock core.state {
		core.state.self_weak << downgrade_fs(&fs)
	}
	return fs
}

fn is_unix(platform Platform) bool { return platform in [.linux, .macos, .freebsd, .other_unix] }

fn platform(fs &Fs) Platform { return fs.core.get().host.platform }

fn debug_path(fs &Fs, value &Path) string { return fs.core.get().host.paths.debug(value) }

fn display_path(fs &Fs, value &Path) string { return fs.core.get().host.paths.display(value) }

fn parent_path(fs &Fs, value &Path) PathChoice { return fs.core.get().host.paths.parent(value) }

fn join_path(fs &Fs, base &Path, tail &Path) Path {
	return fs.core.get().host.paths.join(base, tail)
}

fn strip_path_prefix(fs &Fs, value &Path, prefix &Path) PathChoice {
	return fs.core.get().host.paths.strip_prefix(value, prefix)
}

fn path_is_empty(fs &Fs, value &Path) bool { return fs.core.get().host.paths.is_empty(value) }

fn synchronous(fs &Fs, request NativeRequest) NativeReply {
	core := fs.core.get()
	return core.host.synchronous(&core.host.owner, &request)
}

fn log_fs(fs &Fs, level string, message string) {
	core := fs.core.get()
	core.host.log(&core.host.owner, level, message)
}

fn insert_trash(fs &Fs, entry TrashedEntry) TrashId {
	core := fs.core.get()
	lock core.state {
		if core.state.free_indices.len > 0 {
			index := core.state.free_indices.pop()
			generation := core.state.trash[index].generation | 1
			core.state.trash[index].generation = generation
			core.state.trash[index].entry = [clone_trashed_entry(&entry)]
			return TrashId{ index: index, generation: generation }
		}
		index := u32(core.state.trash.len)
		core.state.trash << TrashSlot{ entry: [clone_trashed_entry(&entry)] }
		return TrashId{ index: index }
	}
}

struct TrashEntryChoice implements Owned {
	values []TrashedEntry
}

fn lookup_trash(fs &Fs, id TrashId) TrashEntryChoice {
	core := fs.core.get()
	rlock core.state {
		if id.index > 0 && id.index < u32(core.state.trash.len) && core.state.trash[id.index].generation == id.generation && core.state.trash[id.index].entry.len == 1 {
			return TrashEntryChoice{ values: core.state.trash[id.index].entry.clone() }
		}
	}
	return TrashEntryChoice{}
}

fn remove_trash(fs &Fs, id TrashId) {
	core := fs.core.get()
	lock core.state {
		if id.index > 0 && id.index < u32(core.state.trash.len) && core.state.trash[id.index].generation == id.generation && core.state.trash[id.index].entry.len == 1 {
			core.state.trash[id.index].entry.clear()
			core.state.trash[id.index].generation++
			core.state.free_indices << id.index
		}
	}
}

pub fn original_path_for_trash_id(fs &Fs, id TrashId) PathChoice {
	return original_path_from_entry(fs, lookup_trash(fs, id))
}

fn original_path_from_entry(fs &Fs, entry TrashEntryChoice) PathChoice {
	if entry.values.len == 0 { return PathChoice{} }
	return PathChoice{ values: [join_path(fs, &entry.values[0].original_parent, &entry.values[0].name)] }
}

pub fn path_exists(fs &Fs, path &Path) bool {
	return reply_is_success(synchronous(fs, NativeRequest{ operation: .symlink_metadata, path: clone_path(path) }))
}

fn reply_is_success(reply NativeReply) bool { return reply.status == .ready }

pub fn is_path_case_sensitive(fs &Fs, path &Path) !bool {
	return synchronous_boolean(synchronous(fs, NativeRequest{ operation: .case_insensitive_path, path: clone_path(path) }), true)
}

pub fn requires_poll_watcher(fs &Fs, path &Path) !bool {
	return synchronous_boolean(synchronous(fs, NativeRequest{ operation: .requires_poll_watcher, path: clone_path(path) }), false)
}

fn synchronous_boolean(reply NativeReply, invert bool) !bool {
	if reply.status != .ready { return error(reply_error(&reply).message) }
	return if invert { !reply.boolean } else { reply.boolean }
}

pub fn start_native_watcher(fs &Fs) ! {
	return synchronous_unit(synchronous(fs, NativeRequest{ operation: .watcher_ensure_backend, handles: [clone_handle(&fs.core.get().native_watcher)] }))
}

fn synchronous_unit(reply NativeReply) ! {
	if reply.status != .ready { return error(reply_error(&reply).message) }
}

pub fn record_watcher_diagnostics(fs &Fs) !WatchRecording {
	return recording_from_reply(synchronous(fs, NativeRequest{
		operation: .watcher_record
		handles:   [
			clone_handle(&fs.core.get().native_watcher),
			clone_handle(&fs.core.get().poll_watcher),
		]
	}))
}

fn recording_from_reply(reply NativeReply) !WatchRecording {
	if reply.status != .ready || reply.handles.len != 1 {
		return error(reply_error(&reply).message)
	}
	return WatchRecording{ owner: clone_handle(&reply.handles[0]) }
}

pub fn open_repo(fs &Fs, dot_git &Path, system_git []Path) !NativeHandle {
	core := fs.core.get()
	mut bundled := []CommandSpec{}
	if core.bundled_git_binary_path.len == 1 {
		bundled << CommandSpec{ program: clone_path(&core.bundled_git_binary_path[0]), cwd: clone_path(dot_git) }
	}
	return repository_from_reply(synchronous(fs, NativeRequest{ operation: .open_repo, path: clone_path(dot_git), other: system_git, command: bundled, handles: [clone_handle(&core.executor)] }))
}

fn repository_from_reply(reply NativeReply) !NativeHandle {
	if reply.status != .ready || reply.handles.len != 1 {
		return error(reply_error(&reply).message)
	}
	return clone_handle(&reply.handles[0])
}

pub fn is_fake(_fs &Fs) bool { return false }

pub fn watcher_add(fs &Fs, watcher &Watcher, path &Path) ! {
	if platform(fs) !in [.linux, .freebsd] { return }
	return synchronous_unit(synchronous(fs, NativeRequest{ operation: .watcher_add, handles: [clone_handle(&watcher.owner)], path: clone_path(path) }))
}

pub fn watcher_remove(fs &Fs, watcher &Watcher, path &Path) ! {
	if platform(fs) !in [.linux, .freebsd] { return }
	return synchronous_unit(synchronous(fs, NativeRequest{ operation: .watcher_remove, handles: [clone_handle(&watcher.owner)], path: clone_path(path) }))
}

pub fn read_sync(fs &Fs, reader &ReadSeek, count int) NativeReply {
	return synchronous(fs, NativeRequest{ operation: .sync_read, handles: [clone_handle(&reader.owner)], buffer_size: count })
}

pub fn seek_sync(fs &Fs, reader &ReadSeek, position i64, whence int) NativeReply {
	return synchronous(fs, NativeRequest{ operation: .sync_seek, handles: [clone_handle(&reader.owner)], integer: position, buffer_size: whence })
}

pub fn path_to_c_string(fs &Fs, value &Path) ![]u8 {
	if value.encoding != .bytes { return error('Unix path requires byte encoding') }
	if value.raw.contains('\x00') {
		return error('path contains interior NUL: ${display_path(fs, value)}')
	}
	mut bytes := value.raw.bytes()
	bytes << u8(0)
	return bytes
}

pub fn current_path(fs &Fs, handle &FileHandle) !Path {
	if platform(fs) == .linux {
		return linux_fd_path(fs, synchronous(fs, NativeRequest{ operation: .file_descriptor, handles: [clone_handle(&handle.owner)] }))
	}
	if platform(fs) == .windows {
		return windows_current_path_size(fs, handle, synchronous(fs, NativeRequest{ operation: .windows_final_path_size, handles: [clone_handle(&handle.owner)] }))
	}
	return unix_current_path(fs, synchronous(fs, NativeRequest{
		operation: .path_from_fd
		handles:   [clone_handle(&handle.owner)]
		integer:   if platform(fs) == .freebsd {
			1
		} else {
			0
		}
	}))
}

fn unix_current_path(fs &Fs, reply NativeReply) !Path {
	if reply.status != .ready { return error(reply_error(&reply).message) }
	if platform(fs) in [.macos, .freebsd] && reply.integer == ~u64(0) {
		return error('fcntl returned -1')
	}
	if reply.paths.len != 1 || path_is_empty(fs, &reply.paths[0]) {
		return error('Could find a path for the file handle')
	}
	if platform(fs) == .linux {
		return linux_current_path(fs, &reply.paths[0], fs.core.get().host.paths.file_name(&reply.paths[0]))
	}
	return clone_path(&reply.paths[0])
}

fn linux_current_path(fs &Fs, value &Path, name PathChoice) !Path {
	if name.values.len == 1 && display_path(fs, &name.values[0]).ends_with(' (deleted)') {
		return error('file was deleted')
	}
	return clone_path(value)
}

fn windows_current_path_size(fs &Fs, handle &FileHandle, reply NativeReply) !Path {
	if reply.status != .ready || reply.integer == 0 {
		return error('GetFinalPathNameByHandleW returned 0 length')
	}
	return windows_current_path_buffer(synchronous(fs, NativeRequest{ operation: .windows_final_path, handles: [clone_handle(&handle.owner)], buffer_size: int(reply.integer + 1) }))
}

fn windows_current_path_buffer(reply NativeReply) !Path {
	if reply.status != .ready || reply.integer == 0 {
		return error('GetFinalPathNameByHandleW failed to write path')
	}
	if reply.integer > u64(reply.wide.len) {
		return error('native adapter returned a truncated file path')
	}
	return wide_path(reply.wide[..int(reply.integer)].clone())
}

fn linux_fd_path(fs &Fs, descriptor NativeReply) !Path {
	if descriptor.status != .ready { return error(reply_error(&descriptor).message) }
	return unix_current_path(fs, synchronous(fs, NativeRequest{ operation: .read_link, path: path('/proc/self/fd/${descriptor.integer}') }))
}
