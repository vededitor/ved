// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

fn advance_metadata(fs &Fs, mut frame Frame) StepKind {
	if frame.request.operation in [.canonicalize, .canonicalize_windows] {
		return advance_canonicalize(fs, mut frame)
	}
	if frame.request.operation == .file_id {
		if frame.stage == 0 {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .open_file, path: request_path(&frame), open_options: OpenOptions{ read: true, backup_semantics: true } })
		}
		return await_io(fs, mut frame, 2, NativeRequest{ operation: .windows_file_id, execution: .unblock, handles: frame.file.clone() })
	}
	if frame.stage == 0 {
		return await_io(fs, mut frame, 1, NativeRequest{ operation: .symlink_metadata, execution: .background, path: request_path(&frame) })
	}
	if frame.stage == 3 {
		if !child_succeeded(mut frame) { return propagate_child(mut frame) }
		frame.index = 0
		frame.paths.clear()
		inode := frame.incoming[0].integer
		frame.incoming.clear()
		frame.byte_buffer = []u8{len: 8}
		for i in 0 .. 8 { frame.byte_buffer[i] = u8(inode >> (i * 8)) }
		return await_io(fs, mut frame, 4, NativeRequest{ operation: .windows_is_executable, execution: .background, path: request_path(&frame) })
	}
	return complete_metadata(fs, mut frame, false)
}

fn accept_metadata(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	if frame.request.operation in [.canonicalize, .canonicalize_windows] {
		return accept_canonicalize(fs, mut frame, reply)
	}
	if frame.request.operation == .file_id {
		if reply.status != .ready { return fail_native(mut frame, reply, '') }
		if frame.stage == 1 {
			if reply.handles.len != 1 { return missing_handle(mut frame) }
			frame.file = reply.handles.clone()
			return .again
		}
		return finish(mut frame, TaskOutput{ integer: (u64(reply.upper) << 32) | u64(reply.lower) })
	}
	if frame.stage == 1 {
		if reply.status != .ready {
			if reply_error(reply).kind in [.not_found, .not_a_directory] {
				return finish(mut frame, TaskOutput{})
			}
			return fail_native(mut frame, reply, '')
		}
		value := reply.metadata or { return fail(mut frame, io_error(.other, 'metadata adapter omitted metadata')) }
		frame.metadata = value
		frame.original_symlink = value.is_symlink
		if value.is_symlink {
			return await_io(fs, mut frame, 2, NativeRequest{ operation: .metadata, execution: .background, path: request_path(&frame) })
		}
	} else if frame.stage == 2 {
		if reply.status == .ready {
			frame.metadata = reply.metadata or { return fail(mut frame, io_error(.other, 'metadata adapter omitted target metadata')) }
		} else if reply_error(reply).kind != .not_found {
			log_fs(fs, 'warn', 'Failed to read symlink target metadata for path ${debug_path(fs, &frame.request.path)}: ${reply_error(reply).message}')
		}
	} else if frame.stage == 4 {
		if reply.status != .ready { return fail_native(mut frame, reply, '') }
		return complete_metadata(fs, mut frame, reply.boolean)
	}
	if platform(fs) == .windows {
		return await_child(mut frame, 3, FsRequest{ operation: .file_id, path: request_path(&frame) })
	}
	return complete_metadata(fs, mut frame, false)
}

fn complete_metadata(fs &Fs, mut frame Frame, executable bool) StepKind {
	value := frame.metadata or { return fail(mut frame, io_error(.other, 'metadata continuation missing value')) }
	mut inode := value.inode
	if platform(fs) == .windows {
		inode = 0
		for i in 0 .. frame.byte_buffer.len { inode |= u64(frame.byte_buffer[i]) << (i * 8) }
	}
	return finish(mut frame, TaskOutput{
		metadata: [Metadata{
			inode:         inode
			mtime:         value.modified or { MTime{} }
			is_symlink:    frame.original_symlink
			is_dir:        value.is_dir
			len:           value.len
			is_fifo:       is_unix(platform(fs)) && value.is_fifo
			is_executable: if platform(fs) == .windows {
				executable
			} else {
				value.is_file && (value.unix_mode & 0o111) != 0
			}
			is_writable:   !value.readonly
		}]
	})
}

