// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub fn (environment &NativeThreadEnvironment) create_subagent_thread(label string, model_id ?string, mut cx NativeContext) !NativeSubagentHandle {
	mut agent := agent_handle(cx, environment.agent_id)!
	mut selection := ?LanguageModelSelection(none)
	if requested := model_id {
		agent.models.model_from_id(requested) or { return error('Model ${requested} is unavailable. Call list_agents_and_models to inspect available models.') }
		selection = subagent_model_id_to_selection(requested, cx)
	}
	parent := agent.sessions[environment.session_id] or { return error('Parent thread no longer exists') }
	depth := parent.thread.depth
	if depth >= maximum_subagent_depth {
		return error('Maximum subagent depth (${maximum_subagent_depth}) reached')
	}
	if selection == none {
		if configured := cx.protocol_host.subagent_model { selection = configured.clone() }
	}
	entity_id := cx.allocate_id()
	session_id := 'native-subagent-${entity_id}'
	mut child := ThreadState{
		id:                        session_id.clone()
		session_id:                session_id.clone()
		entity_id:                 entity_id
		project_id:                parent.project_id
		parent_thread_id:          environment.session_id.clone()
		title:                     label.clone()
		is_subagent:               true
		depth:                     depth + 1
		model:                     protocol_optional_model(parent.thread.model)
		model_selection:           protocol_optional_selection(parent.thread.model_selection)
		thinking_enabled:          parent.thread.thinking_enabled
		thinking_effort:           protocol_optional_string(parent.thread.thinking_effort)
		speed:                     protocol_optional_string(parent.thread.speed)
		auto_compaction_enabled:   parent.thread.auto_compaction_enabled
		action_log_id:             cx.allocate_id()
		prompt_capabilities_id:    parent.thread.prompt_capabilities_id
		skill_resolver_project_id: parent.thread.skill_resolver_project_id
	}
	if chosen := selection {
		child.model_selection = chosen.clone()
		child.model = agent.models.model_from_id('${chosen.provider}/${chosen.model}')
		child.thinking_enabled = chosen.enable_thinking
		child.thinking_effort = protocol_optional_string(chosen.effort)
		child.speed = protocol_optional_string(chosen.speed)
	}
	// Thread::new_subagent links project context, server registry, templates and
	// action logs while starting a fresh message history; these are host entities.
	cx.request(HostRequest{
		agent_id:   agent.id
		project_id: parent.project_id
		session_id: session_id.clone()
		kind:       'new_subagent_thread'
		payload:    {
			'parent_session_id':    environment.session_id.clone()
			'parent_action_log_id': parent.thread.action_log_id.str()
			'action_log_id':        child.action_log_id.str()
			'templates_id':         agent.templates.id.str()
			'depth':                child.depth.str()
		}
	})
	agent.register_session(child, parent.project_id, mut cx)
	mut updated_parent := agent.sessions[environment.session_id] or { return error('parent session not found') }
	if !updated_parent.acp_thread.live { return error('Parent thread no longer exists') }
	updated_parent.acp_thread.subagent_ids << session_id.clone()
	updated_parent.thread.subagent_ids << session_id.clone()
	agent.sessions[environment.session_id] = updated_parent.clone()
	cx.emit(NativeEvent{
		agent_id:   agent.id
		session_id: environment.session_id.clone()
		thread_id:  session_id.clone()
		kind:       'Subagent Started'
		payload:    {
			'depth':      (depth + 1).str()
			'is_resumed': 'false'
		}
	})
	return environment.prompt_subagent(session_id, mut cx)
}

pub fn (environment &NativeThreadEnvironment) resume_subagent_thread(session_id string, mut cx NativeContext) !NativeSubagentHandle {
	agent := agent_handle(cx, environment.agent_id)!
	child := agent.sessions[session_id] or { return error('No subagent session found with id ${session_id}') }
	if !child.acp_thread.live { return error('Subagent session ${session_id} was released') }
	if environment.session_id in agent.sessions {
		cx.emit(NativeEvent{
			agent_id:   agent.id
			session_id: environment.session_id.clone()
			thread_id:  session_id.clone()
			kind:       'Subagent Started'
			payload:    {
				'depth':      child.thread.depth.str()
				'is_resumed': 'true'
			}
		})
	}
	// Resuming never re-registers the child as owned by another parent.
	return environment.prompt_subagent(session_id, mut cx)
}

