// SPDX-License-Identifier: GPL-3.0-or-later
module agenttoolpermissions

import sync.arc

// The caller performs save/reload/cancel after receiving this decision.
pub enum DirtyBufferDecision {
	// Save pending edits to disk, then proceed (edit prompt).
	save
	// Reload from disk, then proceed.
	discard
	// Preserve pending edits and cancel the operation (overwrite prompt).
	keep
}

pub enum DirtyBufferPromptKind {
	// Targeted edits: save first, or discard pending edits first.
	edit
	// Whole-file replacement: keep/cancel, or discard/overwrite.
	overwrite
}

pub struct DirtyBufferPoll implements Copy {
pub:
	ready    bool
	decision ?DirtyBufferDecision
}

pub struct DirtyBufferTask implements Drop {
mut:
	waits         []arc.Arc[NativeHandle]
	decision      ?DirtyBufferDecision
	failed        bool
	error_message string
	error_code    int
	dropped       bool
}

// Prompt only. This function never saves, reloads, discards, or edits a buffer.
pub fn authorize_dirty_buffer(kind DirtyBufferPromptKind, event_stream &arc.Arc[NativeHandle], mut host Host) DirtyBufferTask {
	message := if kind == .edit {
		'This file has unsaved changes. Do you want to save or discard them before the agent continues editing?'.to_owned()
	} else {
		'This file has unsaved changes and the agent wants to overwrite it.'.to_owned()
	}
	options := if kind == .edit {
		[PermissionOption{ id: 'save', label: 'Save', kind: .allow_once },
			PermissionOption{ id: 'discard', label: 'Discard', kind: .reject_once }]
	} else {
		[PermissionOption{ id: 'discard', label: 'Overwrite', kind: .allow_once },
			PermissionOption{ id: 'keep', label: 'Cancel', kind: .reject_once }]
	}
	return DirtyBufferTask{ waits: [host.start_decision(event_stream.clone(), none, message, options)] }
}

pub fn (mut task DirtyBufferTask) poll(mut host Host) !DirtyBufferPoll {
	if task.failed { return error_with_code(task.error_message, task.error_code) }
	if task.decision != none { return DirtyBufferPoll{ ready: true, decision: task.decision } }
	result := host.poll_decision(task.waits[0].get().id) or {
		task.failed = true
		task.error_message = err.msg()
		task.error_code = err.code()
		release_handles(mut task.waits)
		return err
	}
	if !result.ready { return DirtyBufferPoll{} }
	release_handles(mut task.waits)
	task.decision = match result.option_id {
		'save' { DirtyBufferDecision.save }
		'discard' { DirtyBufferDecision.discard }
		'keep' { DirtyBufferDecision.keep }
		else {
			task.failed = true
			task.error_message = 'Unexpected dirty-buffer decision option_id: ${result.option_id}'
			return error(task.error_message)
		}
	}
	return DirtyBufferPoll{ ready: true, decision: task.decision }
}

@[markused]
fn (mut task DirtyBufferTask) drop() {
	if task.dropped { return }
	task.dropped = true
	release_handles(mut task.waits)
	unsafe {
		task.waits.free()
		task.error_message.free()
	}
}
