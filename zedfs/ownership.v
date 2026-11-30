// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

import sync.arc

pub fn native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('zedfs requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, core: arc.new(NativeCore{ id: id, kind: kind, release: release }) }
}

pub fn clone_handle(value &NativeHandle) NativeHandle {
	return NativeHandle{ id: value.id, kind: value.kind, core: value.core.clone() }
}

pub fn (value &NativeHandle) clone() NativeHandle { return clone_handle(value) }

@[markused]
fn (mut core NativeCore) drop() { release_native(mut core) }

fn release_native(mut core NativeCore) { core.release(core.kind, core.id) }

@[markused]
pub fn (mut value NativeHandle) drop() { drop_handle(mut value) }

fn drop_handle(mut value NativeHandle) { value.core.drop() }

pub fn native_strong_count(value &NativeHandle) u64 { return value.core.strong_count() }

pub fn downgrade_native(value &NativeHandle) WeakNativeHandle {
	return WeakNativeHandle{ id: value.id, kind: value.kind, core: value.core.downgrade() }
}

pub fn (value &WeakNativeHandle) clone() WeakNativeHandle { return clone_weak_native(value) }

fn clone_weak_native(value &WeakNativeHandle) WeakNativeHandle {
	return WeakNativeHandle{ id: value.id, kind: value.kind, core: value.core.clone() }
}

pub fn upgrade_native(value &WeakNativeHandle) []NativeHandle {
	if core := value.core.upgrade() {
		return [NativeHandle{ id: value.id, kind: value.kind, core: core }]
	}
	return []NativeHandle{}
}

@[markused]
pub fn (mut value WeakNativeHandle) drop() { drop_weak_native(mut value) }

fn drop_weak_native(mut value WeakNativeHandle) { value.core.drop() }

pub fn (value &Path) clone() Path { return clone_path(value) }

pub fn clone_path(value &Path) Path {
	return Path{ encoding: value.encoding, raw: value.raw.clone(), wide: value.wide.clone() }
}

pub fn (value &PathEvent) clone() PathEvent { return clone_path_event(value) }

fn clone_path_event(value &PathEvent) PathEvent {
	return PathEvent{ path: clone_path(&value.path), kind: value.kind }
}

pub fn (value &FsError) clone() FsError { return clone_error(value) }

fn clone_error(value &FsError) FsError {
	return FsError{ kind: value.kind, message: value.message.clone(), os_code: value.os_code }
}

pub fn (value &TrashRestoreError) clone() TrashRestoreError { return clone_restore_error(value) }

fn clone_restore_error(value &TrashRestoreError) TrashRestoreError {
	return TrashRestoreError{ kind: value.kind, path: value.path.clone(), description: value.description.clone() }
}

pub fn (value &TrashItem) clone() TrashItem { return clone_trash_item(value) }

fn clone_trash_item(value &TrashItem) TrashItem {
	return TrashItem{ id: clone_path(&value.id), name: clone_path(&value.name), original_parent: clone_path(&value.original_parent), time_deleted: value.time_deleted }
}

fn (value &TrashedEntry) clone() TrashedEntry { return clone_trashed_entry(value) }

fn clone_trashed_entry(value &TrashedEntry) TrashedEntry {
	return TrashedEntry{ id: clone_path(&value.id), name: clone_path(&value.name), original_parent: clone_path(&value.original_parent) }
}

pub fn (value &FileHandle) clone() FileHandle { return clone_file_handle(value) }

fn clone_file_handle(value &FileHandle) FileHandle {
	return FileHandle{ owner: clone_handle(&value.owner) }
}

pub fn (value &RopeSnapshot) clone() RopeSnapshot { return clone_rope(value) }

fn clone_rope(value &RopeSnapshot) RopeSnapshot {
	return RopeSnapshot{ chunks: value.chunks.clone(), byte_len: value.byte_len }
}

pub fn (value &JobInfo) clone() JobInfo { return clone_job_info(value) }

fn clone_job_info(value &JobInfo) JobInfo {
	return JobInfo{ id: value.id, start_ns: value.start_ns, message: value.message.clone() }
}

pub fn (value &JobEvent) clone() JobEvent { return clone_job_event(value) }

fn clone_job_event(value &JobEvent) JobEvent {
	return JobEvent{ kind: value.kind, id: value.id, info: value.info.clone(), message: value.message.clone() }
}

pub fn (value &CommandSpec) clone() CommandSpec { return clone_command(value) }

fn clone_command(value &CommandSpec) CommandSpec {
	return CommandSpec{ program: clone_path(&value.program), cwd: clone_path(&value.cwd), args: value.args.clone(), path_args: value.path_args.clone(), stdout_null: value.stdout_null, stderr_piped: value.stderr_piped, kill_on_drop: value.kill_on_drop, untrusted: value.untrusted }
}

pub fn (value &CommandOutput) clone() CommandOutput { return clone_command_output(value) }

fn clone_command_output(value &CommandOutput) CommandOutput {
	return CommandOutput{ success: value.success, stdout: value.stdout.clone(), stderr: value.stderr.clone() }
}

pub fn (value &DirectoryEntry) clone() DirectoryEntry { return clone_directory_entry(value) }

fn clone_directory_entry(value &DirectoryEntry) DirectoryEntry {
	return DirectoryEntry{ name: clone_path(&value.name), full_path: value.full_path.clone() }
}

pub fn (value &NativeRequest) clone() NativeRequest { return clone_native_request(value) }

