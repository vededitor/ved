// SPDX-License-Identifier: GPL-3.0-or-later
module editsession

import sync.arc
import modules.project.lsplogstore as native

pub struct DirtyTask implements Owned {
	context      arc.Arc[EditSessionContext] @[required]
	buffer       native.Entity               @[required]
	event_stream native.Entity               @[required]
	mode         Mode
	signal       CleanSignal @[required]
mut:
	stage         int
	request       []native.Entity
	subscriptions []native.Entity
	decision      DirtyDecision
	done          bool
	failure       string
}

pub fn resolve_dirty_buffer(buffer native.Entity, mode Mode, context arc.Arc[EditSessionContext], event_stream native.Entity) DirtyTask {
	return DirtyTask{ buffer: buffer, mode: mode, context: context, event_stream: event_stream, signal: new_clean_signal() }
}

pub fn (mut task DirtyTask) cancel() {
	task.request = []native.Entity{}
	task.subscriptions = []native.Entity{}
	task.done = true
}

pub fn (mut task DirtyTask) poll(mut host Host) !PollState {
	return task.poll_inner(mut host) or {
		task.failure = err.msg()
		task.cancel()
		return err
	}
}

fn (mut task DirtyTask) poll_inner(mut host Host) !PollState {
	if task.done {
		if task.failure != '' { return error(task.failure) }
		return .ready
	}
	context := task.context.get()
	if task.stage == 0 {
		task.subscriptions = [host.subscribe_clean(&task.buffer, new_clean_sender(task.signal.clone()))]
		task.request = [host.begin(DirtyPromptRequest{ event_stream: task.event_stream.clone(), mode: task.mode })]
		task.stage = 1
	}
	if task.stage == 1 {
		// The manual-resolution branch has the same priority as select_biased!.
		if task.signal.resolved() {
			host.resolve_authorization(&task.event_stream, PermissionOutcome{
				id:         if task.mode == .edit {
					'save'
				} else {
					'keep'
				}
				allow_once: task.mode == .edit
			})
			task.cancel()
			if task.mode == .write {
				return error("The user saved their unsaved changes while the prompt was visible; the file overwrite was cancelled to preserve them. Ask the user how they'd like to proceed before retrying.")
			}
			return .ready
		}
		response := host.poll(&task.request[0])!
		if response.state == .pending { return .pending }
		task.decision = take_decision(response)!
		task.request = []native.Entity{}
		match task.decision {
			.save {
				task.request = [host.begin(SaveBufferRequest{ project: context.project.clone(), buffer: task.buffer.clone() })]
			}
			.discard {
				task.request = [host.begin(ReloadBufferRequest{ project: context.project.clone(), buffer: task.buffer.clone() })]
			}
			.keep {
				message := "The user chose to keep their unsaved changes; the file overwrite was cancelled. Ask the user how they'd like to proceed before retrying."
				host.update_content(&task.event_stream, [message.clone()])
				return error(message)
			}
		}
		task.stage = 2
	}
	response := host.poll(&task.request[0]) or {
		return error(if task.decision == .save {
			'Failed to save buffer: ${err.msg()}'
		} else {
			'Failed to discard unsaved changes: ${err.msg()}'
		})
	}
	if response.state == .pending { return .pending }
	require_unit(response)!
	task.cancel()
	return .ready
}

pub struct EnsureCleanTask implements Owned {
	context      arc.Arc[EditSessionContext] @[required]
	buffer       native.Entity               @[required]
	event_stream native.Entity               @[required]
	abs_path     string
	mode         Mode
mut:
	stage   int
	dirty   []DirtyTask
	changed bool
	done    bool
}

pub fn ensure_buffer_saved(buffer native.Entity, abs_path string, mode Mode, context arc.Arc[EditSessionContext], event_stream native.Entity) EnsureCleanTask {
	return EnsureCleanTask{ buffer: buffer, abs_path: abs_path, mode: mode, context: context, event_stream: event_stream }
}

pub fn (mut task EnsureCleanTask) poll(mut host Host) !PollState {
	if task.done { return .ready }
	if task.stage == 0 {
		last := host.last_read_mtime(&task.context.get().action_log, &task.abs_path)
		current := host.buffer_state(&task.buffer)
		if last_time := last {
			if current_time := current.mtime { task.changed = last_time != current_time }
		}
		if current.dirty {
			task.dirty = [resolve_dirty_buffer(task.buffer.clone(), task.mode, task.context.clone(), task.event_stream.clone())]
		}
		task.stage = 1
	}
	if task.dirty.len > 0 {
		state := task.dirty[0].poll(mut host)!
		if state == .pending { return .pending }
		task.dirty = []DirtyTask{}
	}
	task.done = true
	return .ready
}

pub fn take_changed(task EnsureCleanTask) !bool {
	if !task.done { return error('buffer cleanliness request is pending') }
	return task.changed
}

pub struct SaveTask implements Owned {
	context arc.Arc[EditSessionContext] @[required]
	buffer  native.Entity               @[required]
mut:
	stage   int
	request []native.Entity
	done    bool
}

pub fn save_after_edit(context arc.Arc[EditSessionContext], buffer native.Entity) SaveTask {
	return SaveTask{ context: context, buffer: buffer }
}

pub fn (mut task SaveTask) poll(mut host Host) PollState {
	if task.done { return .ready }
	context := task.context.get()
	for {
		if task.stage == 0 {
			if host.format_on_save(&task.buffer) {
				task.request = [host.begin(FormatBufferRequest{ project: context.project.clone(), buffer: task.buffer.clone() })]
				task.stage = 1
			} else {
				task.stage = 2
			}
		}
		if task.stage == 1 || task.stage == 3 {
			mut ready := true
			response := host.poll(&task.request[0]) or {
				host.log_error(err.msg())
				NativePoll{ state: .ready }
			}
			if response.state == .pending {
				ready = false
			} else {
				require_unit(response) or { host.log_error(err.msg()) }
			}
			if !ready { return .pending }
			task.request = []native.Entity{}
			if task.stage == 3 {
				host.log_buffer(&context.action_log, &task.buffer, .edited)
				task.done = true
				return .ready
			}
			task.stage = 2
		}
		if task.stage == 2 {
			task.request = [host.begin(SaveBufferRequest{ project: context.project.clone(), buffer: task.buffer.clone() })]
			task.stage = 3
		}
	}
	return .pending
}
