// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

fn advance_frame(fs &Fs, mut frame Frame) StepKind {
	return match frame.request.operation {
		.create_dir, .create_file, .create_file_with, .extract_tar_file, .open_sync, .open_handle,
		.load, .load_bytes, .load_default, .is_file, .is_dir, .is_symlink, .read_link, .watch {
			advance_simple(fs, mut frame)
		}
		.create_symlink, .copy_file, .rename, .remove_dir, .remove_file {
			advance_mutation(fs, mut frame)
		}
		.lock_file, .try_lock_file, .open_lock_file, .try_lock_open_file {
			advance_lock(fs, mut frame)
		}
		.trash, .restore { advance_trash(fs, mut frame) }
		.atomic_write, .save, .write { advance_write(fs, mut frame) }
		.metadata, .file_id, .canonicalize, .canonicalize_windows {
			advance_metadata(fs, mut frame)
		}
		.read_dir, .directory_next { advance_directory(fs, mut frame) }
		.git_init, .git_clone, .git_config, .git_command { advance_git(fs, mut frame) }
		.is_case_sensitive { advance_case(fs, mut frame) }
		.copy_recursive, .read_dir_items, .read_recursive { advance_recursive(fs, mut frame) }
	}
}

fn accept_ready_io(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	return match frame.request.operation {
		.create_dir, .create_file, .create_file_with, .extract_tar_file, .open_sync, .open_handle,
		.load, .load_bytes, .load_default, .is_file, .is_dir, .is_symlink, .read_link, .watch {
			accept_simple(fs, mut frame, reply)
		}
		.create_symlink, .copy_file, .rename, .remove_dir, .remove_file {
			accept_mutation(fs, mut frame, reply)
		}
		.lock_file, .try_lock_file, .open_lock_file, .try_lock_open_file {
			accept_lock(fs, mut frame, reply)
		}
		.trash, .restore { accept_trash(fs, mut frame, reply) }
		.atomic_write, .save, .write { accept_write(fs, mut frame, reply) }
		.metadata, .file_id, .canonicalize, .canonicalize_windows {
			accept_metadata(fs, mut frame, reply)
		}
		.read_dir, .directory_next { accept_directory(fs, mut frame, reply) }
		.git_init, .git_clone, .git_config, .git_command { accept_git(fs, mut frame, reply) }
		.is_case_sensitive { accept_case(fs, mut frame, reply) }
		.copy_recursive, .read_dir_items, .read_recursive {
			panic('recursive tasks use child operations')
		}
	}
}

fn advance_simple(fs &Fs, mut frame Frame) StepKind {
	match frame.request.operation {
		.create_dir {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .create_dir_all, path: request_path(&frame) })
		}
		.create_file, .create_file_with {
			if frame.stage == 1 {
				assert frame.file.len == 1 && frame.request.input.len == 1
				return await_io(fs, mut frame, 2, NativeRequest{
					operation: .copy_reader
					handles:   [
						clone_handle(&frame.request.input[0]),
						clone_handle(&frame.file[0]),
					]
				})
			}
			options := frame.request.create
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .open_file, path: request_path(&frame), open_options: OpenOptions{ write: true, create: true, truncate: frame.request.operation == .create_file_with || options.overwrite, create_new: frame.request.operation == .create_file && !options.overwrite && !options.ignore_if_exists } })
		}
		.extract_tar_file {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .unpack_archive, path: request_path(&frame), handles: frame.request.input.clone() })
		}
		.open_sync, .open_handle {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .open_file, path: request_path(&frame), open_options: OpenOptions{ read: true, backup_semantics: frame.request.operation == .open_handle && platform(fs) == .windows } })
		}
		.load {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .read_utf8_file, execution: .background, path: request_path(&frame) })
		}
		.load_bytes, .load_default {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .read_file, execution: .background, path: request_path(&frame) })
		}
		.is_file, .is_dir {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .metadata, path: request_path(&frame) })
		}
		.is_symlink {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .symlink_metadata, execution: .background, path: request_path(&frame) })
		}
		.read_link {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .read_link, execution: .background, path: request_path(&frame) })
		}
		.watch {
			core := fs.core.get()
			// The Rust self-weak upgrade is valid because this task owns the receiver.
			return await_io(fs, mut frame, 1, NativeRequest{
				operation:   .watcher_watch
				path:        request_path(&frame)
				millis:      frame.request.latency_ms
				fs_captures: [clone_fs(fs)]
				handles:     [
					clone_handle(&core.native_watcher),
					clone_handle(&core.poll_watcher),
					clone_handle(&core.executor),
				]
			})
		}
		else { panic('invalid simple operation') }
	}
}