pub fn (environment &NativeThreadEnvironment) prompt_subagent(session_id string, mut cx NativeContext) !NativeSubagentHandle {
	agent := agent_handle(cx, environment.agent_id)!
	if environment.session_id !in agent.sessions { return error('Parent thread no longer exists') }
	return NativeSubagentHandle.new_handle(environment.agent_id, session_id, environment.session_id, mut cx)
}

pub fn (environment &NativeThreadEnvironment) create_subagent(label string, model_id ?string, mut cx NativeContext) !NativeSubagentHandle {
	return environment.create_subagent_thread(label, model_id, mut cx)
}

pub fn (environment &NativeThreadEnvironment) resume_subagent(session_id string, mut cx NativeContext) !NativeSubagentHandle {
	return environment.resume_subagent_thread(session_id, mut cx)
}

// Implemented by the UI layer to let agent tools create sibling threads that
// appear in the agent panel. The panel installs and maintains the host on the
// native agent. A torn-down UI reports a clear error on its first request.
pub struct SiblingThreadHost {
pub:
	id u64
}

pub fn (host SiblingThreadHost) create_sibling_thread(agent_id u64, request SiblingThreadRequest, mut cx NativeContext) TaskHandle {
	if snapshot := cx.protocol_host.sibling_hosts[host.id] {
		if message := snapshot.error { return cx.failed_task(message) }
		if !snapshot.alive { return cx.failed_task('Sibling-thread host UI has been released') }
	}
	task := cx.pending_task()
	cx.request(HostRequest{
		id:       task.id
		agent_id: agent_id
		kind:     'create_sibling_thread'
		content:  request.prompt.clone()
		payload:  {
			'host_id':  host.id.str()
			'agent_id': request.agent_id.clone()
			'model_id': request.model_id or { '' }
			'title':    request.title or { '' }
		}
	})
	return task
}

pub fn (host SiblingThreadHost) list_available_agents(cx &NativeContext) !AvailableAgents {
	snapshot := cx.protocol_host.sibling_hosts[host.id] or { return error('Sibling-thread host has not supplied its available agents') }
	if message := snapshot.error { return error(message) }
	if !snapshot.alive { return error('Sibling-thread host UI has been released') }
	return snapshot.agents.clone()
}

pub fn (environment &NativeThreadEnvironment) create_sibling_thread(request SiblingThreadRequest, mut cx NativeContext) TaskHandle {
	agent := agent_handle(cx, environment.agent_id) or { return cx.failed_task(err.msg()) }
	host_id := agent.sibling_thread_host or { return cx.failed_task("No sibling-thread host is registered. This usually means the agent panel hasn't been initialized in this workspace.") }
	return SiblingThreadHost{ id: host_id }.create_sibling_thread(agent.id, request, mut cx)
}

pub fn (environment &NativeThreadEnvironment) list_available_agents(cx &NativeContext) !AvailableAgents {
	agent := agent_handle(cx, environment.agent_id)!
	if host_id := agent.sibling_thread_host {
		return SiblingThreadHost{ id: host_id }.list_available_agents(cx)
	}
	return AvailableAgents{ agents: [available_native_agent(cx)] }
}

pub fn (mut agent NativeAgent) complete_sibling_thread(task_id u64, info SiblingThreadInfo, failure ?string, mut cx NativeContext) {
	mut task := cx.task(task_id) or { return }
	if task.state != .pending { return }
	if message := failure {
		task.state = .failed
		task.error = message.clone()
	} else {
		task.state = .succeeded
		task.session_id = info.session_id.clone()
		agent.protocol.sibling_results[task_id] = info.clone()
	}
	cx.complete_task(task)
}

