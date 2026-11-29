// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import acpthread

// conversation_view.rs:1995
pub fn (view &ConversationView) agent_key() string {
	return view.connection_key.clone()
}

// User renames are stored in ThreadMetadataStore.
// Some agents can't set titles directly, so this should be checked
// when rendering the thread's title.
pub fn (view &ConversationView) title_override(cx &ViewContext) ?string {
	if title := cx.title_overrides[view.thread_id] { return title.clone() }
	return none
}

// conversation_view.rs:2011
pub fn (view &ConversationView) title(cx &ViewContext) string {
	match view.server_state.kind {
		.connected {
			if active := view.active_thread() {
				return active.thread.title() or { default_thread_title }
			}
			return default_thread_title
		}
		.loading { return view.loading_status or { 'Loading…' } }
		.load_error {
			return match view.server_state.error.kind {
				.unsupported { 'Upgrade ${view.agent.id}' }
				.failed_to_install { 'Failed to Install ${view.agent.id}' }
				.exited { '${view.agent.id} Exited' }
				.other { 'Error Loading ${view.agent.id}' }
			}
		}
	}
}

// conversation_view.rs:2034
pub fn (mut view ConversationView) cancel_generation(mut cx ViewContext) {
	if active := view.active_thread() {
		active.operation('thread_view.cancel_generation', {}, mut cx)
	}
}

// conversation_view.rs:2042
pub fn (view &ConversationView) parent_id() string { return view.thread_id.clone() }

// conversation_view.rs:2046
pub fn (view &ConversationView) is_loading() bool { return view.server_state.kind == .loading }

// conversation_view.rs:2050
pub fn (mut view ConversationView) send_queued_after_confirmed_idle(mut window Window, mut cx ViewContext) bool {
	if mut active := view.root_thread_view() {
		first_handle := active.message_queue.first_editor_focus_handle
		is_first_editor_focused := first_handle.len > 0 && window.is_focused(first_handle)
		return active.send_queued_message_after_generation_stopped(is_first_editor_focused, mut window, mut cx)
	}
	return false
}

// Dispatches the two subscriptions registered by Conversation and ConversationView.
pub fn (mut view ConversationView) dispatch_thread_event(acp_thread &acpthread.AcpThread, event &acpthread.AcpThreadEvent, mut window Window, mut cx ViewContext) {
	if mut connected := view.as_connected_mut() {
		session_id := acp_thread.session_id()
		if registered := connected.conversation.threads[session_id] {
			if registered == acp_thread {
				connected.conversation.on_thread_event(session_id.clone(), event, mut cx)
			}
		}
	}
	view.handle_thread_event(acp_thread, event, mut window, mut cx)
}

