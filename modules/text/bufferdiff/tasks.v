// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

pub struct UpdateTask implements Owned {
	base_text        TextSnapshot
	base_text_exists bool
	normalized_text  OptionalText
	buffer_snapshot  TextSnapshot
	options          DiffOptions
	reuse_hunks      bool
	hunks            []InternalHunk
}

pub fn normalize_base_text(text OptionalText) OptionalText {
	if !text_is_present(&text) { return text }
	value := optional_text_copy(&text)
	if !value.contains('\r') { return text }
	return some_text(value.replace('\r\n', '\n').replace('\r', '\n'))
}

pub fn diff_update_diff(diff &BufferDiff, buffer TextSnapshot, base &TextSnapshot, base_text OptionalText, api &NativeApi, adapters &DiffAdapters) !UpdateTask {
	normalized := normalize_base_text(base_text)
	assert optional_text_copy(&normalized) == base.text
	current_base := api.read_buffer(&diff.base_text_buffer)!
	assert base.buffer_id == current_base.buffer_id
	options := build_diff_options(base.language_name.clone(), base.language_scope.clone(), base.owners.clone(), adapters)!
	exists := text_is_present(&normalized)
	reuse := diff.diff_snapshot.len == 1 && diff.diff_snapshot[0].base_text_exists == exists && version_equal(&diff.diff_snapshot[0].base_text.version, &base.version) && version_equal(&diff.diff_snapshot[0].buffer_snapshot.version, &buffer.version)
	mut hunks := []InternalHunk{}
	if reuse { hunks = diff.diff_snapshot[0].hunks.clone() }
	return UpdateTask{ base_text: base.clone(), base_text_exists: exists, normalized_text: normalized, buffer_snapshot: buffer, options: options, reuse_hunks: reuse, hunks: hunks }
}

// This is the body of the owned background closure. A host executor may move
// the work to its worker; merely constructing it never pretends it has run.
pub fn run_update_task(task UpdateTask, adapters &DiffAdapters) !DiffUpdate {
	hunks := if task.reuse_hunks {
		InternalHunks{ values: task.hunks.clone() }
	} else {
		compute_hunks(&task.base_text, task.base_text_exists, &task.buffer_snapshot, &task.options, adapters)!
	}
	return DiffUpdate{ hunks: hunks.values.clone(), base_text: task.base_text.clone(), base_text_exists: task.base_text_exists, buffer_snapshot: task.buffer_snapshot.clone() }
}

pub enum TaskStatus {
	pending
	ready
	failed
	cancelled
	concurrent_update
}

pub enum BaseTaskPhase {
	start
	diff_pending
	edited_pending
	update_pending
	finished
}

pub struct SetBaseTextTask implements Owned {
mut:
	targets        []WeakHandle
	base_text      OptionalText
	buffer         TextSnapshot
	native_pending NativeOwners
	edited         []EditedSnapshot
	work           []UpdateTask
	updates        []DiffUpdate
pub mut:
	phase            BaseTaskPhase
	status           TaskStatus
	diagnostics      []string
	debug_assertions bool
}

pub fn diff_set_base_text(diff &BufferDiff, target &NativeHandle, base_text OptionalText, buffer TextSnapshot) SetBaseTextTask {
	assert target.kind == .diff_entity
	assert buffer.buffer_id == diff.buffer_id
	return SetBaseTextTask{ targets: [downgrade_native(target)], base_text: base_text, buffer: buffer }
}

pub struct UpdateWorks implements Owned {
pub mut:
	values []UpdateTask
}

pub fn take_base_task_work(mut task SetBaseTextTask) UpdateWorks {
	if task.phase != .update_pending || task.work.len == 0 { return UpdateWorks{} }
	return UpdateWorks{ values: [task.work.pop()] }
}

pub fn complete_base_task_work(mut task SetBaseTextTask, update DiffUpdate) ! {
	if task.phase != .update_pending || task.status != .pending || task.work.len != 0 || task.updates.len != 0 {
		return error('unexpected or duplicate background diff completion')
	}
	task.updates << update
}

pub fn run_base_task_background(mut task SetBaseTextTask, adapters &DiffAdapters) ! {
	if task.phase != .update_pending || task.work.len != 1 {
		return error('no background diff work is available')
	}
	work := task.work.pop()
	update := run_update_task(work, adapters) or {
		task.status = .failed
		task.diagnostics << err.msg()
		clear_base_task(mut task)
		return err
	}
	complete_base_task_work(mut task, update)!
}

