// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

fn advance_case(fs &Fs, mut frame Frame) StepKind {
	if frame.stage == 0 {
		cached := fs.core.get().case_sensitive.load()
		if cached != 0 { return finish(mut frame, TaskOutput{ boolean: cached == 1 }) }
		return await_io(fs, mut frame, 1, NativeRequest{ operation: .temp_dir, execution: .background })
	}
	if frame.stage == 2 {
		if !child_succeeded(mut frame) {
			if frame.incoming[0].errors.len > 0 { frame.errors = frame.incoming[0].errors.clone() }
			frame.incoming.clear()
			return finish_case(fs, mut frame)
		}
		frame.incoming.clear()
		name := path('CASE_SENSITIVITY_TEST.TMP')
		return await_child(mut frame, 3, FsRequest{ operation: .create_file, path: join_path(fs, &frame.paths[0], &name) })
	}
	if frame.stage == 3 {
		frame.boolean = child_succeeded(mut frame)
		if !frame.boolean && frame.incoming[0].errors.len > 0 && frame.incoming[0].errors[0].kind != .already_exists {
			frame.errors = frame.incoming[0].errors.clone()
		}
		frame.incoming.clear()
		return await_io(fs, mut frame, 4, NativeRequest{ operation: .close_temp_dir, handles: frame.temporary.clone() })
	}
	panic('invalid case-sensitivity continuation')
}

fn accept_case(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	if reply.status != .ready {
		frame.errors = [reply_error(reply)]
		return finish_case(fs, mut frame)
	}
	if frame.stage == 1 {
		if reply.handles.len != 1 || reply.paths.len != 1 {
			frame.errors = [io_error(.other, 'temporary directory adapter omitted owner or path')]
			return finish_case(fs, mut frame)
		}
		frame.temporary = reply.handles.clone()
		frame.paths = reply.paths.clone()
		name := path('case_sensitivity_test.tmp')
		return await_child(mut frame, 2, FsRequest{ operation: .create_file, path: join_path(fs, &frame.paths[0], &name) })
	}
	return finish_case(fs, mut frame)
}

fn finish_case(fs &Fs, mut frame Frame) StepKind {
	mut sensitive := frame.boolean
	if frame.errors.len > 0 {
		log_fs(fs, 'error', 'Failed to determine whether filesystem is case sensitive (falling back to true) due to error: ${frame.errors[0].message}')
		sensitive = true
	}
	fs.core.get().case_sensitive.store(if sensitive { u8(1) } else { u8(2) })
	return finish(mut frame, TaskOutput{ boolean: sensitive })
}