fn protocol_optional_model(model ?LanguageModel) ?LanguageModel {
	if value := model { return value.clone() }
	return none
}

fn protocol_optional_selection(selection ?LanguageModelSelection) ?LanguageModelSelection {
	if value := selection { return value.clone() }
	return none
}

pub struct SubagentLeaseRelease implements IClone {
pub mut:
	agent_id   u64
	session_id string
}

__global (
	protocol_subagent_owners        = map[u64]int{}
	protocol_subagent_release_queue = []SubagentLeaseRelease{}
)

pub fn NativeSubagentHandle.new_handle(agent_id u64, session_id string, parent_session_id string, mut cx NativeContext) !NativeSubagentHandle {
	mut agent := agent_handle(cx, agent_id)!
	mut child := agent.sessions[session_id] or { return error('Subagent session not found') }
	child.acp_thread.retained_by_tasks++
	agent.sessions[session_id] = child.clone()
	lease_id := cx.allocate_id()
	protocol_subagent_owners[lease_id] = 1
	return NativeSubagentHandle{ agent_id: agent_id, session_id: session_id.clone(), parent_session_id: parent_session_id.clone(), lease_id: lease_id, active: true }
}

pub fn (handle &NativeSubagentHandle) share() NativeSubagentHandle {
	if handle.active { protocol_subagent_owners[handle.lease_id]++ }
	return NativeSubagentHandle{ agent_id: handle.agent_id, session_id: handle.session_id.clone(), parent_session_id: handle.parent_session_id.clone(), lease_id: handle.lease_id, active: handle.active }
}

fn (mut handle NativeSubagentHandle) drop() {
	if !handle.active { return }
	remaining := (protocol_subagent_owners[handle.lease_id] or { 0 }) - 1
	if remaining <= 0 {
		protocol_subagent_owners.delete(handle.lease_id)
		protocol_subagent_release_queue << SubagentLeaseRelease{ agent_id: handle.agent_id, session_id: handle.session_id.clone() }
	} else {
		protocol_subagent_owners[handle.lease_id] = remaining
	}
	handle.active = false
}

pub fn (handle &NativeSubagentHandle) id() string { return handle.session_id.clone() }

pub fn (handle &NativeSubagentHandle) num_entries(cx &NativeContext) int {
	agent := agent_handle(cx, handle.agent_id) or { return 0 }
	session := agent.sessions[handle.session_id] or { return 0 }
	return session.acp_thread.entries.len
}

pub fn (handle &NativeSubagentHandle) send(message string, mut cx NativeContext) TaskHandle {
	mut agent := agent_handle(cx, handle.agent_id) or { return cx.failed_task(err.msg()) }
	child := agent.sessions[handle.session_id] or { return cx.failed_task('Subagent session not found') }
	if mut parent := agent.sessions[handle.parent_session_id] {
		if handle.session_id !in parent.thread.running_subagents {
			parent.thread.running_subagents << handle.session_id.clone()
		}
		agent.sessions[handle.parent_session_id] = parent.clone()
	}
	mut completion := TaskHandle{}
	if cx.protocol_host.non_native_sessions[handle.session_id] or { false } {
		completion = cx.failed_task('Subagent connection is not native')
	} else {
		completion = NativeAgentConnection{ agent_id: handle.agent_id }.send_and_wait_for_completion(handle.session_id, [ContentBlock{ kind: .text, text: message.clone() }], mut cx)
	}
	task := cx.pending_task()
	agent.protocol.subagent_runs[task.id] = SubagentRun{ task_id: task.id, completion_id: completion.id, session_id: handle.session_id.clone(), parent_session_id: handle.parent_session_id.clone(), ratio_before_prompt: child.thread.latest_token_ratio }
	cx.request(HostRequest{
		agent_id:   agent.id
		session_id: handle.session_id.clone()
		kind:       'subscribe_subagent_token_usage'
		payload:    {
			'run_id': task.id.str()
		}
	})
	agent.poll_subagent_runs(mut cx)
	return cx.task(task.id) or { task.clone() }
}

