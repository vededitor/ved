// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2

pub fn (mut view ThreadView) authorize_permission_request(session_id string, request_id acpthread.PermissionRequestId, outcome acpthread.SelectedPermissionOutcome, mut window Window, mut cx ViewContext) {
	mut conversation_state := view.conversation
	conversation_state.authorize_permission_request(session_id, request_id, outcome, mut cx)
	if view.should_be_following { view.follow_thread_agent(mut cx) }
	cx.notify()
}

pub fn (mut view ThreadView) allow_always(mut window Window, mut cx ViewContext) {
	if view.pending_allow_blocked_by_confusables(&cx) { return }
	view.authorize_pending_tool_call(.allow_always, mut window, mut cx)
}

pub fn (mut view ThreadView) allow_once(mut window Window, mut cx ViewContext) {
	if view.pending_allow_blocked_by_confusables(&cx) { return }
	view.authorize_pending_with_granularity(true, mut window, mut cx)
}

pub fn (view &ThreadView) pending_allow_blocked_by_confusables(cx &ViewContext) bool {
	pending := view.conversation.pending_tool_call(view.session_id.clone(), cx) or { return false }
	for entry in view.thread.entries {
		if entry.kind == .tool_call && entry.tool_call.id == pending.tool_call_id && view.sandbox_confusables_block_allow(&entry.tool_call, cx) {
			return true
		}
	}
	return false
}

pub fn (mut view ThreadView) reject_once(mut window Window, mut cx ViewContext) {
	view.authorize_pending_with_granularity(false, mut window, mut cx)
}

pub fn (mut view ThreadView) authorize_pending_tool_call(kind acpthread.PermissionOptionKind, mut window Window, mut cx ViewContext) bool {
	mut conversation_state := view.conversation
	if !conversation_state.authorize_pending_tool_call(view.session_id.clone(), kind, mut cx) {
		return false
	}
	if view.should_be_following { view.follow_thread_agent(mut cx) }
	cx.notify()
	return true
}

pub fn (view &ThreadView) has_pending_request_elicitation(cx &ViewContext) bool {
	parent := cx.thread_runtime.parents[view.server_view_id] or { return false }
	store := parent.request_elicitation_store() or { return false }
	for elicitation in store.entries { if elicitation.status == .pending { return true } }
	return false
}

pub fn (mut view ThreadView) sync_elicitation_state_for_entry(index int, mut window Window, mut cx ViewContext) {
	if index < 0 || index >= view.thread.entries.len { return }
	entry := &view.thread.entries[index]
	if entry.kind != .elicitation { return }
	id := entry.elicitation_id.clone()
	_, elicitation := view.thread.elicitation(id.clone()) or { return }
	pending := elicitation.status == .pending
	if pending && elicitation.request.mode == .form && id !in view.elicitation_form_states {
		view.elicitation_form_states[id] = new_elicitation_form_state(elicitation.request.requested_schema.clone(), elicitation.v1_string_patterns.clone())
	} else if !pending {
		view.elicitation_form_states.delete(id.clone())
	}
}

pub fn (mut view ThreadView) sync_existing_elicitation_states(mut window Window, mut cx ViewContext) {
	for index in 0 .. view.thread.entries.len {
		view.sync_elicitation_state_for_entry(index, mut window, mut cx)
	}
}

pub fn (mut view ThreadView) submit_elicitation(id string, mut window Window, mut cx ViewContext) {
	_, elicitation := view.thread.elicitation(id.clone()) or { return }
	match elicitation.request.mode {
		.form {
			mut state := view.elicitation_form_states[id] or { return }
			submission := state.begin_submission() or { return }
			view.elicitation_form_states[id.clone()] = state
			task_id := cx.allocate_task_id()
			view.core.form_validations[task_id] = ThreadFormValidation{ id: task_id, elicitation_id: id.clone(), submission: submission.clone() }
			cx.effect(HostEffect{
				kind:       'elicitation.validate'
				session_id: view.session_id.clone()
				request_id: id
				task_id:    task_id
				payload:    {
					'schema':     json2.encode(elicitation.request.requested_schema)
					'values':     json2.encode(submission.values.values)
					'patterns':   json2.encode(submission.v1_string_patterns)
					'generation': submission.generation.str()
				}
			})
			cx.notify()
		}
		.url {
			view.respond_to_elicitation(id, acpthread.AcpCreateElicitationResponse{ action: .accept }, mut cx)
		}
		.unknown {}
	}
}