// conversation_view.rs:2070
pub fn (mut view ConversationView) handle_thread_event(acp_thread &acpthread.AcpThread, event &acpthread.AcpThreadEvent, mut window Window, mut cx ViewContext) {
	session_id := acp_thread.session_id()
	mut is_current_owner := false
	if connected := view.as_connected() {
		if active := connected.threads[session_id] {
			is_current_owner = active.thread == acp_thread
		}
	}
	if !is_current_owner { return }
	is_subagent := acp_thread.parent_session_id() != none
	if !is_subagent && affects_thread_metadata(event) {
		cx.emit(ViewEvent{ kind: 'root_thread_updated', session_id: session_id.clone() })
	}
	match event.kind {
		.activity_confirmed_idle {
			if !is_subagent { view.send_queued_after_confirmed_idle(mut window, mut cx) }
		}
		.status_changed {
			if active := view.thread_view(session_id.clone()) {
				active.operation('thread_view.sync_reported_activity', {}, mut cx)
				active.operation('thread_view.sync_generating_indicator', {}, mut cx)
			}
		}
		.submission_updated {
			if mut active := view.thread_view(session_id.clone()) {
				if acp_thread.latest_submission_id() == ?u64(event.submission_id) {
					active.current_submission = event.submission_id
				}
				active.operation('thread_view.sync_submission_reveal', {
					'submission_id': event.submission_id.str()
				}, mut cx)
				cx.notify()
			}
		}
		.new_entry {
			if acp_thread.entries.len == 0 {
				cx.log_error('NewEntry arrived with an empty thread')
				return
			}
			index := acp_thread.entries.len - 1
			if mut active := view.thread_view(session_id.clone()) {
				active.operation('entry_view_state.sync_entry', {
					'index': index.str()
				}, mut cx)
				active.operation('list_state.splice_focusable', {
					'start':             index.str()
					'end':               index.str()
					'entry_focus_index': index.str()
				}, mut cx)
				active.list_state.count++
				active.operation('thread_view.sync_elicitation_state_for_entry', {
					'index': index.str()
				}, mut cx)
				active.operation('thread_view.sync_editor_mode', {}, mut cx)
				active.operation('thread_view.sync_generating_indicator', {}, mut cx)
			}
		}
		.entry_updated {
			if mut active := view.thread_view(session_id.clone()) {
				active.operation('entry_view_state.sync_entry', {
					'index': event.index.str()
				}, mut cx)
				active.operation('list_state.remeasure_items', {
					'start': event.index.str()
					'end':   (event.index + 1).str()
				}, mut cx)
				active.list_state.pending_measurements << event.index
				if active.editing_message == ?int(event.index) && !(active.can_edit_user_messages[event.index] or { false }) {
					active.editing_message = none
					cx.notify()
				}
				active.operation('thread_view.sync_elicitation_state_for_entry', {
					'index': event.index.str()
				}, mut cx)
				active.operation('thread_view.auto_expand_streaming_thought', {}, mut cx)
				active.operation('thread_view.sync_generating_indicator', {}, mut cx)
			}
		}
		.entries_removed {
			if mut active := view.thread_view(session_id.clone()) {
				active.operation('entry_view_state.remove', {
					'start': event.index.str()
					'end':   event.end_index.str()
				}, mut cx)
				active.operation('list_state.splice', {
					'start': event.index.str()
					'end':   event.end_index.str()
					'count': '0'
				}, mut cx)
				removed := event.end_index - event.index
				active.list_state.count = if removed < active.list_state.count {
					active.list_state.count - removed
				} else {
					0
				}
				active.operation('thread_view.sync_editor_mode', {}, mut cx)
			}
		}
		.subagent_spawned {
			if subagent := acp_thread.subagent(event.id.clone()) {
				view.add_subagent_thread_view(subagent, mut window, mut cx)
			}
		}
		// The parent's card and permission rows read the association; the notify below
		// redraws them.
		.subagent_association_updated {}
		.tool_authorization_requested {
			view.notify_with_sound('Waiting for tool confirmation', 'info', mut window, mut cx)
		}
		.tool_authorization_received {}
		.elicitation_requested {
			view.notify_with_sound('Waiting for input', 'info', mut window, mut cx)
		}
		.elicitation_responded {}
		.retry {
			if mut active := view.thread_view(session_id.clone()) {
				active.thread_retry_status = event.retry_status.clone()
			}
		}
		.stopped {
			if acp_thread.uses_reported_activity() {
				if active := view.thread_view(session_id.clone()) {
					active.report_activity_completion(event.stop_reason, event.activity_duration, mut cx)
				}
			}
			if acp_thread.activity_generation() != event.activity_generation || acp_thread.foreground_activity() != .idle {
				return
			}
			if mut active := view.thread_view(session_id.clone()) {
				if acp_thread.status() != .generating {
					if acp_thread.uses_reported_activity() {
						active.operation('thread_view.sync_follow_agent_state', {}, mut cx)
					}
					active.thread_retry_status = none
					active.operation('thread_view.clear_auto_expand_tracking', {}, mut cx)
					if active.list_state.follow_tail {
						active.operation('list_state.scroll_to_end', {}, mut cx)
					}
				}
				active.operation('thread_view.sync_generating_indicator', {}, mut cx)
			}
			if is_subagent && event.stop_reason == ?acpthread.AcpStopReason(.end_turn) {
				if mut active := view.thread_view(session_id.clone()) {
					active.thread.mark_as_subagent_output(mut cx.acp)
				}
			}
			if acp_thread.uses_reported_activity() {
				if reason := event.stop_reason {
					if reason in [.max_tokens, .refusal, .error] {
						if mut active := view.thread_view(session_id.clone()) {
							active.message_queue.pause()
							mut failure := ThreadError{ kind: .refusal }
							if reason == .max_tokens {
								failure = ThreadError{ kind: .max_output_tokens }
							}
							if reason == .error {
								failure = stop_error(acp_thread, event, &cx)
							}
							active.apply_thread_error(failure, mut cx)
						}
						if !is_subagent {
							message := match reason {
								.max_tokens { 'Agent stopped at the output token limit' }
								.refusal { 'Agent refused to respond to this request' }
								else { 'Agent stopped because of an error' }
							}
							view.notify_with_sound(message, 'warning', mut window, mut cx)
						}
						return
					}
				}
			}
			if is_subagent { return }
			sent_queued_message := view.send_queued_after_confirmed_idle(mut window, mut cx)
			// Skip notifying when a queued message was just auto-sent: the agent
			// is not actually idle and a notification here would fire just before the
			// next turn starts.
			if !sent_queued_message {
				message := if acp_thread.used_tools_since_last_user_message() {
					'Finished running tools'
				} else {
					'New message'
				}
				view.notify_with_sound(message, 'zed_assistant', mut window, mut cx)
			}
		}
		.refusal {
			if mut active := view.thread_view(session_id.clone()) {
				active.apply_thread_error(ThreadError{ kind: .refusal }, mut cx)
				active.thread_retry_status = none
			}
			if !is_subagent {
				model_or_agent_name := view.current_model_name(&cx)
				view.notify_with_sound('${model_or_agent_name} refused to respond to this request', 'warning', mut window, mut cx)
			}
		}
		.error {
			if mut active := view.thread_view(session_id.clone()) {
				if acp_thread.status() != .generating {
					active.thread_retry_status = none
					if active.list_state.follow_tail {
						active.operation('list_state.scroll_to_end', {}, mut cx)
					}
				}
				active.operation('thread_view.sync_generating_indicator', {}, mut cx)
			}
			if !is_subagent {
				view.notify_with_sound('Agent stopped due to an error', 'warning', mut window, mut cx)
			}
		}
		.connection_lost {
			view.handle_load_error(acpthread.LoadError{ kind: .other, message: 'Agent connection lost. Reconnect to restore the conversation.' }, mut window, mut cx)
		}
		.load_error {
			if mut active := view.thread_view(session_id.clone()) {
				active.thread.handle_connection_lost(mut cx.acp)
			}
			if root := view.root_thread_view() {
				if window.is_focused(root.message_editor.focus_handle) {
					window.focus(view.focus_handle.clone(), mut cx)
				}
			}
			view.set_server_state(ServerState{ kind: .load_error, error: event.load_error.clone() }, mut cx)
		}
		.title_updated {
			title := view.title_override(&cx) or { acp_thread.title() or { default_thread_title } }
			if active := view.thread_view(session_id.clone()) {
				active.operation('thread_view.sync_title_editor', {
					'title': title
				}, mut cx)
			}
			cx.notify()
		}
		.prompt_capabilities_updated {
			if mut active := view.thread_view(session_id.clone()) {
				active.session_capabilities.prompt_capabilities = acp_thread.prompt_capabilities.clone()
			}
		}
		.token_usage_updated {
			if active := view.thread_view(session_id.clone()) {
				active.operation('thread_view.update_turn_tokens', {
					'kind':                event.output_tokens.kind.str()
					'activity_generation': event.output_tokens.activity_generation.str()
					'output_tokens':       event.output_tokens.output_tokens.str()
				}, mut cx)
			}
		}
		.available_commands_updated {
			if mut active := view.thread_view(session_id.clone()) {
				mut skills := []AvailableSkill{}
				if connection := view.as_native_connection(&cx) {
					skills = native_available_skills(connection, session_id.clone(), &cx)
				}
				agent_display_name := view.agent_server_store.display_names[view.agent.id] or { view.agent.id.clone() }
				active.session_capabilities.available_commands = event.commands.clone()
				active.session_capabilities.available_skills = skills
				new_placeholder := placeholder_text(agent_display_name, active.session_capabilities.has_slash_completions())
				active.message_editor.placeholder = new_placeholder.clone()
				active.operation('message_editor.set_placeholder_text', {
					'text': new_placeholder
				}, mut cx)
			}
		}
		.mode_updated {
			// The connection keeps track of the mode
			cx.notify()
		}
		.config_options_updated {
			// The watch task in ConfigOptionsView handles rebuilding selectors
			cx.notify()
		}
		.working_directories_updated { cx.notify() }
		.notices_updated {
			if _ := view.thread_view(session_id.clone()) { cx.notify() }
		}
		.prompt_updated {
			if !is_subagent && acp_thread.is_draft_thread() {
				view.schedule_draft_prompt_persist(mut cx)
			}
			cx.notify()
		}
	}
	cx.notify()
}

