// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

fn advance_git(fs &Fs, mut frame Frame) StepKind {
	operation := frame.request.operation
	if operation == .git_init {
		return await_io(fs, mut frame, 1, NativeRequest{
			operation: .command_output
			command:   [CommandSpec{
				program: path('git')
				cwd:     request_path(&frame)
				args:    [
					'config',
					'--global',
					'--get',
					'init.defaultBranch',
				]
			}]
		})
	}
	if operation == .git_clone {
		if frame.stage == 0 {
			core := fs.core.get()
			frame.tracker << new_job_tracker(JobInfo{ id: core.next_job_id.add(u64(1)), start_ns: core.host.now_ns(&core.host.owner), message: 'Cloning ${frame.request.text}' }, core.subscribers.clone())
			return await_io(fs, mut frame, 1, NativeRequest{
				operation: .process_spawn
				command:   [CommandSpec{
					program:      path('git')
					cwd:          request_path(&frame)
					args:         [
						'clone',
						'--progress',
						frame.request.text.clone(),
					]
					stdout_null:  true
					stderr_piped: true
					kill_on_drop: true
				}]
			})
		}
		return await_io(fs, mut frame, 2, NativeRequest{ operation: .process_stderr_read, handles: frame.temporary.clone(), buffer_size: 8192 })
	}
	if operation == .git_config {
		mut args := ['config']
		args << frame.request.args
		return await_io(fs, mut frame, 1, NativeRequest{ operation: .command_output, command: [CommandSpec{ program: path('git'), cwd: request_path(&frame), args: args }] })
	}
	command := CommandSpec{ program: target_path(&frame), cwd: request_path(&frame), args: frame.request.args.clone(), kill_on_drop: true, untrusted: true }
	action := await_io(fs, mut frame, 1, NativeRequest{ operation: .command_output, command: [command], handles: [clone_handle(&fs.core.get().executor)] })
	frame.timeout << start_native(&fs.core.get().host, &fs.core.get().executor, NativeRequest{ operation: .timer, millis: 5000 })
	return action
}

fn accept_git(fs &Fs, mut frame Frame, reply &NativeReply) StepKind {
	operation := frame.request.operation
	if operation == .git_init {
		if frame.stage == 1 {
			// Both exit statuses are deliberately ignored by upstream.
			if reply.status == .ready && reply.output.len == 1 && reply.output[0].stdout.len > 0 {
				branch := strict_utf8(&reply.output[0].stdout) or { return fail(mut frame, io_error(.utf8, err.msg())) }
				return git_init_branch(fs, mut frame, branch)
			}
			return git_init_branch(fs, mut frame, frame.request.text.clone())
		}
		if reply.status != .ready { return fail_native(mut frame, reply, '') }
		return finish(mut frame, TaskOutput{})
	}
	if reply.status != .ready { return fail_native(mut frame, reply, '') }
	if operation == .git_clone {
		match frame.stage {
			1 {
				if reply.handles.len < 1 { return missing_handle(mut frame) }
				frame.file = [clone_handle(&reply.handles[0])]
				if reply.handles.len < 2 {
					return fail(mut frame, io_error(.other, 'failed to read git clone progress'))
				}
				frame.temporary = [clone_handle(&reply.handles[1])]
				return .again
			}
			2 {
				frame.byte_buffer << reply.data
				progress_push(mut frame, &reply.data)
				if reply.done {
					progress_flush(mut frame)
					return await_io(fs, mut frame, 3, NativeRequest{ operation: .process_status, handles: frame.file.clone() })
				}
				return .again
			}
			3 {
				if !reply.boolean {
					return fail(mut frame, io_error(.other, 'git clone failed: ${git_failure_message(&frame.byte_buffer)}'))
				}
				return finish(mut frame, TaskOutput{})
			}
			else { panic('invalid git-clone continuation') }
		}
	}
	if reply.output.len != 1 {
		return fail(mut frame, io_error(.other, 'command adapter omitted output'))
	}
	if !reply.output[0].success {
		message := strict_utf8(&reply.output[0].stderr) or { return fail(mut frame, io_error(.utf8, err.msg())) }
		return fail(mut frame, io_error(.other, message))
	}
	text := strict_utf8(&reply.output[0].stdout) or { return fail(mut frame, io_error(.utf8, err.msg())) }
	return finish(mut frame, TaskOutput{ text: text })
}

fn git_init_branch(fs &Fs, mut frame Frame, branch string) StepKind {
	return await_io(fs, mut frame, 2, NativeRequest{
		operation: .command_output
		command:   [CommandSpec{
			program: path('git')
			cwd:     request_path(&frame)
			args:    [
				'init',
				'-b',
				rust_trim(&branch),
			]
		}]
	})
}
