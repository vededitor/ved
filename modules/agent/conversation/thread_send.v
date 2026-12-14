// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub fn (mut view ThreadView) send(mut window Window, mut cx ViewContext) {
	if view.message_editor.read_only {
		view.handle_thread_error(ExternalError{ message: 'This draft contains unsupported content and cannot be edited or sent. Discard the draft to write a new message.' }, mut cx)
		return
	}
	if view.is_loading_contents { return }
	editor := view.message_editor
	generating := view.thread.status() == .generating
	if editor.is_empty() {
		if view.message_queue.can_fast_track() {
			if id := view.message_queue.first_id() {
				if !view.validate_queued_entry(id, mut cx) { return }
			}
		}
		if entry := view.message_queue.try_fast_track(generating) {
			view.dispatch_queued_entry(entry, .manual, mut window, mut cx)
		}
		return
	}
	if generating {
		cx.emit(ViewEvent{ kind: 'interacted', session_id: view.session_id.clone() })
		view.queue_message(editor, mut window, mut cx)
		return
	}
	text := editor.contents_text().trim_space()
	if text in ['/login', '/logout'] {
		mut can_login := false
		for method in view.core.connection.auth_methods {
			if method.supported {
				can_login = true
				break
			}
		}
		mut logout_supported := false
		if text == '/logout' {
			for command in view.session_capabilities.available_commands {
				if command.name == 'logout' {
					logout_supported = true
					break
				}
			}
		}
		if can_login && !logout_supported {
			view.message_editor.clear_thread_message()
			view.clear_external_source_prompt_warning(mut cx)
			// Parent authorization runs after the current view borrow is released.
			cx.thread_core.deferred_auth << DeferredThreadAuthentication{ parent_id: view.server_view_id.clone(), connection: view.core.connection }
			view.operation('defer_thread_authentication', {
				'parent': view.server_view_id.clone()
			}, mut cx)
			cx.notify()
			return
		}
	}
	if command := leading_native_command(text, view.session_capabilities.available_commands.clone()) {
		cx.emit(ViewEvent{ kind: 'interacted', session_id: view.session_id.clone() })
		view.send_command_queueing_remainder(editor, command, mut window, mut cx)
		return
	}
	cx.emit(ViewEvent{ kind: 'interacted', session_id: view.session_id.clone() })
	view.send_impl(editor, mut window, mut cx)
}

pub fn (mut view ThreadView) send_command_queueing_remainder(editor &MessageEditor, command_name string, mut window Window, mut cx ViewContext) {
	task := view.resolve_message_contents(editor, mut cx)
	view.thread_error = none
	view.thread_feedback.clear()
	view.editing_message = none
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .command, stage: .contents, contents: task, editor: editor, command_name: command_name }
	view.poll_thread_core(mut window, mut cx)
}

pub fn (mut view ThreadView) send_impl(editor &MessageEditor, mut window Window, mut cx ViewContext) {
	task := view.resolve_message_contents(editor, mut cx)
	view.thread_error = none
	view.thread_feedback.clear()
	view.editing_message = none
	view.message_queue.resume()
	if view.should_be_following { view.follow_thread_agent(mut cx) }
	id := cx.allocate_task_id()
	mut flow := view.new_send_flow(id, task, false, &cx)
	flow.editor = editor
	flow.clear_editor = true
	view.core.flows[id] = flow
	view.is_loading_contents = true
	view.poll_thread_core(mut window, mut cx)
}

fn (view &ThreadView) new_send_flow(id u64, contents ThreadContentTask, is_native_command bool, cx &ViewContext) ThreadCoreFlow {
	return ThreadCoreFlow{
		id:                id
		kind:              .send
		stage:             .contents
		contents:          contents
		is_native_command: is_native_command
		is_first_message:  view.thread.entries.len == 0
		model_id:          view.current_model_id(cx)
		mode_id:           view.current_mode_id(cx)
		telemetry_id:      view.thread.connection.telemetry_id.clone()
		session_id:        view.session_id.clone()
		parent_session_id: view.parent_session_id
		side:              cx.ui.settings.sidebar_side.clone()
	}
}

pub fn (mut view ThreadView) send_content(contents_task ThreadContentTask, is_native_command bool, mut window Window, mut cx ViewContext) {
	id := cx.allocate_task_id()
	view.core.flows[id] = view.new_send_flow(id, contents_task, is_native_command, &cx)
	view.is_loading_contents = true
	view.poll_thread_core(mut window, mut cx)
}