fn accept_simple(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	operation := frame.request.operation
	if operation in [.is_file, .is_dir] {
		if reply.status != .ready { return finish(mut frame, TaskOutput{ boolean: false }) }
		value := reply.metadata or { return fail(mut frame, io_error(.other, 'metadata adapter omitted metadata')) }
		return finish(mut frame, TaskOutput{
			boolean: if operation == .is_file {
				value.is_file
			} else {
				value.is_dir
			}
		})
	}
	if reply.status != .ready {
		context := if operation in [.create_file, .create_file_with] && frame.stage == 1 {
			'Failed to create file at ${debug_path(fs, &frame.request.path)}'
		} else if operation == .load {
			'Failed to read file ${display_path(fs, &frame.request.path)}'
		} else {
			''
		}
		return fail_native(mut frame, reply, context)
	}
	match operation {
		.create_file_with {
			if frame.stage == 1 {
				if reply.handles.len != 1 { return missing_handle(mut frame) }
				frame.file = reply.handles.clone()
				return .again
			}
			return finish(mut frame, TaskOutput{})
		}
		.open_sync {
			if reply.handles.len != 1 { return missing_handle(mut frame) }
			return finish(mut frame, TaskOutput{ readers: [ReadSeek{ owner: clone_handle(&reply.handles[0]) }] })
		}
		.open_handle {
			if reply.handles.len != 1 { return missing_handle(mut frame) }
			return finish(mut frame, TaskOutput{ handles: [FileHandle{ owner: clone_handle(&reply.handles[0]) }] })
		}
		.load { return finish(mut frame, TaskOutput{ text: reply.text.clone() }) }
		.load_bytes { return finish(mut frame, TaskOutput{ bytes: reply.data.clone() }) }
		.load_default {
			text := strict_utf8(&reply.data) or { return fail(mut frame, io_error(.utf8, err.msg())) }
			return finish(mut frame, TaskOutput{ text: text })
		}
		.read_link { return finish(mut frame, TaskOutput{ paths: reply.paths.clone() }) }
		.is_symlink {
			value := reply.metadata or { return fail(mut frame, io_error(.other, 'metadata adapter omitted metadata')) }
			return finish(mut frame, TaskOutput{ boolean: value.is_symlink })
		}
		.watch {
			if reply.handles.len != 2 { return missing_handle(mut frame) }
			return finish(mut frame, TaskOutput{ watches: [WatchSubscription{ stream: clone_handle(&reply.handles[0]), watcher: clone_handle(&reply.handles[1]), fs: clone_fs(fs) }] })
		}
		else { return finish(mut frame, TaskOutput{}) }
	}
}

fn missing_handle(mut frame Frame) StepKind {
	return fail(mut frame, io_error(.other, 'native adapter omitted the required owned handle'))
}

fn advance_mutation(fs &Fs, mut frame Frame) StepKind {
	match frame.request.operation {
		.create_symlink {
			assert frame.request.target.len == 1
			if platform(fs) != .windows {
				return await_io(fs, mut frame, 2, NativeRequest{ operation: .symlink_unix, path: request_path(&frame), other: frame.request.target.clone() })
			}
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .metadata, path: target_path(&frame) })
		}
		.copy_file {
			if frame.stage == 0 && !frame.request.copy.overwrite {
				return await_io(fs, mut frame, 1, NativeRequest{ operation: .metadata, path: target_path(&frame) })
			}
			return await_io(fs, mut frame, 2, NativeRequest{ operation: .copy_file, path: request_path(&frame), other: frame.request.target.clone() })
		}
		.rename { return advance_rename(fs, mut frame) }
		.remove_dir {
			return await_io(fs, mut frame, 1, NativeRequest{
				operation: if frame.request.remove.recursive {
					.remove_dir_all
				} else {
					.remove_dir
				}
				path:      request_path(&frame)
			})
		}
		.remove_file {
			if frame.stage == 0 && platform(fs) == .windows {
				return await_child(mut frame, 1, FsRequest{ operation: .metadata, path: request_path(&frame) })
			}
			if frame.stage == 1 {
				if child_succeeded(mut frame) && frame.incoming[0].metadata.len == 1 && frame.incoming[0].metadata[0].is_symlink && frame.incoming[0].metadata[0].is_dir {
					frame.incoming.clear()
					return await_child(mut frame, 2, FsRequest{ operation: .remove_dir, path: request_path(&frame), remove: RemoveOptions{ ignore_if_not_exists: true } })
				}
				frame.incoming.clear()
			}
			if frame.stage == 2 { return propagate_child(mut frame) }
			return await_io(fs, mut frame, 3, NativeRequest{ operation: .remove_file, path: request_path(&frame) })
		}
		else { panic('invalid mutation operation') }
	}
}