fn advance_canonicalize(fs &Fs, mut frame Frame) StepKind {
	if platform(fs) != .windows {
		return await_io(fs, mut frame, 10, NativeRequest{ operation: .canonicalize, execution: .background, path: request_path(&frame) })
	}
	if frame.stage == 0 {
		if fs.core.get().host.paths.is_relative(&frame.request.path) {
			return await_io(fs, mut frame, 1, NativeRequest{ operation: .current_dir, execution: .background })
		}
		frame.paths = [request_path(&frame)]
	}
	return await_io(fs, mut frame, 2, NativeRequest{
		operation:   .volume_root
		execution:   .background
		path:        clone_path(&frame.paths[0])
		buffer_size: if frame.paths[0].encoding == .utf16 {
			frame.paths[0].wide.len + 2
		} else {
			frame.paths[0].raw.len + 2
		}
	})
}

fn accept_canonicalize(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	if reply.status != .ready {
		return fail_native(mut frame, reply, 'canonicalizing ${debug_path(fs, &frame.request.path)}')
	}
	match frame.stage {
		1 {
			if reply.paths.len != 1 {
				return fail(mut frame, io_error(.other, 'current directory adapter omitted path'))
			}
			frame.paths = [join_path(fs, &reply.paths[0], &frame.request.path)]
			return .again
		}
		2 {
			mut length := reply.wide.len
			for index in 0 .. reply.wide.len {
				if reply.wide[index] == 0 {
					length = index
					break
				}
			}
			frame.paths << wide_path(reply.wide[..length].clone())
			return await_io(fs, mut frame, 3, NativeRequest{ operation: .canonicalize, execution: .background, path: clone_path(&frame.paths[0]) })
		}
		3 {
			if reply.paths.len != 1 {
				return fail(mut frame, io_error(.other, 'canonicalize adapter omitted path'))
			}
			frame.paths << clone_path(&reply.paths[0])
			return await_io(fs, mut frame, 4, NativeRequest{ operation: .canonicalize, execution: .background, path: clone_path(&frame.paths[1]) })
		}
		4 {
			if reply.paths.len != 1 {
				return fail(mut frame, io_error(.other, 'canonicalize adapter omitted root'))
			}
			return canonical_rebase(fs, mut frame, strip_path_prefix(fs, &frame.paths[2], &reply.paths[0]))
		}
		10 { return finish(mut frame, TaskOutput{ paths: reply.paths.clone() }) }
		else { panic('invalid canonicalization continuation') }
	}
}

fn canonical_rebase(fs &Fs, mut frame Frame, relative PathChoice) StepKind {
	if relative.values.len == 1 {
		return finish(mut frame, TaskOutput{ paths: [join_path(fs, &frame.paths[1], &relative.values[0])] })
	}
	return finish(mut frame, TaskOutput{ paths: [clone_path(&frame.paths[2])] })
}

fn advance_directory(fs &Fs, mut frame Frame) StepKind {
	if frame.request.operation == .directory_next {
		return await_io(fs, mut frame, 1, NativeRequest{ operation: .directory_next, handles: frame.request.input.clone() })
	}
	return await_io(fs, mut frame, 1, NativeRequest{ operation: .read_dir_open, execution: .background, path: request_path(&frame), open_options: OpenOptions{ read: true, directory: is_unix(platform(fs)), close_on_exec: is_unix(platform(fs)) } })
}

fn accept_directory(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	if frame.request.operation == .directory_next {
		if reply.status != .ready {
			return fail_native(mut frame, reply, 'failed to read directory entry in ${debug_path(fs, &frame.request.path)}')
		}
		if reply.done { return finish(mut frame, TaskOutput{ done: true }) }
		if reply.entries.len != 1 {
			return fail(mut frame, io_error(.other, 'directory iterator omitted an entry'))
		}
		entry := &reply.entries[0]
		if is_unix(platform(fs)) {
			if entry.name.raw in ['.', '..'] { return .again }
			return finish(mut frame, TaskOutput{ paths: [join_path(fs, &frame.request.path, &entry.name)] })
		}
		if entry.full_path.len != 1 {
			return fail(mut frame, io_error(.other, 'directory entry omitted its full path'))
		}
		return finish(mut frame, TaskOutput{ paths: entry.full_path.clone() })
	}
	if reply.status != .ready {
		return fail_native(mut frame, reply, if frame.stage == 1 {
			'failed to open directory ${debug_path(fs, &frame.request.path)}'
		} else {
			'failed to read directory ${debug_path(fs, &frame.request.path)}'
		})
	}
	if reply.handles.len != 1 { return missing_handle(mut frame) }
	if frame.stage == 1 && is_unix(platform(fs)) {
		return await_io(fs, mut frame, 2, NativeRequest{ operation: .read_dir_init, execution: .background, handles: reply.handles.clone() })
	}
	return finish(mut frame, TaskOutput{ directories: [DirectoryStream{ owner: clone_handle(&reply.handles[0]), path: request_path(&frame), unix: is_unix(platform(fs)) }] })
}
