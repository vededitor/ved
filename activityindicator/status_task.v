// SPDX-License-Identifier: GPL-3.0-or-later
// The source's spawned show-status continuation, with explicit native await
// suspension points and a weak Workspace capture.
module activityindicator

pub struct ShowStatusTask {
mut:
 request ?Entity
 project ?Entity
 workspace WeakEntity @[required]
 server_name string
 status string
 state_value TaskState
 error_value string
}

pub fn (task &ShowStatusTask) state() TaskState { return task.state_value }
pub fn (task &ShowStatusTask) error_message() string { return task.error_value.clone() }

fn (task &ShowStatusTask) request_owner() ?Entity {
 if request := task.request { return request.clone() }
 return none
}

fn (mut task ShowStatusTask) finish(state TaskState, message string) {
 task.state_value = state
 task.error_value = message
 task.request = none
 task.project = none
}

pub fn (mut task ShowStatusTask) poll(mut host Host) TaskState {
 if task.state_value != .pending { return task.state_value }
 mut request := task.request_owner() or { task.finish(.failed, 'buffer request missing'); return .failed }
 defer { request.release() }
 result := host.poll_buffer(&request)
 if result.state == .pending { return .pending }
 if result.state == .failed { task.finish(.failed, result.message.clone()); return .failed }
 mut buffer := result.buffer or { task.finish(.failed, 'buffer request returned no buffer'); return .failed }
 defer { buffer.release() }
 host.edit_buffer(&buffer, 0, 0, 'Language server ${task.server_name}:\n\n${task.status}')
 host.set_buffer_read_only(&buffer)
 mut workspace := task.workspace.upgrade() or {
  task.finish(.failed, 'workspace was dropped before status display')
  return .failed
 }
 defer { workspace.release() }
 editor := host.create_editor(buffer.clone(), true)
 host.add_to_active_pane(&workspace, editor, true)
 task.finish(.completed, '')
 return .completed
}