fn clear_base_task(mut task SetBaseTextTask) {
	task.native_pending = NativeOwners{}
	task.edited = []EditedSnapshot{}
	task.work = []UpdateTask{}
	task.updates = []DiffUpdate{}
	task.base_text = OptionalText{}
	task.buffer = TextSnapshot{}
	task.targets = []WeakHandle{}
	task.phase = .finished
}

pub fn poll_set_base_text(mut task SetBaseTextTask, mut diff BufferDiff, api &NativeApi, adapters &DiffAdapters, mut events EventQueue) TaskStatus {
	if task.status != .pending { return task.status }
	if task.targets.len != 1 || !native_alive(&task.targets[0]) {
		task.status = .cancelled
		clear_base_task(mut task)
		return task.status
	}
	status := advance_base_task(mut task, mut diff, api, adapters, mut events) or {
		concurrent := err.code() == 409
		task.status = if concurrent { .concurrent_update } else { .failed }
		task.diagnostics << err.msg()
		clear_base_task(mut task)
		if concurrent && task.debug_assertions {
			panic('incorrect concurrent call to set_base_text')
		}
		return task.status
	}
	task.status = status
	if status != .pending { clear_base_task(mut task) }
	return status
}

fn advance_base_task(mut task SetBaseTextTask, mut diff BufferDiff, api &NativeApi, adapters &DiffAdapters, mut events EventQueue) !TaskStatus {
	for {
		if task.targets.len != 1 || !native_alive(&task.targets[0]) { return .cancelled }
		match task.phase {
			.start {
				text := if text_is_present(&task.base_text) {
					task.base_text.values[0].clone()
				} else {
					shared_text('')
				}
				native_task := api.start_diff(&diff.base_text_buffer, text)!
				task.native_pending = NativeOwners{ values: [native_task] }
				task.phase = .diff_pending
			}
			.diff_pending {
				mut diff_reply := api.poll_diff(&task.native_pending.values[0])!
				if !diff_reply.ready {
					assert diff_reply.values.len == 0
					return .pending
				}
				assert diff_reply.values.len == 1
				base_diff := diff_reply.values.pop()
				before_edit := api.read_buffer(&diff.base_text_buffer)!
				if !version_equal(&before_edit.version, &base_diff.base_version) {
					return error_with_code('dropping concurrent diff update: incorrect concurrent call to set_base_text', 409)
				}
				api.set_line_ending(&diff.base_text_buffer, base_diff.line_ending)!
				after_line_ending := api.read_buffer(&diff.base_text_buffer)!
				assert version_equal(&after_line_ending.version, &base_diff.base_version)
				edited_task := api.start_snapshot_with_edits(&diff.base_text_buffer, base_diff)!
				task.native_pending = NativeOwners{ values: [edited_task] }
				task.phase = .edited_pending
			}
			.edited_pending {
				mut edited_reply := api.poll_edited_snapshot(&task.native_pending.values[0])!
				if !edited_reply.ready {
					assert edited_reply.values.len == 0
					return .pending
				}
				assert edited_reply.values.len == 1
				edited_snapshot := edited_reply.values.pop()
				update_work := diff_update_diff(&diff, task.buffer.clone(), &edited_snapshot.snapshot, task.base_text.clone(), api, adapters)!
				task.edited = [edited_snapshot]
				task.work = [update_work]
				task.native_pending = NativeOwners{}
				task.phase = .update_pending
				return .pending
			}
			.update_pending {
				if task.updates.len == 0 { return .pending }
				assert task.updates.len == 1 && task.edited.len == 1
				state := task.updates.pop()
				edited_state := task.edited.pop()
				before_commit := api.read_buffer(&diff.base_text_buffer)!
				if !version_equal(&before_commit.version, &edited_state.base_version) {
					return error_with_code('dropping concurrent diff update: incorrect concurrent call to set_base_text', 409)
				}
				api.fast_forward(&diff.base_text_buffer, edited_state)!
				_ = diff_set_snapshot(mut diff, state, mut events)
				return .ready
			}
			.finished { return task.status }
		}
	}
	return .pending
}