fn (mut view ThreadView) begin_resolved_thread_send(mut flow ThreadCoreFlow, result ThreadResolvedContents, mut cx ViewContext) {
	flow.uses_reported_activity = view.thread.uses_reported_activity()
	view.clear_external_source_prompt_warning(mut cx)
	view.thread_error = none
	if !flow.uses_reported_activity { flow.generation = view.start_turn(mut cx) }
	view.set_editor_is_expanded(false, mut cx)
	view.list_state.follow_tail = true
	view.list_state.scroll_position = acpthread.ListOffset{ item_ix: view.list_state.count }
	view.operation('list_state.scroll_to_end', {}, mut cx)
	cx.notify()
	mut session := view.thread
	if flow.is_first_message && session.title() == none {
		mut title := ''
		mut previous_text := false
		for block in result.content {
			is_text := block.kind == .text
			match block.kind {
				.text {
					if !previous_text && title != '' { title += ' ' }
					title += block.text.text
				}
				.resource_link {
					if title != '' { title += ' ' }
					title += '@' + block.resource_link.name
				}
				else {}
			}
			previous_text = is_text
		}
		first := title.split_into_lines()[0] or { '' }
		trimmed := first.trim_space()
		if trimmed != '' {
			session.set_provisional_title(thread_truncate(trimmed, 200), mut cx.acp)
		}
	}
	for buffer in result.tracked_buffers { session.action_log.buffer_read(buffer.clone()) }
	flow.started_at = cx.now_ms
	view.is_loading_contents = false
	cx.notify()
	mut values := map[string]string{}
	values['agent'] = flow.telemetry_id.clone()
	values['session'] = flow.session_id.clone()
	values['side'] = flow.side.clone()
	if parent := flow.parent_session_id { values['parent_session_id'] = parent.clone() }
	if model := flow.model_id { values['model'] = model.clone() }
	if mode := flow.mode_id { values['mode'] = mode.clone() }
	values['name'] = 'Agent Message Sent'
	cx.effect(HostEffect{ kind: 'telemetry.event', session_id: flow.session_id.clone(), payload: values })
	submission := if flow.is_native_command {
		session.send_command(result.content.clone(), mut cx.acp)
	} else {
		session.send(result.content.clone(), mut cx.acp)
	}
	flow.acp_task = submission.task.clone()
	flow.submission_id = submission.id
	flow.stage = .submission
	view.current_submission = submission.id
	view.sync_generating_indicator(&cx)
	cx.notify()
}

fn (mut view ThreadView) finish_thread_send(flow &ThreadCoreFlow, completion &acpthread.SubmissionCompletion, mut cx ViewContext) {
	if flow.kind != .retry && !flow.uses_reported_activity {
		if generation := flow.generation { view.stop_turn(generation, mut cx) }
		cx.notify()
		mut values := {
			'name':         'Agent Turn Completed'
			'agent':        flow.telemetry_id.clone()
			'session':      flow.session_id.clone()
			'status':       if completion.error_message != none { 'failure' } else { 'success' }
			'turn_time_ms': (cx.now_ms - flow.started_at).str()
			'side':         flow.side.clone()
		}
		if parent := flow.parent_session_id { values['parent_session_id'] = parent.clone() }
		if model := flow.model_id { values['model'] = model.clone() }
		if mode := flow.mode_id { values['mode'] = mode.clone() }
		cx.effect(HostEffect{ kind: 'telemetry.event', session_id: flow.session_id.clone(), payload: values })
	}
	mut superseded := view.current_submission != ?u64(flow.submission_id)
	if generation := flow.generation {
		if view.turn_fields.turn_generation != generation { superseded = true }
	}
	if superseded {
		if flow.kind != .retry {
			if failure := completion.error_message {
				cx.log_error('Ignoring error from a superseded agent send: ' + failure)
			}
		}
		return
	}
	if failure := completion.error_message {
		view.handle_thread_error(ExternalError{ message: failure.clone() }, mut cx)
		return
	}
	if response := completion.response {
		if response.kind == .legacy_completed {
			view.current_submission = none
			if flow.kind != .retry { view.sync_follow_agent_state(mut cx) }
		}
	}
}

// Resume the UI observer after the protocol host has completed its ACP turn
// or receipt operation. Protocol settlement remains owned by acpthread.
pub fn (mut view ThreadView) finish_thread_submission(id u64, completion acpthread.SubmissionCompletion, mut cx ViewContext) ! {
	key := view.session_id + ':' + id.str()
	if key in cx.thread_core.submission_completions {
		return error('submission completion already supplied')
	}
	cx.complete_thread_submission(view.session_id.clone(), id, completion)!
}

