// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub enum TaskKind {
	unit
	thread
	prompt
	terminal
	json
	model_list
	model
	config_options
	session_list
	receipt
}

pub struct Done {}

pub type TaskValue = Done
	| Entity
	| PromptResponse
	| SpawnInTerminal
	| JsonValue
	| AgentModelList
	| AgentModelInfo
	| SessionConfigOptions
	| AgentSessionListResponse

pub struct TaskResolution implements Owned, Drop {
pub mut:
	values []TaskValue
	errors []AgentError
mut:
	released bool
}

@[markused]
pub fn (mut resolution TaskResolution) drop() {
	if resolution.released { return }
	resolution.released = true
	for resolution.values.len > 0 {
		value := resolution.values.pop()
		drop_owned(value)
	}
	for resolution.errors.len > 0 {
		value := resolution.errors.pop()
		drop_owned(value)
	}
	unsafe {
		resolution.values.free()
		resolution.errors.free()
	}
}

pub fn (resolution &TaskResolution) succeeded() bool { return resolution.errors.len == 0 }

pub fn (resolution &'a TaskResolution) error_message['a]() ?&'a string {
	if resolution.errors.len == 0 || resolution.errors[0].frames.len == 0 { return none }
	return &resolution.errors[0].frames[0].message
}

pub struct TaskPoll implements Owned {
pub:
	ready []TaskResolution
}

// GPUI Task is an imported executor. This bridge owns its native task token,
// captures, completion, and cancellation callback; no background job is faked.
pub struct Task implements Owned, Drop {
pub:
	expected TaskKind
mut:
	resource  NativeResource
	poll_fn   fn (&NativeResource, TaskKind) !TaskPoll = missing_task_poll
	cancel_fn fn (&NativeResource)                     = ignore_task_cancel
	captures  []SharedHandle
	ready     []TaskResolution
	finished  bool
	taken     bool
	released  bool
}

fn missing_task_poll(resource &NativeResource, kind TaskKind) !TaskPoll {
	return error('Missing dependency: gpui::Task executor')
}

fn ignore_task_cancel(resource &NativeResource) {}

pub fn ready_error(kind TaskKind, message string) Task {
	return ready_resolution(kind, TaskResolution{ errors: [message_error(message)] })
}

pub fn ready_resolution(kind TaskKind, resolution TaskResolution) Task {
	return Task{ expected: kind, ready: [resolution], finished: true }
}

pub fn pending_task(kind TaskKind, resource NativeResource, captures []SharedHandle, poll fn (&NativeResource, TaskKind) !TaskPoll, cancel fn (&NativeResource)) Task {
	return Task{ expected: kind, resource: resource, captures: captures, poll_fn: poll, cancel_fn: cancel }
}

pub fn (mut task Task) poll() !bool {
	if task.released { return error('ACP task was released') }
	if task.finished { return true }
	mut result := task.poll_fn(&task.resource, task.expected)!
	if result.ready.len == 0 { return false }
	if result.ready.len != 1 { return error('ACP task executor returned multiple completions') }
	task.ready << result.ready.pop()
	task.finished = true
	return true
}

pub fn (mut task Task) take_result() !TaskResolution {
	if !task.finished { return error('ACP task is still pending') }
	if task.taken || task.ready.len != 1 { return error('ACP task completion already consumed') }
	task.taken = true
	return task.ready.pop()
}

@[markused]
pub fn (mut task Task) drop() {
	if task.released { return }
	task.released = true
	if !task.finished { task.cancel_fn(&task.resource) }
	task.resource.drop()
	for task.captures.len > 0 {
		mut value := task.captures.pop()
		value.drop()
	}
	for task.ready.len > 0 {
		mut value := task.ready.pop()
		value.drop()
	}
	unsafe {
		task.captures.free()
		task.ready.free()
	}
}

pub struct ReceiptSubmission implements Owned {
pub mut:
	task Task
}

pub struct ThreadContext {
pub:
	app            App
	thread_context voidptr = unsafe { nil }
}