fn accept_mutation(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	operation := frame.request.operation
	if operation == .rename { return accept_rename(fs, mut frame, reply) }
	if operation == .copy_file && frame.stage == 1 {
		if reply.status == .ready {
			if frame.request.copy.ignore_if_exists { return finish(mut frame, TaskOutput{}) }
			return fail(mut frame, io_error(.already_exists, '${debug_path(fs, &frame.request.target[0])} already exists'))
		}
		frame.stage = 2
		return .again
	}
	if operation == .create_symlink && frame.stage == 1 {
		if reply.status != .ready { return fail_native(mut frame, reply, '') }
		value := reply.metadata or { return fail(mut frame, io_error(.other, 'metadata adapter omitted metadata')) }
		if value.is_dir {
			return await_io(fs, mut frame, 3, NativeRequest{
				operation: .command_output
				command:   [CommandSpec{
					program:   path('cmd')
					args:      [
						'/C',
						'mklink',
						'/J',
					]
					path_args: [
						request_path(&frame),
						target_path(&frame),
					]
				}]
			})
		}
		return await_io(fs, mut frame, 2, NativeRequest{ operation: .symlink_file_windows, path: request_path(&frame), other: frame.request.target.clone() })
	}
	if reply.status != .ready {
		if operation in [.remove_dir, .remove_file] && frame.request.remove.ignore_if_not_exists && reply_error(reply).kind == .not_found {
			return finish(mut frame, TaskOutput{})
		}
		return fail_native(mut frame, reply, '')
	}
	if operation == .create_symlink && frame.stage == 3 {
		if reply.output.len != 1 || !reply.output[0].success {
			return fail(mut frame, io_error(.other, 'Failed to create junction from ${debug_path(fs, &frame.request.path)} to ${debug_path(fs, &frame.request.target[0])}'))
		}
	}
	return finish(mut frame, TaskOutput{})
}

fn advance_rename(fs &Fs, mut frame Frame) StepKind {
	if frame.stage == 0 && frame.request.rename.create_parents {
		return rename_parent(fs, mut frame, parent_path(fs, &frame.request.target[0]))
	}
	if frame.stage == 1 {
		if !child_succeeded(mut frame) { return propagate_child(mut frame) }
		frame.incoming.clear()
		frame.stage = 2
	}
	if frame.request.rename.overwrite {
		return await_io(fs, mut frame, 5, NativeRequest{ operation: .rename, path: request_path(&frame), other: frame.request.target.clone() })
	}
	if frame.stage < 3 && platform(fs) in [.linux, .macos, .windows] {
		if platform(fs) in [.linux, .macos] {
			_ := path_to_c_string(fs, &frame.request.path) or { return fail(mut frame, io_error(.invalid_input, err.msg())) }
			_ := path_to_c_string(fs, &frame.request.target[0]) or { return fail(mut frame, io_error(.invalid_input, err.msg())) }
		}
		return await_io(fs, mut frame, 3, NativeRequest{ operation: .rename_no_replace, execution: .background, path: request_path(&frame), other: frame.request.target.clone() })
	}
	return await_io(fs, mut frame, 4, NativeRequest{ operation: .metadata, path: target_path(&frame) })
}

fn rename_parent(fs &Fs, mut frame Frame, parent PathChoice) StepKind {
	if parent.values.len == 1 {
		return await_child(mut frame, 1, FsRequest{ operation: .create_dir, path: clone_path(&parent.values[0]) })
	}
	frame.stage = 2
	return advance_rename(fs, mut frame)
}

fn accept_rename(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	if frame.stage == 3 {
		if reply.status == .ready { return finish(mut frame, TaskOutput{}) }
		error := reply_error(reply)
		if error.kind == .already_exists {
			if frame.request.rename.ignore_if_exists { return finish(mut frame, TaskOutput{}) }
			return fail(mut frame, clone_error(&error))
		}
		if code := error.os_code {
			if code in fs.core.get().host.unsupported_rename_codes { return .again }
		}
		return fail(mut frame, clone_error(&error))
	}
	if frame.stage == 4 {
		if reply.status == .ready {
			if frame.request.rename.ignore_if_exists { return finish(mut frame, TaskOutput{}) }
			return fail(mut frame, io_error(.already_exists, '${debug_path(fs, &frame.request.target[0])} already exists'))
		}
		return await_io(fs, mut frame, 5, NativeRequest{ operation: .rename, path: request_path(&frame), other: frame.request.target.clone() })
	}
	if reply.status != .ready { return fail_native(mut frame, reply, '') }
	return finish(mut frame, TaskOutput{})
}