pub fn (mut agent NativeAgent) subagent_token_usage_changed(session_id string, ratio int, mut cx NativeContext) {
	mut child := agent.sessions[session_id] or { return }
	child.thread.latest_token_ratio = ratio
	agent.sessions[session_id] = child.clone()
	ids := agent.protocol.subagent_runs.keys()
	for id in ids {
		mut run := agent.protocol.subagent_runs[id] or { continue }
		if run.session_id == session_id && !child.thread.auto_compaction_enabled && ratio > run.ratio_before_prompt && !run.token_limit_reached {
			run.token_limit_reached = true
			agent.protocol.subagent_runs[id] = run.clone()
		}
	}
	agent.poll_subagent_runs(mut cx)
}

pub fn (mut agent NativeAgent) poll_subagent_runs(mut cx NativeContext) {
	if agent.protocol.subagent_polling { return }
	agent.protocol.subagent_polling = true
	defer { agent.protocol.subagent_polling = false }
	ids := agent.protocol.subagent_runs.keys()
	for id in ids {
		mut run := agent.protocol.subagent_runs[id] or { continue }
		completion := cx.task(run.completion_id) or { continue }
		// select_biased! checks a completed model task before a token-limit event.
		if completion.state == .pending {
			if run.token_limit_reached && !run.stopped_at_context_limit && !run.waiting_for_completed_turn {
				child := agent.sessions[run.session_id] or { continue }
				if child.thread.turn_complete {
					run.waiting_for_completed_turn = true
				} else {
					run.stopped_at_context_limit = true
					cancellation := agent.request_cancel_session(run.session_id, mut cx)
					run.cancellation_id = cancellation.id
				}
				agent.protocol.subagent_runs[id] = run.clone()
			}
			continue
		}
		if run.stopped_at_context_limit && run.cancellation_id != 0 {
			cancellation := cx.task(run.cancellation_id) or { continue }
			if cancellation.state == .pending { continue }
		}
		// The model reports its own idle state before the parent's tool verdict.
		agent.finish_subagent_run(run, completion, mut cx)
	}
}

