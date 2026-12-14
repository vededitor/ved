// SPDX-License-Identifier: GPL-3.0-or-later
module editsession

import sync.arc
import modules.project.lsplogstore as native

pub struct NewSessionTask implements Owned {
	context      arc.Arc[EditSessionContext] @[required]
	event_stream native.Entity               @[required]
	input_path   string
	mode         Mode
	tool_name    string
mut:
	stage          int
	global         []GlobalPathTask
	clean          []EnsureCleanTask
	request        []native.Entity
	abs_path       string
	project_path   []ProjectPath
	buffer         []native.Entity
	diff_entity    []native.Entity
	finalize_guard []native.Entity
	changed        bool
	result         []EditSession
	done           bool
	failure        string
}

pub fn new_session(path string, mode Mode, tool_name string, context arc.Arc[EditSessionContext], event_stream native.Entity) NewSessionTask {
	return NewSessionTask{ input_path: path, mode: mode, tool_name: tool_name, context: context, event_stream: event_stream }
}

pub fn (mut task NewSessionTask) cancel() {
	task.request = []native.Entity{}
	task.global = []GlobalPathTask{}
	task.clean = []EnsureCleanTask{}
	task.finalize_guard = []native.Entity{}
	task.diff_entity = []native.Entity{}
	task.buffer = []native.Entity{}
	task.done = true
}

pub fn (mut task NewSessionTask) poll(mut host Host) !PollState {
	return task.poll_inner(mut host) or {
		task.failure = err.msg()
		task.cancel()
		return err
	}
}

fn (mut task NewSessionTask) poll_inner(mut host Host) !PollState {
	if task.done {
		if task.failure != '' { return error(task.failure) }
		return .ready
	}
	context := task.context.get()
	for {
		match task.stage {
			0 {
				task.global = [resolve_global_skill_path_for_edit_session(task.mode, task.input_path.clone(), task.context.clone())]
				task.stage = 1
			}
			1 {
				state := task.global[0].poll(mut host)!
				if state == .pending { return .pending }
				global_path := take_global_path(task.global.pop())!
				if global_path.len > 0 {
					task.abs_path = global_path[0].clone()
				} else {
					project_path := resolve_path(task.mode, &task.input_path, &context.project, mut host)!
					task.abs_path = host.absolute_path(&context.project, &project_path) or { return error("Worktree at '${task.input_path}' does not exist") }
					task.project_path = [project_path]
				}
				host.update_location(&task.event_stream, &task.abs_path, none)
				task.request = [context.authorize(&task.tool_name, &task.input_path, &task.event_stream, mut host)]
				task.stage = 2
			}
			2 {
				response := host.poll(&task.request[0])!
				if response.state == .pending { return .pending }
				require_unit(response)!
				task.request = []native.Entity{}
				task.request = [host.begin(OpenBufferRequest{ project: context.project.clone(), abs_path: task.abs_path.clone(), project_path: task.project_path.clone() })]
				task.stage = 3
			}
			3 {
				response := host.poll(&task.request[0])!
				if response.state == .pending { return .pending }
				task.buffer = [take_buffer(response)!]
				task.request = []native.Entity{}
				task.clean = [ensure_buffer_saved(task.buffer[0].clone(), task.abs_path.clone(), task.mode, task.context.clone(), task.event_stream.clone())]
				task.stage = 4
			}
			4 {
				state := task.clean[0].poll(mut host)!
				if state == .pending { return .pending }
				task.changed = take_changed(task.clean.pop())!
				task.diff_entity = [host.new_diff(&task.buffer[0])]
				host.update_diff(&task.event_stream, task.diff_entity[0].clone())
				task.finalize_guard = [host.finalize_diff_on_drop(task.diff_entity[0].downgrade())]
				host.log_buffer(&context.action_log, &task.buffer[0], if task.mode == .write {
					BufferLogKind.created
				} else {
					BufferLogKind.read
				})
				snapshot := host.buffer_snapshot(&task.buffer[0])
				task.request = [host.begin(SnapshotTextRequest{ snapshot: snapshot })]
				task.stage = 5
			}
			5 {
				response := host.poll(&task.request[0])!
				if response.state == .pending { return .pending }
				old_text := arc.new(take_text(response)!)
				task.result << EditSession{ abs_path: task.abs_path.clone(), input_path: task.input_path.clone(), buffer: task.buffer.pop(), old_text: old_text, diff: task.diff_entity.pop(), context: task.context.clone(), pipeline: new_pipeline(task.mode, task.changed), finalize_diff_guard: task.finalize_guard.pop() }
				task.cancel()
				return .ready
			}
			else { return error('invalid session initialization state') }
		}
	}
	return .pending
}