pub fn (mut view ThreadView) interrupt_and_send(mut window Window, mut cx ViewContext) {
	if view.message_editor.read_only {
		view.handle_thread_error(ExternalError{ message: 'This draft contains unsupported content and cannot be edited or sent. Discard the draft to write a new message.' }, mut cx)
		return
	}
	if view.is_loading_contents { return }
	cx.emit(ViewEvent{ kind: 'interacted', session_id: view.session_id.clone() })
	if view.thread.status() == .idle {
		view.send_impl(view.message_editor, mut window, mut cx)
		return
	}
	view.stop_current_and_send_new_message(view.message_editor, mut window, mut cx)
}

pub fn (mut view ThreadView) stop_current_and_send_new_message(editor &MessageEditor, mut window Window, mut cx ViewContext) {
	view.message_queue.pause()
	mut session := view.thread
	task := session.cancel(mut cx.acp)
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .interrupt, stage: .cancellation, acp_task: task, editor: editor }
	view.poll_thread_core(mut window, mut cx)
}

pub fn (mut view ThreadView) handle_thread_error(input ThreadErrorInput, mut cx ViewContext) {
	failure := match input {
		ExternalError { thread_error_from_error(&input) }
		ThreadError { clone_thread_error_payload(&input) }
	}
	view.apply_thread_error(failure, mut cx)
}

// Clone through a concrete borrowed type so ownership-mode C generation copies
// the ThreadError payload rather than the enclosing ThreadErrorInput sum type.
fn clone_thread_error_payload(value &ThreadError) ThreadError {
	return value.clone()
}

pub fn (mut view ThreadView) apply_thread_error(failure ThreadError, mut cx ViewContext) {
	view.emit_thread_error_telemetry(&failure, mut cx)
	view.thread_error = failure
	cx.notify()
}

pub fn (view &ThreadView) emit_thread_error_telemetry(failure &ThreadError, mut cx ViewContext) {
	mut kind := failure.kind.str()
	mut message := failure.message.clone()
	mut acp_code := ?string(none)
	match failure.kind {
		.zed_payment_required {
			kind = 'payment_required'
			message = 'You reached your free usage limit. Upgrade to Zed Pro for more prompts.'
		}
		.refusal {
			message = '${view.current_model_name(&cx)} refused to respond to this prompt. This can happen when a model believes the prompt violates its content policy or safety guidelines, so rephrasing it can sometimes address the issue.'
		}
		.data_retention_consent_required {
			message = '${view.current_model_name(&cx)} is not available with Zero Data Retention.'
		}
		.authentication_required {}
		.rate_limit_exceeded { message = "${failure.provider}'s rate limit was reached." }
		.server_overloaded {
			message = "${failure.provider}'s servers are temporarily unavailable."
		}
		.prompt_too_large { message = "Context too large for the model's context window." }
		.no_credentials {
			kind = 'no_api_key'
			message = 'No credentials configured for ${failure.provider}.'
		}
		.stream_error { message = "Connection to ${failure.provider}'s API was interrupted." }
		.authentication_failed {
			kind = 'invalid_api_key'
			message = 'Authentication with ${failure.provider} failed.'
		}
		.permission_denied {
			if !failure.message_present {
				message = "${failure.provider}'s API rejected the request due to insufficient permissions."
			}
		}
		.provider_rejection {}
		.max_output_tokens { message = 'Model reached its maximum output length.' }
		.no_model_selected { message = 'No model selected.' }
		.api_error { message = "${failure.provider}'s API returned an unexpected error." }
		.other { acp_code = failure.acp_error_code }
	}
	mut values := {
		'kind':    kind
		'message': message
	}
	if code := acp_code { values['acp_error_code'] = code.clone() }
	view.emit_thread_telemetry('Agent Panel Error Shown', values, mut cx)
}

pub fn (mut view ThreadView) cancel_generation(mut cx ViewContext) {
	view.thread_retry_status = none
	view.thread_error = none
	view.message_queue.pause()
	if view.core.last_cancel_id != 0 { view.core.flows.delete(view.core.last_cancel_id) }
	view.core.last_cancel_id = view.cancel_thread(view.thread, mut cx)
	view.sync_generating_indicator(&cx)
	cx.notify()
}

pub fn (mut view ThreadView) cancel_tool_call(tool_call_id string, mut cx ViewContext) {
	task := view.thread.cancel_tool_call(tool_call_id, mut cx.acp)
	view.observe_thread_cancellation(task, mut cx)
}

