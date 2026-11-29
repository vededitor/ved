// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub const follow_up_permission_denied_option_id = 'follow_up_permission_denied'

// Deliver a typed slice of an external Thread event stream. The task remains
// pending until Stop, an error, or channel closure; adapters may deliver any
// number of slices without collapsing asynchronous ordering into one call.
pub fn (mut agent NativeAgent) handle_thread_events(stream_id u64, events []ThreadEvent, closed bool,
	mut cx NativeContext) TaskHandle {
	saved := agent.execution.streams[stream_id] or { return cx.failed_task('Native event stream not found') }
	if saved.finished { return cx.task(saved.task.id) or { saved.task.clone() } }
	mut stream := saved.clone()
	stream.events << events.clone()
	stream.closed = stream.closed || closed
	agent.execution.streams[stream_id] = stream.clone()
	agent.poll_thread_stream(stream_id, mut cx)
	agent.poll_execution(mut cx)
	return cx.task(saved.task.id) or { saved.task.clone() }
}

fn (mut agent NativeAgent) poll_thread_stream(stream_id u64, mut cx NativeContext) {
	saved := agent.execution.streams[stream_id] or { return }
	if saved.finished { return }
	mut stream := saved.clone()
	// Handle the response stream and forward it to session.acp_thread.
	for event in stream.events {
		cx.logs << 'Received completion event: ${event.kind}'
		if event.kind == .stream_error {
			message := event.error or { event.text.clone() }
			cx.errors << 'Error in model response stream: ${message}'
			agent.finish_thread_stream(stream_id, '', message, mut cx)
			return
		}
		if event.kind == .stop {
			cx.logs << 'Assistant message complete: ${event.stop_reason}'
			agent.finish_thread_stream(stream_id, event.stop_reason, none, mut cx)
			return
		}
		agent.forward_thread_event(&stream, event, mut cx) or {
			agent.finish_thread_stream(stream_id, '', err.msg(), mut cx)
			return
		}
	}
	stream.events.clear()
	agent.execution.streams[stream_id] = stream.clone()
	if stream.closed {
		cx.logs << 'Response stream completed'
		agent.finish_thread_stream(stream_id, 'end_turn', none, mut cx)
	}
}

fn (mut agent NativeAgent) finish_thread_stream(stream_id u64, reason string, failure ?string, mut cx NativeContext) {
	saved := agent.execution.streams[stream_id] or { return }
	mut stream := saved.clone()
	stream.finished = true
	stream.events.clear()
	agent.execution.streams[stream_id] = stream.clone()
	if saved_session := agent.sessions[stream.session_id] {
		mut session := saved_session.clone()
		session.thread.turn_complete = true
		session.thread.streaming = false
		agent.sessions[stream.session_id] = session.clone()
	}
	agent.complete_execution_task(stream.task, reason, failure, mut cx)
}