fn clone_native_request(value &NativeRequest) NativeRequest {
	return NativeRequest{ operation: value.operation, execution: value.execution, cancellation: value.cancellation, thread_name: value.thread_name.clone(), executor: value.executor.clone(), path: clone_path(&value.path), other: value.other.clone(), handles: value.handles.clone(), fs_captures: value.fs_captures.clone(), data: value.data.clone(), open_options: value.open_options, lock_kind: value.lock_kind, millis: value.millis, buffer_size: value.buffer_size, command: value.command.clone(), trash: value.trash.clone(), watcher_kind: value.watcher_kind, integer: value.integer }
}

pub fn (value &NativeReply) clone() NativeReply { return clone_native_reply(value) }

fn clone_native_reply(value &NativeReply) NativeReply {
	return NativeReply{ status: value.status, errors: value.errors.clone(), handles: value.handles.clone(), paths: value.paths.clone(), data: value.data.clone(), text: value.text.clone(), metadata: value.metadata, boolean: value.boolean, integer: value.integer, upper: value.upper, lower: value.lower, wide: value.wide.clone(), output: value.output.clone(), entries: value.entries.clone(), trash: value.trash.clone(), done: value.done }
}

pub fn (value &Host) clone() Host { return clone_host(value) }

fn clone_host(value &Host) Host {
	return Host{ owner: clone_handle(&value.owner), platform: value.platform, paths: value.paths, begin: value.begin, synchronous: value.synchronous, new_watcher: value.new_watcher, now_ns: value.now_ns, log: value.log, unsupported_rename_codes: value.unsupported_rename_codes.clone() }
}

pub fn clone_fs(value &Fs) Fs { return Fs{ core: value.core.clone() } }

pub fn (value &Fs) clone() Fs { return clone_fs(value) }

pub fn fs_strong_count(value &Fs) u64 { return value.core.strong_count() }

pub fn downgrade_fs(value &Fs) WeakFs { return WeakFs{ core: value.core.downgrade() } }

pub fn (value &WeakFs) clone() WeakFs { return clone_weak_fs(value) }

fn clone_weak_fs(value &WeakFs) WeakFs { return WeakFs{ core: value.core.clone() } }

pub fn upgrade_fs(value &WeakFs) []Fs {
	if core := value.core.upgrade() { return [Fs{ core: core }] }
	return []Fs{}
}

@[markused]
pub fn (mut value Fs) drop() { drop_fs(mut value) }

fn drop_fs(mut value Fs) { value.core.drop() }

@[markused]
pub fn (mut value WeakFs) drop() { drop_weak_fs(mut value) }

fn drop_weak_fs(mut value WeakFs) { value.core.drop() }

@[markused]
fn (mut core FsCore) drop() { drop_fs_core(mut core) }

fn drop_fs_core(mut core FsCore) {
	lock core.state {
		core.state.self_weak.clear()
		core.state.trash.clear()
	}
	core.next_job_id.drop()
	core.case_sensitive.drop()
	core.subscribers.drop()
	core.native_watcher.drop()
	core.poll_watcher.drop()
	core.executor.drop()
	core.bundled_git_binary_path.clear()
	core.host.unsupported_rename_codes.clear()
	core.host.owner.drop()
}

pub fn (value &PathItem) clone() PathItem { return clone_path_item(value) }

fn clone_path_item(value &PathItem) PathItem {
	return PathItem{ path: clone_path(&value.path), is_dir: value.is_dir }
}

pub fn (value &FsRequest) clone() FsRequest { return clone_fs_request(value) }

fn clone_fs_request(value &FsRequest) FsRequest {
	return FsRequest{ operation: value.operation, path: clone_path(&value.path), target: value.target.clone(), data: value.data.clone(), text: value.text.clone(), chunks: value.chunks.clone(), byte_len: value.byte_len, line_ending: value.line_ending, args: value.args.clone(), create: value.create, copy: value.copy, rename: value.rename, remove: value.remove, lock_kind: value.lock_kind, input: value.input.clone(), latency_ms: value.latency_ms, trash_id: value.trash_id }
}

@[markused]
fn (mut future NativeFuture) drop() { drop_native_future(mut future) }

fn drop_native_future(mut future NativeFuture) {
	if !future.completed { future.ticket[0].cancel(&future.ticket[0].owner, &future.request[0]) }
	future.ticket.clear()
	future.request.clear()
	future.host.drop()
}

fn start_native(host &Host, executor &NativeHandle, request NativeRequest) NativeFuture {
	mut captured := request
	captured.executor << clone_handle(executor)
	ticket := host.begin(&host.owner, &captured)
	return NativeFuture{ host: clone_handle(&host.owner), ticket: [ticket], request: [captured] }
}

fn poll_native(mut future NativeFuture) NativeReply {
	reply := future.ticket[0].poll(&future.ticket[0].owner, &future.request[0])
	if reply.status != .pending { future.completed = true }
	return reply
}

@[markused]
pub fn (mut value FileLock) drop() { drop_file_lock(mut value) }

fn drop_file_lock(mut value FileLock) { value.owner.drop() }

@[markused]
pub fn (mut value ReadSeek) drop() { drop_read_seek(mut value) }

fn drop_read_seek(mut value ReadSeek) { value.owner.drop() }

@[markused]
pub fn (mut value AsyncReader) drop() { drop_async_reader(mut value) }

fn drop_async_reader(mut value AsyncReader) { value.owner.drop() }

@[markused]
pub fn (mut value Archive) drop() { drop_archive(mut value) }

fn drop_archive(mut value Archive) { value.owner.drop() }

@[markused]
pub fn (mut value DirectoryStream) drop() { drop_directory_stream(mut value) }

fn drop_directory_stream(mut value DirectoryStream) { value.owner.drop() }