pub fn (mut view ThreadView) cancel_terminal(terminal_id string, mut cx ViewContext) {
	task := view.thread.cancel_terminal(terminal_id, mut cx.acp)
	view.observe_thread_cancellation(task, mut cx)
}

pub fn (mut view ThreadView) cancel_thread(target &acpthread.AcpThread, mut cx ViewContext) u64 {
	mut session := target
	task := session.cancel(mut cx.acp)
	return view.observe_thread_cancellation(task, mut cx)
}

fn (mut view ThreadView) observe_thread_cancellation(task acpthread.Task, mut cx ViewContext) u64 {
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .cancellation, stage: .cancellation, acp_task: task }
	return id
}

fn (mut view ThreadView) observe_thread_task(task acpthread.Task, mut cx ViewContext) {
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .task_log, stage: .cancellation, acp_task: task }
}

pub fn (mut view ThreadView) retry_generation(mut cx ViewContext) {
	view.thread_error = none
	if !view.thread.can_retry(&cx.acp) { return }
	mut session := view.thread
	submission := session.retry(mut cx.acp)
	view.current_submission = submission.id
	cx.emit(ViewEvent{ kind: 'interacted', session_id: view.session_id.clone() })
	view.sync_generating_indicator(&cx)
	cx.notify()
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .retry, stage: .submission, acp_task: submission.task.clone(), submission_id: submission.id, session_id: view.session_id.clone() }
}

pub fn (mut view ThreadView) regenerate(entry_ix int, editor &MessageEditor, mut window Window, mut cx ViewContext) {
	if view.is_loading_contents || !view.can_edit_user_message(entry_ix, &cx) { return }
	client_id := view.thread.entries[entry_ix].user.client_id or { return }
	mut earlier_edits := false
	for entry in view.thread.entries[..entry_ix] {
		if entry.diffs().len > 0 || (entry.kind == .tool_call && entry.tool_call.is_subagent()) {
			earlier_edits = true
			break
		}
	}
	if earlier_edits {
		view.operation('action_log.keep_all_edits', {
			'telemetry': 'none'
		}, mut cx)
	}
	mut session := view.thread
	task := session.rewind(client_id.clone(), mut cx.acp)
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .regenerate, stage: .rewind, acp_task: task, editor: editor }
	view.poll_thread_core(mut window, mut cx)
}

pub fn (mut view ThreadView) poll_thread_core(mut window Window, mut cx ViewContext) {
	if deadline := view.core.save_deadline {
		if cx.now_ms >= deadline {
			view.core.save_deadline = none
			if view.as_native_thread(&cx) != none {
				view.operation('native.notify_for_serialization', {}, mut cx)
			}
		}
	}
	if view.turn_fields.timer_active && cx.now_ms >= view.turn_fields.next_tick_ms {
		view.turn_fields.next_tick_ms = cx.now_ms + 1000
		cx.notify()
	}
	for id in view.core.submission_reveal_deadlines.keys() {
		if cx.now_ms >= view.core.submission_reveal_deadlines[id] {
			view.core.submission_reveal_deadlines.delete(id)
			view.core.revealed_unsettled_submissions[id] = true
			cx.notify()
		}
	}
	ids := view.core.flows.keys()
	for id in ids {
		mut flow := view.core.flows[id] or { continue }
		view.core.flows.delete(id)
		if view.advance_thread_core_flow(mut flow, mut window, mut cx) {
			view.core.flows[id] = flow
		}
	}
}