fn (mut agent NativeAgent) forward_thread_event(stream &ExecutionStream, event ThreadEvent, mut cx NativeContext) ! {
	saved := agent.sessions[stream.session_id] or { return error('Session was released') }
	if !saved.acp_thread.live || saved.acp_thread.entity_id != stream.acp_entity_id {
		return error('Session was released')
	}
	session_id := stream.session_id.clone()
	match event.kind {
		.user_message {
			agent.upsert_acp_user(session_id, event.message_id, event.content, mut cx)!
		}
		.agent_text, .agent_thinking {
			agent.push_acp_entry(session_id, ThreadEntry{
				kind:     'assistant'
				text:     event.text.clone()
				content:  [ContentBlock{ kind: .text, text: event.text.clone() }]
				thinking: event.kind == .agent_thinking
			}, mut cx)!
		}
		.tool_call_authorization {
			if failure := cx.execution_host.acp_errors['request_permission'] {
				return error(failure)
			}
			request_id := cx.execution_request(ExecutionRequest{
				operation:    .request_permission
				agent_id:     agent.id
				session_id:   session_id.clone()
				tool_call_id: event.tool_call_id.clone()
				text:         event.authorization_kind.clone()
				payload:      event.payload.clone()
				options:      event.options.clone()
			})
			mut session := saved.clone()
			session.acp_thread.permissions[request_id] = PendingAuthorization{
				id:           request_id
				response_id:  event.request_id
				tool_call_id: event.tool_call_id.clone()
				options:      event.options.clone()
				kind:         event.authorization_kind.clone()
			}
			agent.sessions[session_id] = session.clone()
			agent.handle_acp_action_event(session_id, 'tool_authorization_requested', mut cx)
		}
		.tool_call_authorization_resolved {
			mut session := saved.clone()
			for i, entry in session.acp_thread.entries {
				if entry.tool_call_id == event.tool_call_id {
					session.acp_thread.entries[i].payload['authorization'] = event.outcome.clone()
				}
			}
			agent.sessions[session_id] = session.clone()
			cx.emit(NativeEvent{
				kind:       'authorize_tool_call'
				agent_id:   agent.id
				session_id: session_id.clone()
				text:       event.tool_call_id.clone()
				payload:    {
					'outcome': event.outcome.clone()
				}
			})
		}
		.elicitation {
			if failure := cx.execution_host.acp_errors['request_elicitation'] {
				cx.errors << 'Failed to request elicitation: ${failure}'
				// Resolve the tool's pending request even when a form cannot render,
				// so the tool never hangs waiting for an impossible response.
				cx.execution_request(ExecutionRequest{
					operation:  .elicitation_response
					agent_id:   agent.id
					session_id: session_id.clone()
					text:       'cancel'
					payload:    {
						'response_id': event.request_id.str()
					}
				})
			} else {
				request_id := cx.execution_request(ExecutionRequest{
					operation:    .request_elicitation
					agent_id:     agent.id
					session_id:   session_id.clone()
					tool_call_id: event.tool_call_id.clone()
					text:         event.text.clone()
					payload:      {
						'schema': event.schema.clone()
						'mode':   'form'
					}
				})
				mut session := saved.clone()
				session.acp_thread.elicitations[request_id] = PendingElicitation{
					id:           request_id
					response_id:  event.request_id
					tool_call_id: event.tool_call_id.clone()
					message:      event.text.clone()
					schema:       event.schema.clone()
				}
				agent.sessions[session_id] = session.clone()
				agent.handle_acp_action_event(session_id, 'elicitation_requested', mut cx)
			}
		}
		.tool_call_update {
			if failure := cx.execution_host.acp_errors['update_tool_call'] { return error(failure) }
			mut session := saved.clone()
			mut found := false
			for i, entry in session.acp_thread.entries {
				if entry.tool_call_id == event.tool_call_id && entry.kind == 'tool_call' {
					for key, value in event.payload {
						session.acp_thread.entries[i].payload[key] = value.clone()
					}
					if event.text.len > 0 {
						session.acp_thread.entries[i].text = event.text.clone()
					}
					found = true
					break
				}
			}
			if !found {
				session.acp_thread.entries << ThreadEntry{
					kind:         'tool_call'
					tool_call_id: event.tool_call_id.clone()
					text:         event.text.clone()
					payload:      event.payload.clone()
				}
			}
			session.acp_thread.entry_count = session.acp_thread.entries.len
			agent.sessions[session_id] = session.clone()
		}
		.retry {
			if event.refusal_fallback_model && stream.connection {
				agent.models.notify_model_selection_changed()
			}
			cx.emit(NativeEvent{
				kind:       'retry_status'
				agent_id:   agent.id
				session_id: session_id.clone()
				text:       event.text.clone()
				payload:    event.payload.clone()
			})
		}
		.context_compaction {
			agent.push_acp_entry(session_id, ThreadEntry{
				kind:       'context_compaction'
				message_id: event.message_id.clone()
				text:       event.text.clone()
				payload:    event.payload.clone()
			}, mut cx)!
		}
		.context_compaction_update {
			mut session := saved.clone()
			for i, entry in session.acp_thread.entries {
				if entry.kind == 'context_compaction' && (event.message_id.len == 0 || entry.message_id == event.message_id) {
					for key, value in event.payload {
						session.acp_thread.entries[i].payload[key] = value.clone()
					}
					if event.text.len > 0 {
						session.acp_thread.entries[i].text = event.text.clone()
					}
				}
			}
			agent.sessions[session_id] = session.clone()
		}
		.stop, .stream_error {}
	}
	cx.notify(agent.id)
}