pub fn (mut view ThreadView) complete_thread_elicitation_validation(task_id u64, result FormValidationResult, mut cx ViewContext) ! {
	validation := view.core.form_validations[task_id] or { return error('unknown or completed thread elicitation validation') }
	view.core.form_validations.delete(task_id)
	id := validation.elicitation_id.clone()
	mut state := view.elicitation_form_states[id] or {
		cx.notify()
		return
	}
	current := state.validation_matches_current_values(validation.submission.generation)
	view.elicitation_form_states[id.clone()] = state
	if !current {
		cx.notify()
		return
	}
	if result.valid {
		view.respond_to_elicitation(id, acpthread.AcpCreateElicitationResponse{ action: .accept, content: result.content.clone() }, mut cx)
	} else {
		view.elicitation_form_states[id].errors = result.errors.clone()
		cx.notify()
	}
}

pub fn (mut view ThreadView) decline_elicitation(id string, mut window Window, mut cx ViewContext) {
	view.respond_to_elicitation(id, acpthread.AcpCreateElicitationResponse{ action: .decline }, mut cx)
}

pub fn (mut view ThreadView) cancel_elicitation(id string, mut window Window, mut cx ViewContext) {
	view.respond_to_elicitation(id, acpthread.AcpCreateElicitationResponse{ action: .cancel }, mut cx)
}

pub fn (mut view ThreadView) dismiss_url_elicitation(id string, mut window Window, mut cx ViewContext) {
	view.elicitation_form_states.delete(id.clone())
	mut session := view.thread
	session.cancel_elicitation(id, mut cx.acp)
	cx.notify()
}

pub fn (mut view ThreadView) respond_to_elicitation(id string, response acpthread.AcpCreateElicitationResponse, mut cx ViewContext) {
	view.elicitation_form_states.delete(id.clone())
	mut conversation_state := view.conversation
	conversation_state.respond_to_elicitation(view.session_id.clone(), id, response, mut cx)
	cx.notify()
}

pub fn (mut view ThreadView) handle_authorize_tool_call(action &ThreadPermissionAction, mut window Window, mut cx ViewContext) {
	target := view.permission_action_target(action.session_id, action.request_id, action.tool_call_id.clone(), &cx) or { return }
	kind := match action.option_kind {
		'AllowOnce' { acpthread.PermissionOptionKind.allow_once }
		'AllowAlways' { acpthread.PermissionOptionKind.allow_always }
		'RejectOnce' { acpthread.PermissionOptionKind.reject_once }
		'RejectAlways' { acpthread.PermissionOptionKind.reject_always }
		else { return }
	}
	view.authorize_permission_request(target.session_id.clone(), target.request_id, acpthread.new_selected_permission(action.option_id.clone(), kind), mut window, mut cx)
}

pub fn (view &ThreadView) permission_action_target(session_id ?string, request_id ?acpthread.PermissionRequestId, tool_call_id string, cx &ViewContext) ?ThreadPermissionTarget {
	session := session_id or { view.session_id.clone() }
	request := if id := request_id {
		view.conversation.permission_request(session.clone(), id, cx) or { return none }
	} else {
		session_thread := view.conversation.threads[session] or { return none }
		session_thread.permission_request_for_tool(tool_call_id) or { return none }
	}
	request.legacy_options() or { return none }
	return ThreadPermissionTarget{ session_id: session, request_id: request.id }
}

pub fn (mut view ThreadView) handle_select_permission_granularity(action &ThreadPermissionAction, mut window Window, mut cx ViewContext) {
	target := view.permission_action_target(action.session_id, action.request_id, action.tool_call_id.clone(), &cx) or { return }
	mut conversation_state := view.conversation
	conversation_state.set_permission_choice(target.session_id, target.request_id, action.index, mut cx)
}

pub fn (mut view ThreadView) handle_toggle_command_pattern(action &ThreadPermissionAction, mut window Window, mut cx ViewContext) {
	target := view.permission_action_target(action.session_id, action.request_id, action.tool_call_id.clone(), &cx) or { return }
	mut conversation_state := view.conversation
	conversation_state.toggle_permission_pattern(target.session_id, target.request_id, action.pattern_index, mut cx)
}

pub fn (mut view ThreadView) authorize_pending_with_granularity(is_allow bool, mut window Window, mut cx ViewContext) bool {
	pending := view.conversation.pending_permission_request(view.session_id.clone(), &cx) or { return false }
	return view.authorize_with_granularity(pending.session_id.clone(), pending.request.id, is_allow, mut window, mut cx)
}