// Taking a result consumes the owning future, releasing its temporary captures.
pub fn take_session(task NewSessionTask) !EditSession {
	mut value := task
	if value.failure != '' { return error(value.failure) }
	if !value.done || value.result.len != 1 { return error('edit session is not ready') }
	return value.result.pop()
}

pub struct DiffTask implements Owned {
	context  arc.Arc[EditSessionContext] @[required]
	buffer   native.Entity               @[required]
	old_text arc.Arc[string]             @[required]
mut:
	request []native.Entity
	result  []DiffValue
	done    bool
}

pub fn (session &EditSession) compute_new_text_and_diff() DiffTask {
	return DiffTask{ context: session.context.clone(), buffer: session.buffer.clone(), old_text: session.old_text.clone() }
}

pub fn (mut task DiffTask) poll(mut host Host) !PollState {
	if task.done { return .ready }
	if task.request.len == 0 {
		task.request = [host.begin(ComputeDiffRequest{ snapshot: host.buffer_snapshot(&task.buffer), old_text: task.old_text.clone() })]
	}
	response := host.poll(&task.request[0])!
	if response.state == .pending { return .pending }
	task.result = [take_diff(response)!]
	task.request = []native.Entity{}
	task.done = true
	return .ready
}

pub fn take_text_and_diff(task DiffTask) !DiffValue {
	mut value := task
	if !value.done || value.result.len != 1 { return error('buffer diff is not ready') }
	return value.result.pop()
}

pub struct RunSessionTask implements Owned {
	event_stream  native.Entity @[required]
	error_message string
	failed        bool
mut:
	sessions  []EditSession
	save      []SaveTask
	diff_task []DiffTask
	stage     int
	done      bool
	output    []SessionOutput
}

pub fn run_session(result SessionResult, event_stream native.Entity) RunSessionTask {
	mut owned := result
	return drain_session_result(mut owned, event_stream)
}

fn drain_session_result(mut result SessionResult, event_stream native.Entity) RunSessionTask {
	match mut result {
		SessionCompleted {
			assert result.session.len == 1
			return RunSessionTask{ event_stream: event_stream, sessions: [result.session.pop()] }
		}
		SessionFailed {
			assert result.session.len <= 1
			return RunSessionTask{
				event_stream:  event_stream
				sessions:      if result.session.len == 0 {
					[]EditSession{}
				} else {
					[result.session.pop()]
				}
				error_message: result.error_message.clone()
				failed:        true
			}
		}
	}
}

pub fn (mut task RunSessionTask) poll(mut host Host) !PollState {
	if task.done { return .ready }
	if task.sessions.len == 0 {
		if !task.failed { return error('completed run has no edit session') }
		host.update_content(&task.event_stream, [task.error_message.clone()])
		task.output = [error_output(task.error_message.clone())]
		task.done = true
		return .ready
	}
	if task.stage == 0 {
		task.save = [save_after_edit(task.sessions[0].context.clone(), task.sessions[0].buffer.clone())]
		task.stage = 1
	}
	if task.stage == 1 {
		if task.save[0].poll(mut host) == .pending { return .pending }
		task.save = []SaveTask{}
		task.diff_task = [task.sessions[0].compute_new_text_and_diff()]
		task.stage = 2
	}
	state := task.diff_task[0].poll(mut host)!
	if state == .pending { return .pending }
	result := take_text_and_diff(task.diff_task.pop())!
	if task.failed {
		if result.diff == '' {
			host.update_content(&task.event_stream, [task.error_message.clone()])
		}
		task.output = [SessionOutput{ kind: .error, error_message: task.error_message.clone(), input_path: [task.sessions[0].input_path.clone()], diff: result.diff.clone() }]
	} else {
		task.output = [SessionOutput{ kind: .success, input_path: [task.sessions[0].input_path.clone()], old_text: [task.sessions[0].old_text.clone()], new_text: result.new_text.clone(), diff: result.diff.clone() }]
	}
	task.sessions = []EditSession{}
	task.done = true
	return .ready
}

pub fn take_output(task RunSessionTask) !SessionOutput {
	mut value := task
	if !value.done || value.output.len != 1 { return error('edit run has not completed') }
	return value.output.pop()
}