pub fn (mut agent NativeAgent) complete_authorization(session_id string, authorization_id u64,
	outcome string, selected_option string, selected_kind string, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	mut session := saved.clone()
	pending := saved.acp_thread.permissions[authorization_id] or { return }
	session.acp_thread.permissions.delete(authorization_id)
	agent.sessions[session_id] = session.clone()
	if outcome == 'cancelled' {
		// Returning from the source detached task drops its oneshot sender.
		// This closes the channel; it does not synthesize a rejection choice.
		if pending.response_id !in cx.execution_host.closed_response_senders {
			cx.execution_host.closed_response_senders << pending.response_id
		}
		cx.execution_request(ExecutionRequest{
			operation:    .drop_permission_response
			agent_id:     agent.id
			session_id:   session_id.clone()
			tool_call_id: pending.tool_call_id.clone()
			payload:      {
				'response_id': pending.response_id.str()
			}
		})
		return
	}
	option := if outcome == 'interrupted_by_follow_up' {
		follow_up_permission_denied_option_id
	} else {
		selected_option
	}
	kind := if outcome == 'interrupted_by_follow_up' { 'reject_once' } else { selected_kind }
	if cx.execution_host.dropped_response_receivers[pending.response_id] {
		cx.errors << 'authorization receiver was dropped'
	} else {
		cx.execution_request(ExecutionRequest{
			operation:    .permission_response
			agent_id:     agent.id
			session_id:   session_id.clone()
			tool_call_id: pending.tool_call_id.clone()
			text:         option.clone()
			payload:      {
				'kind':        kind.clone()
				'response_id': pending.response_id.str()
			}
		})
	}
	agent.handle_acp_action_event(session_id, 'tool_authorization_received', mut cx)
}

pub fn (mut agent NativeAgent) complete_elicitation(session_id string, elicitation_id u64, action string,
	content map[string]string, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	mut session := saved.clone()
	pending := saved.acp_thread.elicitations[elicitation_id] or { return }
	session.acp_thread.elicitations.delete(elicitation_id)
	agent.sessions[session_id] = session.clone()
	if cx.execution_host.dropped_response_receivers[pending.response_id] {
		cx.errors << 'elicitation receiver was dropped'
	} else {
		mut payload := content.clone()
		payload['response_id'] = pending.response_id.str()
		cx.execution_request(ExecutionRequest{
			operation:    .elicitation_response
			agent_id:     agent.id
			session_id:   session_id.clone()
			tool_call_id: pending.tool_call_id.clone()
			text:         action.clone()
			payload:      payload.clone()
		})
	}
	agent.handle_acp_action_event(session_id, 'elicitation_responded', mut cx)
}

fn (mut agent NativeAgent) cancel_local_actions(session_id string, cancellation NativeCancellation, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	if !saved.acp_thread.live {
		cx.errors << 'Session was released'
		return
	}
	outcome := if cancellation == .interrupted_by_follow_up {
		'interrupted_by_follow_up'
	} else {
		'cancelled'
	}
	for authorization_id in saved.acp_thread.permissions.keys() {
		agent.complete_authorization(session_id, authorization_id, outcome, '', '', mut cx)
	}
	for elicitation_id in saved.acp_thread.elicitations.keys() {
		agent.complete_elicitation(session_id, elicitation_id, 'cancel', map[string]string{}, mut cx)
	}
}

// Releasing an ACP entity also releases the UI-side promises observed by the
// detached permission and elicitation responders. Settle their response IDs
// before removing the session, so external tools never retain orphaned waits.
fn (mut agent NativeAgent) release_pending_local_actions(session_id string, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	for authorization_id in saved.acp_thread.permissions.keys() {
		agent.complete_authorization(session_id.clone(), authorization_id, 'cancelled', '', '', mut cx)
	}
	for elicitation_id in saved.acp_thread.elicitations.keys() {
		agent.complete_elicitation(session_id.clone(), elicitation_id, 'cancel', map[string]string{}, mut cx)
	}
}

// The unavailable native Thread module can publish its authoritative snapshot
// separately from ACP events; the bridge preserves entity and session identity.
pub fn (mut agent NativeAgent) apply_thread_snapshot(session_id string, snapshot ThreadState, mut cx NativeContext) ! {
	saved := agent.sessions[session_id] or { return error('Session not found') }
	mut session := saved.clone()
	session.thread = snapshot.clone()
	session.thread.id = session_id.clone()
	session.thread.session_id = session_id.clone()
	session.thread.entity_id = saved.thread.entity_id
	session.thread.project_id = saved.project_id
	agent.sessions[session_id] = session.clone()
	agent.save_thread(session_id, mut cx)
}
