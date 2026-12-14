// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

fn advance_write(fs &Fs, mut frame Frame) StepKind {
	if frame.request.operation == .atomic_write {
		if frame.stage == 0 {
			return atomic_parent(fs, mut frame, parent_path(fs, &frame.request.path))
		}
		if frame.stage == 1 { return atomic_create_temp(fs, mut frame) }
		if frame.stage == 3 && platform(fs) == .windows {
			return await_io(fs, mut frame, 4, NativeRequest{ operation: .open_file, execution: .unblock, path: clone_path(&frame.paths[1]), open_options: OpenOptions{ write: true, create_new: true } })
		}
		if frame.stage == 5 {
			// A Windows file must be closed before ReplaceFileW.
			frame.file.clear()
			if platform(fs) == .windows {
				return await_io(fs, mut frame, 6, NativeRequest{ operation: .create_destination_new, execution: .unblock, path: request_path(&frame), open_options: OpenOptions{ write: true, create_new: true } })
			}
			return await_io(fs, mut frame, 7, NativeRequest{ operation: .persist_temp, execution: .unblock, path: request_path(&frame), handles: frame.temporary.clone() })
		}
		panic('invalid atomic-write continuation')
	}
	if frame.stage == 0 { return write_parent(fs, mut frame, parent_path(fs, &frame.request.path)) }
	if frame.stage == 1 {
		if !child_succeeded(mut frame) { return write_parent_error(fs, mut frame) }
		frame.incoming.clear()
		frame.stage = 2
	}
	if frame.stage == 2 {
		if frame.request.operation == .write {
			return await_io(fs, mut frame, 9, NativeRequest{ operation: .write_file, execution: .background, path: request_path(&frame), data: frame.request.data.clone() })
		}
		return await_io(fs, mut frame, 3, NativeRequest{
			operation:    .open_file
			path:         request_path(&frame)
			open_options: OpenOptions{ write: true, create: true, truncate: true }
			buffer_size:  if frame.request.byte_len < 10240 {
				frame.request.byte_len
			} else {
				10240
			}
		})
	}
	if frame.stage == 3 || frame.stage == 4 {
		if frame.chunk_index < frame.request.chunks.len {
			index := frame.chunk_index
			frame.chunk_index++
			return await_io(fs, mut frame, 4, NativeRequest{
				operation:   .write_all
				handles:     frame.file.clone()
				data:        frame.request.chunks[index].bytes()
				buffer_size: if frame.request.byte_len < 10240 {
					frame.request.byte_len
				} else {
					10240
				}
			})
		}
		return await_io(fs, mut frame, 5, NativeRequest{ operation: .flush, handles: frame.file.clone() })
	}
	panic('invalid write continuation')
}

fn write_parent(fs &Fs, mut frame Frame, parent PathChoice) StepKind {
	if parent.values.len == 1 {
		return await_child(mut frame, 1, FsRequest{ operation: .create_dir, path: clone_path(&parent.values[0]) })
	}
	frame.stage = 2
	return .again
}

fn write_parent_error(fs &Fs, mut frame Frame) StepKind {
	return write_parent_error_context(fs, mut frame, parent_path(fs, &frame.request.path))
}

fn write_parent_error_context(fs &Fs, mut frame Frame, parent PathChoice) StepKind {
	if frame.incoming[0].errors.len == 0 { return propagate_child(mut frame) }
	context := if parent.values.len == 1 {
		'Failed to create directory at ${debug_path(fs, &parent.values[0])}'
	} else {
		'Failed to create directory'
	}
	return fail(mut frame, contextual_error(&frame.incoming[0].errors[0], context))
}

fn atomic_parent(fs &Fs, mut frame Frame, parent PathChoice) StepKind {
	if parent.values.len == 1 {
		frame.paths = parent.values.clone()
		frame.stage = 1
		return .again
	}
	return await_io(fs, mut frame, 1, NativeRequest{ operation: .temp_root, execution: .unblock })
}

fn atomic_create_temp(fs &Fs, mut frame Frame) StepKind {
	return await_io(fs, mut frame, 3, NativeRequest{
		operation: if platform(fs) == .windows {
			.temp_dir
		} else {
			.temp_file
		}
		execution: .unblock
		path:      clone_path(&frame.paths[0])
	})
}

fn accept_write(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	if frame.request.operation == .atomic_write {
		if frame.stage == 6 {
			// The source ignores create_new's error: ReplaceFileW reports the final result.
			return await_io(fs, mut frame, 7, NativeRequest{ operation: .replace_file_windows, execution: .unblock, path: request_path(&frame), other: [clone_path(&frame.paths[1])], handles: frame.temporary.clone() })
		}
		if reply.status != .ready { return fail_native(mut frame, reply, '') }
		match frame.stage {
			1 {
				if reply.paths.len != 1 {
					return fail(mut frame, io_error(.other, 'temporary directory adapter omitted path'))
				}
				frame.paths = reply.paths.clone()
				return .again
			}
			3 {
				if reply.handles.len != 1 { return missing_handle(mut frame) }
				frame.temporary = reply.handles.clone()
				if platform(fs) == .windows {
					if reply.paths.len != 1 {
						return fail(mut frame, io_error(.other, 'temporary directory adapter omitted path'))
					}
					temp_name := path('temp_file')
					frame.paths << join_path(fs, &reply.paths[0], &temp_name)
					return .again
				}
				return await_io(fs, mut frame, 5, NativeRequest{ operation: .write_all, execution: .unblock, handles: frame.temporary.clone(), data: frame.request.text.bytes() })
			}
			4 {
				if reply.handles.len != 1 { return missing_handle(mut frame) }
				frame.file = reply.handles.clone()
				return await_io(fs, mut frame, 5, NativeRequest{ operation: .write_all, execution: .unblock, handles: frame.file.clone(), data: frame.request.text.bytes() })
			}
			5 { return .again }
			7 { return finish(mut frame, TaskOutput{}) }
			else { panic('invalid atomic-write reply') }
		}
	}
	if reply.status != .ready {
		return fail_native(mut frame, reply, if frame.stage == 3 {
			'Failed to create file at ${debug_path(fs, &frame.request.path)}'
		} else {
			''
		})
	}
	if frame.stage == 3 {
		if reply.handles.len != 1 { return missing_handle(mut frame) }
		frame.file = reply.handles.clone()
		return .again
	}
	if frame.stage == 4 { return .again }
	return finish(mut frame, TaskOutput{})
}
