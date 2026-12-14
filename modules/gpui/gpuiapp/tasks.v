// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc
import modules.gpui.gpuiplatform

pub enum TaskStatus {
	pending
	complete
	failed
	cancelled
}

pub struct UnitReply {}

pub struct BooleanReply {
pub:
	value bool
}

pub struct ClipboardReply implements IClone {
pub:
	items []gpuiplatform.ClipboardItem
}

pub struct CredentialsReply implements IClone {
pub:
	values []Credentials
}

pub struct Credentials implements IClone {
pub:
	username string
	password []u8
}

pub struct CaptureSource implements IClone {
pub:
	owner    Resource
	metadata gpuiplatform.SourceMetadata
}

pub struct CaptureReply implements IClone {
pub:
	sources []CaptureSource
}

pub struct PathsReply implements IClone {
pub:
	paths     []string
	cancelled bool
}

pub struct PathReply implements IClone {
pub:
	path []string
}

pub struct JumpListReply implements IClone {
pub:
	rejected_entries [][]string
}

pub struct ActivityReply implements IClone {
pub:
	guard Resource
}

pub struct AsyncReply {
pub:
	value []Value
}

pub type TaskPayload = UnitReply
	| BooleanReply
	| ClipboardReply
	| CredentialsReply
	| CaptureReply
	| PathsReply
	| PathReply
	| JumpListReply
	| ActivityReply

struct CompletionState {
mut:
	status        TaskStatus
	taken         bool
	payload       []TaskPayload
	async_output  []Value
	error_message string
}

struct CompletionCore implements Owned, Drop {
	state shared CompletionState
}

pub struct TaskCompletion implements Owned, IClone, Drop {
	core arc.Arc[CompletionCore]
}

fn new_completion() TaskCompletion {
	return TaskCompletion{ core: arc.new(CompletionCore{ state: CompletionState{} }) }
}

pub fn (completion &TaskCompletion) clone() TaskCompletion { return clone_completion(completion) }

fn clone_completion(completion &TaskCompletion) TaskCompletion {
	return TaskCompletion{ core: completion.core.clone() }
}

@[markused]
pub fn (mut completion TaskCompletion) drop() { completion.core.drop() }

@[markused]
fn (mut core CompletionCore) drop() {
	lock core.state {
		core.state.payload.clear()
		core.state.async_output.clear()
	}
}

pub fn (task &Task) status() TaskStatus {
	if task.error_message.len > 0 { return .failed }
	if task.ready { return .complete }
	if task.completion.len == 0 { return .pending }
	core := task.completion[0].core.get()
	rlock core.state {
		return core.state.status
	}
}

pub fn (task &Task) poll() TaskStatus { return task.status() }

pub fn (mut task Task) take_result() ![]TaskPayload {
	if task.error_message.len > 0 { return error(task.error_message) }
	if task.ready {
		if task.payload.len == 0 { return error('task result has already been taken') }
		return [task.payload.pop()]
	}
	if task.completion.len == 0 { return []TaskPayload{} }
	core := task.completion[0].core.get()
	lock core.state {
		if core.state.status == .failed { return error(core.state.error_message) }
		if core.state.status == .cancelled { return error('task cancelled') }
		if core.state.status == .pending { return []TaskPayload{} }
		if core.state.taken { return error('task result has already been taken') }
		core.state.taken = true
		mut result := []TaskPayload{}
		for core.state.payload.len > 0 { result << core.state.payload.pop_left() }
		return result
	}
}

pub fn (mut task Task) clipboard_result() ![]ClipboardReply {
	payloads := task.take_result()!
	if payloads.len == 0 { return []ClipboardReply{} }
	if payloads[0] is ClipboardReply { return [payloads[0] as ClipboardReply] }
	return error('native task returned an invalid clipboard payload')
}

pub fn (mut task Task) credentials_result() ![]CredentialsReply {
	payloads := task.take_result()!
	if payloads.len == 0 { return []CredentialsReply{} }
	if payloads[0] is CredentialsReply { return [payloads[0] as CredentialsReply] }
	return error('native task returned an invalid credentials payload')
}

pub fn (mut task Task) captures_result() ![]CaptureReply {
	payloads := task.take_result()!
	if payloads.len == 0 { return []CaptureReply{} }
	if payloads[0] is CaptureReply { return [payloads[0] as CaptureReply] }
	return error('native task returned an invalid capture payload')
}

pub fn (mut task Task) paths_result() ![]PathsReply {
	payloads := task.take_result()!
	if payloads.len == 0 { return []PathsReply{} }
	if payloads[0] is PathsReply { return [payloads[0] as PathsReply] }
	return error('native task returned an invalid paths payload')
}

pub fn (mut task Task) boolean_result() ![]bool {
	payloads := task.take_result()!
	if payloads.len == 0 { return []bool{} }
	if payloads[0] is BooleanReply { return [(payloads[0] as BooleanReply).value] }
	return error('native task returned an invalid boolean payload')
}

pub fn (mut task Task) detach() { task.detached = true }

@[markused]
pub fn (mut task Task) drop() {
	mut retire := false
	if task.completion.len > 0 {
		core := task.completion[0].core.get()
		lock core.state {
			if task.cancel_on_drop && !task.detached && core.state.status == .pending {
				core.state.status = .cancelled
				retire = true
			}
			if core.state.status != .pending {
				core.state.payload.clear()
				core.state.async_output.clear()
				retire = true
			}
		}
	}
	if retire {
		for index in 0 .. task.capture_owners.len { task.capture_owners[index].cancel() }
	}
	if retire && task.registry.len > 0 {
		if owner := task.registry[0].upgrade() {
			mut retained := owner
			retire_task(retained.get(), task.id)
			retained.drop()
		}
	}
	task.completion.clear()
	task.payload.clear()
	task.registry.clear()
	task.capture_owners.clear()
}

fn (host &PlatformHost) completion_for(task_id u64) !TaskCompletion {
	core := host.core.get()
	rlock core.state {
		if task_id !in core.state.completions { return error('unknown native task') }
		return core.state.completions[task_id].clone()
	}
}

pub fn (host &PlatformHost) resolve(task_id u64, value TaskPayload) ! {
	owner := host.completion_for(task_id)!
	completion := owner.core.get()
	lock completion.state {
		if completion.state.status != .pending { return error('task is no longer pending') }
		completion.state.payload = [value]
		completion.state.status = .complete
	}
	retire_task(host.core.get(), task_id)
}

pub fn (host &PlatformHost) fail(task_id u64, message string) ! {
	owner := host.completion_for(task_id)!
	completion := owner.core.get()
	lock completion.state {
		if completion.state.status != .pending { return error('task is no longer pending') }
		completion.state.error_message = message
		completion.state.status = .failed
	}
	retire_task(host.core.get(), task_id)
}

// A generic future result is moved out once, retaining its actual Value type.
pub fn (mut task Task) take_async_result() ![]Value {
	if task.completion.len == 0 { return error('task has no async completion') }
	core := task.completion[0].core.get()
	lock core.state {
		if core.state.status == .pending { return []Value{} }
		if core.state.status == .failed { return error(core.state.error_message) }
		if core.state.status == .cancelled { return error('task cancelled') }
		if core.state.taken || core.state.async_output.len == 0 {
			return error('async result has already been taken')
		}
		core.state.taken = true
		return [core.state.async_output.pop()]
	}
}