fn advance_lock(fs &Fs, mut frame Frame) StepKind {
	if frame.stage == 0 && frame.request.operation != .try_lock_open_file {
		return await_io(fs, mut frame, 1, NativeRequest{ operation: .open_file, execution: .background, path: request_path(&frame), open_options: OpenOptions{ read: true, write: true, create: true } })
	}
	if frame.request.operation == .try_lock_open_file && frame.file.len == 0 {
		frame.file = frame.request.input.clone()
	}
	return await_io(fs, mut frame, 2, NativeRequest{ operation: .try_lock, execution: .background, path: request_path(&frame), handles: frame.file.clone(), lock_kind: frame.request.lock_kind })
}

fn accept_lock(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	if frame.stage == 1 {
		if reply.status != .ready {
			return fail_native(mut frame, reply, 'opening ${debug_path(fs, &frame.request.path)}')
		}
		if reply.handles.len != 1 { return missing_handle(mut frame) }
		if frame.request.operation == .open_lock_file {
			return finish(mut frame, TaskOutput{ handles: [FileHandle{ owner: clone_handle(&reply.handles[0]) }] })
		}
		frame.file = reply.handles.clone()
		return .again
	}
	if frame.stage == 3 {
		if reply.status != .ready { return fail_native(mut frame, reply, '') }
		return .again
	}
	acquired := reply.status == .ready
	if !acquired && reply_error(reply).kind != .would_block {
		return fail_native(mut frame, reply, 'locking ${debug_path(fs, &frame.request.path)}')
	}
	if frame.request.operation == .try_lock_open_file {
		return finish(mut frame, TaskOutput{ boolean: acquired })
	}
	if acquired {
		return finish(mut frame, TaskOutput{ locks: [new_file_lock(clone_handle(&frame.file[0]))] })
	}
	if frame.request.operation == .try_lock_file { return finish(mut frame, TaskOutput{}) }
	delay := frame.retry_delay
	frame.retry_delay = if delay * 2 > 250 { 250 } else { delay * 2 }
	return await_io(fs, mut frame, 3, NativeRequest{ operation: .timer, millis: delay })
}

fn advance_trash(fs &Fs, mut frame Frame) StepKind {
	if frame.request.operation == .trash {
		return await_io(fs, mut frame, 1, NativeRequest{ operation: .absolute_path, path: request_path(&frame) })
	}
	return restore_entry(fs, mut frame, lookup_trash(fs, frame.request.trash_id))
}

fn restore_entry(fs &Fs, mut frame Frame, entry TrashEntryChoice) StepKind {
	if entry.values.len == 0 {
		return finish(mut frame, TaskOutput{ status: .failed, restore_errors: [TrashRestoreError{ kind: .already_restored }] })
	}
	frame.trash_entry = entry.values.clone()
	frame.paths = [join_path(fs, &entry.values[0].original_parent, &entry.values[0].name)]
	return await_io(fs, mut frame, 1, NativeRequest{ operation: .restore_detached, execution: .detached_thread, cancellation: .detach, thread_name: 'restore trashed item', trash: [into_trash_item(clone_trashed_entry(&entry.values[0]))] })
}

fn accept_trash(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	if frame.request.operation == .restore {
		if reply.status != .ready {
			error := reply_error(reply)
			if error.kind == .thread_start_failed { panic('The OS can spawn a threads') }
			if error.kind == .thread_panicked { panic('Restore all never panics') }
			return finish(mut frame, TaskOutput{ status: .failed, restore_errors: [restore_error_from_native(&error, reply.paths.clone())] })
		}
		remove_trash(fs, frame.request.trash_id)
		return finish(mut frame, TaskOutput{ paths: frame.paths.clone() })
	}
	if reply.status != .ready {
		return fail_native(mut frame, reply, if frame.stage == 1 {
			'Could not get absolute path'
		} else {
			'Could not trash file'
		})
	}
	if frame.stage == 1 {
		if reply.paths.len != 1 {
			return fail(mut frame, io_error(.other, 'absolute path adapter omitted path'))
		}
		return await_io(fs, mut frame, 2, NativeRequest{ operation: .trash_delete, execution: .unblock, path: clone_path(&reply.paths[0]) })
	}
	if reply.trash.len != 1 {
		return fail(mut frame, io_error(.other, 'trash adapter omitted deleted item'))
	}
	id := insert_trash(fs, trashed_entry_from_item(clone_trash_item(&reply.trash[0])))
	return finish(mut frame, TaskOutput{ trash_id: id })
}