pub fn (mut view ThreadView) authorize_with_granularity(session_id string, request_id acpthread.PermissionRequestId, is_allow bool, mut window Window, mut cx ViewContext) bool {
	mut conversation_state := view.conversation
	if !conversation_state.authorize_with_granularity(session_id, request_id, is_allow, mut cx) {
		return false
	}
	if view.should_be_following { view.follow_thread_agent(mut cx) }
	cx.notify()
	return true
}

pub fn (mut view ThreadView) keep_all(mut window Window, mut cx ViewContext) {
	view.operation('action_log.keep_all_edits', {
		'agent':   view.thread.connection.telemetry_id.clone()
		'session': view.session_id.clone()
	}, mut cx)
}

pub fn (mut view ThreadView) reject_all(mut window Window, mut cx ViewContext) {
	has_changes := cx.thread_controls.changed_buffers[view.session_id].len > 0
	view.operation('action_log.reject_all_edits', {
		'agent':   view.thread.connection.telemetry_id.clone()
		'session': view.session_id.clone()
	}, mut cx)
	if has_changes && view.core.workspace_available {
		view.operation('workspace.show_undo_reject_toast', {
			'workspace': view.core.workspace.clone()
		}, mut cx)
	}
}

pub fn (mut view ThreadView) undo_last_reject(mut window Window, mut cx ViewContext) {
	view.operation('action_log.undo_last_reject', {}, mut cx)
}

pub fn (mut view ThreadView) open_edited_buffer(buffer_id string, mut window Window, mut cx ViewContext) {
	if !view.core.workspace_available { return }
	request := cx.begin_thread_host_request(view.session_id.clone(), 'agent_diff_pane.deploy', {
		'workspace': view.core.workspace.clone()
		'window':    window.id.clone()
	})
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .open_edited_buffer, stage: .host, host_request_id: request, path: buffer_id }
}

pub fn (mut view ThreadView) clear_thread_error(mut cx ViewContext) {
	view.thread_error = none
	view.thread_error_markdown = none
	view.token_limit_callout_dismissed = true
	cx.notify()
}

pub fn (view &ThreadView) is_following(cx &ViewContext) bool {
	if view.thread.status() == .generating {
		return view.core.workspace_available && view.core.workspace_following
	}
	return view.should_be_following
}

pub fn (mut view ThreadView) toggle_following(mut window Window, mut cx ViewContext) {
	following := view.is_following(&cx)
	view.should_be_following = !following
	if view.core.workspace_available {
		view.operation(if following { 'workspace.unfollow_agent' } else { 'workspace.follow_agent' }, {
			'workspace': view.core.workspace.clone()
			'window':    window.id.clone()
		}, mut cx)
	}
	cx.effect(HostEffect{
		kind:    'telemetry.event'
		payload: {
			'name':      'Follow Agent Selected'
			'following': (!following).str()
		}
	})
}

pub fn (view &ThreadView) callout_border_position() string {
	return if view.list_state.count > 0 { 'top' } else { 'bottom' }
}

pub fn (mut view ThreadView) dispatch_thread_core_action(action &UiAction, mut window Window, mut cx ViewContext) bool {
	match action.kind {
		'thread.copy_submission' {
			if record := view.thread.submission(action.id.u64()) {
				cx.effect(HostEffect{
					kind:       'clipboard.write'
					session_id: view.session_id.clone()
					payload:    {
						'text': ThreadView.submission_text_parts(record.content.clone(), '\n').join('')
					}
				})
			}
		}
		'thread.restore_submission' { view.restore_submission(action.id.u64(), mut window, mut cx) }
		'thread.discard_submission' {
			mut session := view.thread
			session.forget_submission(action.id.u64(), mut cx.acp)
			cx.notify()
		}
		'thread.send' { view.send(mut window, mut cx) }
		'thread.interrupt_and_send' { view.interrupt_and_send(mut window, mut cx) }
		'thread.cancel_generation' { view.cancel_generation(mut cx) }
		'thread.retry_generation' { view.retry_generation(mut cx) }
		'thread.allow_once' { view.allow_once(mut window, mut cx) }
		'thread.allow_always' { view.allow_always(mut window, mut cx) }
		'thread.reject_once' { view.reject_once(mut window, mut cx) }
		'thread.queue.send_now' {
			view.send_queued_message_now(action.id.u64(), mut window, mut cx)
		}
		'thread.queue.remove' {
			view.remove_from_queue(action.id.u64(), mut cx)
			cx.notify()
		}
		'thread.queue.toggle_steer' { view.toggle_queue_entry_steer(action.id.u64(), mut cx) }
		'thread.cancel_editing' { view.cancel_editing(mut window, mut cx) }
		'thread.expand_editor' { view.expand_message_editor(mut cx) }
		else { return false }
	}
	return true
}