// conversation_view.rs:2482
pub fn (mut view ConversationView) schedule_draft_prompt_persist(mut cx ViewContext) {
	if previous := view.draft_prompt_persist_task {
		cx.effect(HostEffect{
			kind:    'task.cancel'
			payload: {
				'task_id': previous.id.clone()
			}
		})
	}
	task := new_view_task('persist_draft')
	view.draft_prompt_persist_task = task.clone()
	cx.effect(HostEffect{
		kind:    'timer.draft_prompt_persist'
		payload: {
			'task_id':     task.id.clone()
			'thread_id':   view.thread_id.clone()
			'delay_ms':    draft_prompt_persist_debounce_ms.str()
			'deadline_ms': (cx.now_ms + draft_prompt_persist_debounce_ms).str()
		}
	})
}

pub fn (mut view ConversationView) complete_draft_prompt_delay(task_id string, mut cx ViewContext) {
	current := view.draft_prompt_persist_task or { return }
	if current.id != task_id || current.cancelled || current.kind != 'persist_draft' { return }
	acp_thread := view.root_thread(&cx) or {
		view.draft_prompt_persist_task = none
		return
	}
	if !acp_thread.is_draft_thread() {
		view.draft_prompt_persist_task = none
		return
	}
	snapshot := acp_thread.draft_prompt() or { []acpthread.AcpContentBlock{} }
	operation := if snapshot.len == 0 {
		'draft_prompt_store.delete'
	} else {
		'draft_prompt_store.write'
	}
	mut pending := current.clone()
	pending.kind = 'persisting_draft'
	view.draft_prompt_persist_task = pending
	cx.effect(HostEffect{
		kind:    operation
		content: snapshot
		payload: {
			'thread_id': view.thread_id.clone()
			'task_id':   task_id
		}
	})
}

pub fn (mut view ConversationView) complete_draft_prompt_persist(task_id string, failure ?string, mut cx ViewContext) {
	current := view.draft_prompt_persist_task or { return }
	if current.id != task_id || current.cancelled || current.kind != 'persisting_draft' { return }
	if message := failure { cx.log_error(message.clone()) }
	view.draft_prompt_persist_task = none
}
