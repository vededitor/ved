// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

fn advance_recursive(fs &Fs, mut frame Frame) StepKind {
	if frame.request.operation == .copy_recursive { return advance_copy_recursive(fs, mut frame) }
	if frame.request.operation == .read_dir_items {
		if frame.stage == 0 {
			return await_child(mut frame, 1, FsRequest{ operation: .read_recursive, path: request_path(&frame) })
		}
		return propagate_child(mut frame)
	}
	return read_recursive(fs, mut frame)
}

fn read_recursive(fs &Fs, mut frame Frame) StepKind {
	match frame.stage {
		0 {
			return await_child(mut frame, 1, FsRequest{ operation: .metadata, path: request_path(&frame) })
		}
		1 {
			if !child_succeeded(mut frame) { return propagate_child(mut frame) }
			if frame.incoming[0].metadata.len == 0 {
				return fail(mut frame, io_error(.not_found, 'path does not exist: ${debug_path(fs, &frame.request.path)}'))
			}
			directory := frame.incoming[0].metadata[0].is_dir
			frame.items << PathItem{ path: request_path(&frame), is_dir: directory }
			frame.incoming.clear()
			if !directory { return finish(mut frame, TaskOutput{ items: frame.items.clone() }) }
			return await_child(mut frame, 2, FsRequest{ operation: .read_dir, path: request_path(&frame) })
		}
		2 {
			if !child_succeeded(mut frame) { return propagate_child(mut frame) }
			if frame.incoming[0].directories.len != 1 { return missing_handle(mut frame) }
			frame.file = [clone_handle(&frame.incoming[0].directories[0].owner)]
			frame.incoming.clear()
			return next_recursive_entry(mut frame)
		}
		3 {
			if !child_succeeded(mut frame) {
				frame.incoming.clear()
				return next_recursive_entry(mut frame)
			}
			if frame.incoming[0].done {
				return finish(mut frame, TaskOutput{ items: frame.items.clone() })
			}
			if frame.incoming[0].paths.len != 1 {
				return fail(mut frame, io_error(.other, 'directory iterator omitted path'))
			}
			next := clone_path(&frame.incoming[0].paths[0])
			frame.incoming.clear()
			return await_child(mut frame, 4, FsRequest{ operation: .read_recursive, path: next })
		}
		4 {
			if !child_succeeded(mut frame) { return propagate_child(mut frame) }
			frame.items << frame.incoming[0].items
			frame.incoming.clear()
			return next_recursive_entry(mut frame)
		}
		else { panic('invalid recursive read continuation') }
	}
}

fn next_recursive_entry(mut frame Frame) StepKind {
	return await_child(mut frame, 3, FsRequest{ operation: .directory_next, path: request_path(&frame), input: frame.file.clone() })
}

fn advance_copy_recursive(fs &Fs, mut frame Frame) StepKind {
	match frame.stage {
		0 {
			return await_child(mut frame, 1, FsRequest{ operation: .read_dir_items, path: request_path(&frame) })
		}
		1 {
			if frame.incoming.len == 1 {
				if !child_succeeded(mut frame) { return propagate_child(mut frame) }
				frame.items = frame.incoming[0].items.clone()
				frame.incoming.clear()
			}
			if frame.index >= frame.items.len { return finish(mut frame, TaskOutput{}) }
			return copy_relative(fs, mut frame, strip_path_prefix(fs, &frame.items[frame.index].path, &frame.request.path))
		}
		2 {
			if child_succeeded(mut frame) && frame.incoming[0].metadata.len > 0 {
				if !frame.request.copy.ignore_if_exists {
					return fail(mut frame, io_error(.already_exists, '${debug_path(fs, &frame.paths[0])} already exists'))
				}
				frame.incoming.clear()
				frame.index++
				frame.stage = 1
				return .again
			}
			frame.incoming.clear()
			return remove_copy_directory(mut frame)
		}
		3 {
			// Removing an existing directory is best effort, even when it returns an error.
			frame.incoming.clear()
			return await_child(mut frame, 4, FsRequest{ operation: .create_dir, path: clone_path(&frame.paths[0]) })
		}
		4 {
			if !child_succeeded(mut frame) { return propagate_child(mut frame) }
			frame.incoming.clear()
			frame.index++
			frame.stage = 1
			return .again
		}
		else { panic('invalid recursive-copy continuation') }
	}
}

fn copy_relative(fs &Fs, mut frame Frame, relative PathChoice) StepKind {
	if relative.values.len == 0 {
		frame.index++
		return .again
	}
	frame.paths = [if path_is_empty(fs, &relative.values[0]) {
		target_path(&frame)
	} else {
		join_path(fs, &frame.request.target[0], &relative.values[0])
	}]
	if frame.items[frame.index].is_dir {
		if !frame.request.copy.overwrite {
			return await_child(mut frame, 2, FsRequest{ operation: .metadata, path: clone_path(&frame.paths[0]) })
		}
		return remove_copy_directory(mut frame)
	}
	return await_child(mut frame, 4, FsRequest{ operation: .copy_file, path: clone_path(&frame.items[frame.index].path), target: frame.paths.clone(), copy: frame.request.copy })
}

fn remove_copy_directory(mut frame Frame) StepKind {
	return await_child(mut frame, 3, FsRequest{ operation: .remove_dir, path: clone_path(&frame.paths[0]), remove: RemoveOptions{ recursive: true, ignore_if_not_exists: true } })
}
