// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import acpthread
import rand

@[heap]
pub struct MessageEditor {
pub mut:
	focus_handle  string
	placeholder   string
	selections    []AgentContextSelection
	dragged_files []string
	draft         []acpthread.AcpContentBlock
}

pub struct MessageQueue implements IClone {
pub mut:
	paused                    bool
	first_editor_focus_handle string
}

pub fn (mut queue MessageQueue) pause() { queue.paused = true }

pub struct ListState implements IClone {
pub mut:
	follow_tail          bool = true
	count                int
	overscan_px          f32  = 2048.0
	align_top            bool = true
	scroll_position      ?acpthread.ListOffset
	focusable_items      []?string
	pending_measurements []int
}

pub struct SessionCapabilities implements IClone {
pub mut:
	description_format  string
	prompt_capabilities acpthread.AcpPromptCapabilities
	available_commands  []acpthread.AcpAvailableCommand
	available_skills    []AvailableSkill
}

pub fn (capabilities &SessionCapabilities) has_slash_completions() bool {
	return capabilities.available_commands.len > 0 || capabilities.available_skills.len > 0
}

@[heap]
pub struct ThreadView {
pub mut:
	thread_id                     string
	session_id                    string
	thread                        &acpthread.AcpThread = &acpthread.AcpThread{}
	conversation                  &Conversation        = &Conversation{}
	focus_handle                  string
	activation_focus              string
	entry_view_state_id           string
	thread_error                  ?ThreadError
	thread_retry_status           ?acpthread.RetryStatus
	current_submission            ?u64
	editing_message               ?int
	editing_editor                ?&MessageEditor
	message_editor                &MessageEditor = &MessageEditor{}
	message_queue                 MessageQueue
	list_state                    ListState
	session_capabilities          SessionCapabilities
	can_edit_user_messages        map[int]bool
	queued_send_after_stop_result bool
	new_server_version_available  ?string
	snapshot_recovery_value       ?ThreadRecovery
	config_options_view           bool
	mode_selector                 bool
	model_selector                bool
	profile_selector              bool
	agent_display_name            string
	agent_id                      string
	agent_icon                    string
	agent_icon_from_external_svg  ?string
	resumed_without_history       bool
	code_span_resolver            AgentCodeSpanResolver
	initial_content               ?AgentInitialContent
	subscriptions                 []string
	active_model_name             ?string
}

// ThreadView is defined in a different Rust source file. The host receives these
// calls instead of treating absent editor, queue, or renderer adapters as success.
pub fn (view &ThreadView) operation(kind string, payload map[string]string, mut cx ViewContext) {
	cx.effect(HostEffect{ kind: kind, session_id: view.session_id.clone(), payload: payload })
}

pub fn (view &ThreadView) snapshot_recovery() ?ThreadRecovery {
	if snapshot := view.snapshot_recovery_value { return snapshot.clone() }
	return none
}

pub fn (mut view ThreadView) restore_recovery(recovery &ThreadRecovery, mut cx ViewContext) {
	view.message_editor.draft = recovery.draft.clone()
	view.snapshot_recovery_value = recovery.clone()
	view.operation('thread_view.restore_recovery', {
		'queued_count':     recovery.queued.len.str()
		'submission_count': recovery.submissions.len.str()
	}, mut cx)
}

pub fn (mut view ThreadView) clear_thread_error(mut cx ViewContext) {
	view.thread_error = none
	view.operation('thread_view.clear_thread_error', {}, mut cx)
}

pub fn (mut view ThreadView) handle_thread_error(error ExternalError, mut cx ViewContext) {
	view.thread_error = thread_error_from_error(&error)
	view.operation('thread_view.handle_thread_error', {
		'message': error.message.clone()
	}, mut cx)
}

pub fn (view &ThreadView) item_measurement_ready(index int, cx &ViewContext) bool {
	if index < 0 || index >= view.thread.entries.len { return true }
	return !view.thread.entries[index].has_pending_markdown_render(&cx.acp)
}

pub fn (mut view ThreadView) complete_initial_entry_sync(entry_view_state_id string, index int, focus_handle ?string, mut cx ViewContext) ! {
	if entry_view_state_id != view.entry_view_state_id || index < 0 || index >= view.list_state.focusable_items.len {
		return error('Initial entry synchronization completion is stale')
	}
	view.list_state.focusable_items[index] = focus_handle
	view.operation('list_state.splice_focusable', {
		'index': index.str()
		'count': '1'
	}, mut cx)
}

fn new_view_task(kind string) ViewTask {
	return ViewTask{ id: rand.uuid_v4(), kind: kind }
}

fn connection_effect(connection &AgentConnection, kind string, session_id string, payload map[string]string, mut cx ViewContext) {
	mut values := payload.clone()
	values['connection_id'] = connection.id.clone()
	cx.effect(HostEffect{ kind: kind, session_id: session_id, payload: values })
}

pub fn (mut task SessionCloseTask) complete_session(session_id string, failure ?string) ! {
	if session_id !in task.remaining {
		return error('Session close completion is stale or duplicated')
	}
	task.remaining = task.remaining.filter(it != session_id)
	if message := failure {
		task.failures << SessionFailure{ session_id: session_id.clone(), message: message.clone() }
	}
	if task.remaining.len == 0 {
		task.task.pending = false
		if task.failures.len > 0 {
			task.task.error = SessionCloseErrors{ failures: task.failures.clone() }.str()
		}
	}
}

pub fn complete_session_close(task_id string, session_id string, failure ?string, mut cx ViewContext) ! {
	mut task := cx.session_close_tasks[task_id] or { return error('Session close task was released or already completed') }
	task.complete_session(session_id, failure)!
	if !task.task.pending {
		if message := task.task.error { cx.log_error(message.clone()) }
		cx.session_close_tasks.delete(task_id)
	}
}
