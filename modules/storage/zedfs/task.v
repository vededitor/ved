// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

enum StepKind {
	again
	pending
	child
	done
}

pub fn poll_task(mut task FsTask) PollStatus {
	if task.result.len > 0 { return task.result[0].status }
	if task.frames.len == 0 { return .ready }
	for _ in 0 .. 1024 {
		mut frame := task.frames.pop()
		action := step_frame(&task.fs, mut frame)
		match action {
			.pending {
				task.frames << frame
				return .pending
			}
			.again { task.frames << frame }
			.child {
				request := frame.child.pop()
				task.frames << frame
				task.frames << Frame{ request: request }
			}
			.done {
				output := frame.done.pop()
				drop_owned(frame)
				if task.frames.len == 0 {
					task.result << output
					return task.result[0].status
				}
				task.frames[task.frames.len - 1].incoming << output
			}
		}
	}
	return .pending
}

pub fn take_task_output(mut task FsTask) !TaskOutput {
	if task.result.len == 0 { return error('filesystem task is pending or already consumed') }
	return task.result.pop()
}

fn finish(mut frame Frame, output TaskOutput) StepKind {
	frame.done << output
	return .done
}

fn fail(mut frame Frame, error FsError) StepKind { return finish(mut frame, failed(error)) }

fn fail_native(mut frame Frame, reply &NativeReply, context string) StepKind {
	if context.len > 0 {
		native_error := reply_error(reply)
		return fail(mut frame, contextual_error(&native_error, context))
	}
	return fail(mut frame, reply_error(reply))
}

fn await_io(fs &Fs, mut frame Frame, stage int, request NativeRequest) StepKind {
	frame.stage = stage
	frame.io << start_native(&fs.core.get().host, &fs.core.get().executor, request)
	return .again
}

fn await_child(mut frame Frame, stage int, request FsRequest) StepKind {
	frame.stage = stage
	frame.child << request
	return .child
}

fn child_succeeded(mut frame Frame) bool {
	return frame.incoming.len == 1 && frame.incoming[0].status == .ready
}

fn propagate_child(mut frame Frame) StepKind { return finish(mut frame, frame.incoming.pop()) }

fn request_path(frame &Frame) Path { return clone_path(&frame.request.path) }

fn target_path(frame &Frame) Path {
	assert frame.request.target.len == 1
	return clone_path(&frame.request.target[0])
}

fn step_frame(fs &Fs, mut frame Frame) StepKind {
	if frame.io.len == 1 { return accept_io(fs, mut frame, poll_native(mut frame.io[0])) }
	return advance_frame(fs, mut frame)
}

fn accept_io(fs &Fs, mut frame Frame, reply NativeReply) StepKind {
	if reply.status == .pending {
		if frame.request.operation == .git_command && frame.timeout.len == 1 {
			return accept_git_timeout(fs, mut frame, poll_native(mut frame.timeout[0]))
		}
		return .pending
	}
	frame.io.clear()
	return accept_ready_io(fs, mut frame, &reply)
}

fn accept_git_timeout(fs &Fs, mut frame Frame, reply NativeReply) StepKind {
	if reply.status == .pending { return .pending }
	frame.timeout.clear()
	frame.io.clear()
	message := 'git command in ${debug_path(fs, &frame.request.path)} timed out'
	log_fs(fs, 'warn', message.clone())
	return fail(mut frame, io_error(.timeout, message))
}