fn (mut agent NativeAgent) finish_subagent_run(run SubagentRun, completion TaskHandle, mut cx NativeContext) {
	mut result := cx.task(run.task_id) or { return }
	mut child := agent.sessions[run.session_id] or { return }
	mut response_reason := ''
	mut discard_partial := false
	mut failure := ?string(none)
	if run.stopped_at_context_limit {
		if message := completion.error { cx.errors << message.clone() }
		failure = 'The agent is nearing the end of its context window and has been stopped. You can prompt the thread again to have the agent wrap up or hand off its work.'
	} else if completion.state == .failed {
		failure = completion.error or { 'Native agent stopped with an error' }
	} else {
		response_reason = completion.stop_reason.clone()
		if completion.state == .cancelled && response_reason == '' { response_reason = 'cancelled' }
		discard_partial = response_reason in ['cancelled', 'refusal']
		match response_reason {
			'cancelled' { failure = 'User canceled' }
			'max_tokens' { failure = 'The agent reached the maximum number of tokens.' }
			'max_turn_requests' {
				failure = 'The agent reached the maximum number of allowed requests between user turns. Try prompting again.'
			}
			'refusal' { failure = 'The agent refused to process that prompt. Try again.' }
			'error' { failure = completion.error or { 'Native agent stopped with an error' } }
			'end_turn' {
				mut text := []string{}
				if child.thread.messages.len > 0 {
					last := child.thread.messages[child.thread.messages.len - 1]
					if last.role == .assistant {
						for block in last.content {
							if block.kind == .text { text << block.text.clone() }
						}
					}
				}
				result.text = text.join('\n\n')
				if result.text == '' { failure = 'No response from subagent' }
			}
			else { failure = 'Native subagent returned an unsupported stop reason' }
		}
	}
	if mut parent := agent.sessions[run.parent_session_id] {
		parent.thread.running_subagents = parent.thread.running_subagents.filter(it != run.session_id)
		agent.sessions[run.parent_session_id] = parent.clone()
	}
	if message := failure {
		mut final_error := message.clone()
		if !discard_partial {
			partial := protocol_subagent_partial_output(child.thread)
			if partial != '' {
				final_error += '\n\nPartial subagent output (last 3 messages, up to 4096 characters each):\n\n${partial}'
			}
		}
		result.error = final_error.clone()
		result.state = .failed
	} else {
		result.state = .succeeded
	}
	// The model's idle state only records its stop reason. The outcome below is
	// the parent's tool-call verdict, keeping the subagent cards consistent.
	mut verdict := response_reason.clone()
	if !(result.state == .succeeded && verdict != '') && !(result.state == .failed && verdict in [
		'cancelled',
		'max_tokens',
		'max_turn_requests',
		'refusal',
	]) {
		verdict = 'error'
	}
	mut verdict_error := ?string(none)
	if verdict == 'error' {
		verdict_error = protocol_task_error(result, 'The subagent stopped without a reason')
	}
	result.stop_reason = verdict.clone()
	outcome := SubagentOutcome{ entry_count: child.acp_thread.entries.len, stop_reason: verdict.clone(), error: protocol_optional_string(verdict_error) }
	if child.thread.is_subagent {
		last := child.thread.subagent_outcomes.len - 1
		if last >= 0 && child.thread.subagent_outcomes[last].entry_count == outcome.entry_count {
			child.thread.subagent_outcomes[last] = outcome.clone()
		} else {
			child.thread.subagent_outcomes << outcome.clone()
		}
	}
	last_acp := child.acp_thread.subagent_outcomes.len - 1
	if last_acp >= 0 && child.acp_thread.subagent_outcomes[last_acp].entry_count == outcome.entry_count {
		child.acp_thread.subagent_outcomes[last_acp] = outcome.clone()
	} else {
		child.acp_thread.subagent_outcomes << outcome.clone()
	}
	if state_error := cx.execution_host.acp_errors['set_session_state'] {
		cx.errors << state_error.clone()
	} else {
		child.acp_thread.state = 'idle'
		child.acp_thread.stop_reason = verdict.clone()
		cx.execution_request(ExecutionRequest{ operation: .set_session_state, agent_id: agent.id, session_id: run.session_id.clone(), text: 'idle', payload: {
			'stop_reason': verdict.clone()
			'error':       protocol_task_error(result, '')
		} })
	}
	agent.sessions[run.session_id] = child.clone()
	cx.emit(NativeEvent{
		agent_id:   agent.id
		session_id: run.session_id.clone()
		kind:       'subagent_outcome'
		text:       protocol_task_error(result, '')
		payload:    {
			'stop_reason': verdict.clone()
			'entry_count': outcome.entry_count.str()
		}
	})
	cx.request(HostRequest{
		agent_id:   agent.id
		session_id: run.session_id.clone()
		kind:       'unsubscribe_subagent_token_usage'
		payload:    {
			'run_id': run.task_id.str()
		}
	})
	cx.complete_task(result)
	agent.protocol.subagent_runs.delete(run.task_id)
}

fn protocol_subagent_partial_output(state &ThreadState) string {
	if state.subagent_partial_output != '' { return state.subagent_partial_output.clone() }
	mut messages := []string{}
	mut user_index := -1
	for index, message in state.messages { if message.role == .user { user_index = index } }
	if user_index < 0 { return '' }
	for message in state.messages[user_index + 1..] {
		if message.role != .assistant { continue }
		mut text := []string{}
		for block in message.content { if block.kind == .text { text << block.text.clone() } }
		joined := text.join('')
		if joined != '' {
			runes := joined.runes()
			messages << if runes.len > 4096 {
				runes[runes.len - 4096..].string()
			} else {
				joined.clone()
			}
		}
	}
	start := if messages.len > 3 { messages.len - 3 } else { 0 }
	return messages[start..].join('\n\n')
}

fn protocol_task_error(task &TaskHandle, fallback string) string {
	if message := task.error { return message.clone() }
	return fallback.clone()
}