fn (mut view ThreadView) advance_thread_core_flow(mut flow ThreadCoreFlow, mut window Window, mut cx ViewContext) bool {
	if flow.stage == .host {
		request := cx.thread_core.host_requests[flow.host_request_id] or { return true }
		if !request.complete { return true }
		cx.thread_core.host_requests.delete(flow.host_request_id)
		finish_thread_host_flow(&flow, &request, mut cx)
		return false
	}
	if flow.stage in [.cancellation, .rewind] {
		task := thread_task_snapshot(&flow.acp_task, &cx)
		if task.state == .pending { return true }
		if task.id != 0 { cx.thread_core.acp_completions.delete(task.id) }
		if task.state in [.failed, .cancelled] {
			failure := if task.error_message != '' {
				task.error_message.clone()
			} else {
				'The operation was cancelled'
			}
			if flow.kind == .dispatch_queue {
				if entry := flow.queued_entry {
					view.message_queue.restore_after_failed_send(entry.clone())
					view.sync_queue_flag_to_native_thread(mut cx)
					cx.notify()
				}
				view.is_loading_contents = false
				cx.notify()
			}
			if flow.kind in [.regenerate, .task_log] {
				cx.log_error(failure)
			} else {
				view.handle_thread_error(ExternalError{ message: failure }, mut cx)
			}
			return false
		}
		match flow.kind {
			.interrupt {
				view.send_impl(flow.editor, mut window, mut cx)
				return false
			}
			.regenerate {
				if flow.editor.read_only {
					view.handle_thread_error(ExternalError{ message: 'The conversation was rewound, but the message became read-only and was not resent.' }, mut cx)
					return false
				}
				cx.emit(ViewEvent{ kind: 'interacted', session_id: view.session_id.clone() })
				view.send_impl(flow.editor, mut window, mut cx)
				window.focus(view.activation_focus_handle(), mut cx)
				return false
			}
			.dispatch_queue {
				entry := flow.queued_entry or {
					view.is_loading_contents = false
					cx.notify()
					return false
				}
				if flow.should_be_following { view.follow_thread_agent(mut cx) }
				flow.contents = ready_thread_contents(entry.content.clone(), entry.tracked_buffers.clone())
				flow.stage = .contents
			}
			else { return false }
		}
	}
	if flow.stage == .contents {
		task := thread_contents_snapshot(&flow.contents, &cx)
		if !task.ready { return true }
		if task.id != 0 { cx.thread_core.contents.delete(task.id) }
		if failure := task.failure {
			if flow.kind in [.command, .queue, .save_queue] {
				cx.log_error(failure.clone())
			} else {
				view.is_loading_contents = false
				cx.notify()
				view.handle_thread_error(ExternalError{ message: failure.clone() }, mut cx)
			}
			return false
		}
		result := task.result or {
			if flow.kind in [.send, .dispatch_queue] {
				view.is_loading_contents = false
				cx.notify()
			}
			return false
		}
		match flow.kind {
			.queue {
				if result.content.len == 0 { return false }
				view.add_to_queue(result.content.clone(), result.tracked_buffers.clone(), mut window, mut cx)
				flow.editor.clear_thread_message()
				view.operation('message_editor.clear', {
					'editor': flow.editor.focus_handle.clone()
				}, mut cx)
				return false
			}
			.save_queue {
				for index, entry in view.message_queue.entries {
					if entry.id != flow.queue_id { continue }
					if !thread_content_editable(&entry.content) { return false }
					view.message_queue.entries[index].content = result.content.clone()
					view.message_queue.entries[index].tracked_buffers = result.tracked_buffers.clone()
					break
				}
				cx.notify()
				return false
			}
			.command {
				flow.editor.clear_thread_message()
				view.operation('message_editor.clear', {
					'editor': flow.editor.focus_handle.clone()
				}, mut cx)
				mut content := result.content.clone()
				if content.len > 0 && content[0].kind == .text {
					content[0].text.text = strip_leading_command(content[0].text.text.clone(), flow.command_name.clone())
				}
				if content.len > 0 && content[0].kind == .text && content[0].text.text.trim_space() == '' {
					content.delete(0)
				}
				if content.len > 0 {
					view.add_to_queue(content, result.tracked_buffers.clone(), mut window, mut cx)
				}
				view.send_content(ready_thread_contents([acpthread.acp_text('/' + flow.command_name)], []string{}), true, mut window, mut cx)
				return false
			}
			else {
				if flow.clear_editor {
					if result.content.len == 0 {
						view.is_loading_contents = false
						cx.notify()
						return false
					}
					flow.editor.clear_thread_message()
					view.operation('message_editor.clear', {
						'editor': flow.editor.focus_handle.clone()
					}, mut cx)
				}
				view.begin_resolved_thread_send(mut flow, result, mut cx)
			}
		}
	}
	if flow.stage == .submission {
		key := flow.session_id + ':' + flow.submission_id.str()
		mut completion := ?acpthread.SubmissionCompletion(none)
		if supplied := cx.thread_core.submission_completions[key] {
			completion = supplied.clone()
			cx.thread_core.submission_completions.delete(key)
		} else {
			task := thread_task_snapshot(&flow.acp_task, &cx)
			if task.state == .failed {
				completion = acpthread.SubmissionCompletion{ error_message: task.error_message.clone() }
			}
			// A ready protocol task does not encode Accepted versus LegacyCompleted.
			// The typed submission completion is delivered separately by the host.
			if task.state == .cancelled {
				completion = acpthread.SubmissionCompletion{ cancelled: true }
			}
		}
		if finished := completion {
			view.finish_thread_send(&flow, &finished, mut cx)
			return false
		}
		return true
	}
	return false
}
