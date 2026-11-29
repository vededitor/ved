// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub fn (session &Session) draft_prompt() ?[]ContentBlock {
	if session.acp_thread.live {
		if draft := session.acp_thread.draft_prompt { return draft.clone() }
	} else {
		if draft := session.thread.draft_prompt { return draft.clone() }
	}
	return none
}

pub fn (session &Session) draft_prompt_revision() ?int {
	if session.acp_thread.live { return session.acp_thread.draft_prompt_revision }
	return none
}

pub fn (session &Session) can_skip_save_while_streaming() bool {
	// Streaming notifies the thread once per chunk, but to_db does not include
	// its streaming message, so these notifications have nothing new to save.
	if !session.thread.streaming { return false }
	if key := session.last_streaming_save_key {
		return key == session.thread.streaming_save_key
			&& session.last_draft_prompt_revision == session.draft_prompt_revision()
	}
	return false
}

pub fn (mut agent NativeAgent) new_session(project_id u64, mut cx NativeContext) !AcpThreadState {
	project := catalog_project(project_id, cx)!
	resolved_project_id := agent.get_or_create_project_state(project, mut cx)
	mut count := 0
	for provider in cx.protocol_host.providers { count += provider.models.len }
	cx.logs << 'Total available models: ${count}'
	mut default_model := ?LanguageModel(none)
	if registry_default := cx.protocol_host.registry_default_model {
		default_model = agent.models.model_from_id(LanguageModels.model_id(registry_default))
	}
	thread_entity_id := cx.allocate_id()
	session_id := 'native-${thread_entity_id}'
	native_thread := ThreadState{
		id:                     session_id.clone()
		session_id:             session_id.clone()
		entity_id:              thread_entity_id
		project_id:             resolved_project_id
		model:                  default_model
		action_log_id:          cx.allocate_id()
		prompt_capabilities_id: cx.allocate_id()
	}
	cx.execution_request(ExecutionRequest{
		operation:  .create_thread
		agent_id:   agent.id
		project_id: resolved_project_id
		session_id: session_id.clone()
	})
	return agent.register_session(native_thread, resolved_project_id, mut cx)
}

pub fn (mut agent NativeAgent) register_session(input ThreadState, project_id u64, mut cx NativeContext) AcpThreadState {
	mut native_thread := input.clone()
	if native_thread.id.len == 0 { native_thread.id = 'native-${cx.allocate_id()}' }
	native_thread.session_id = native_thread.id.clone()
	native_thread.project_id = project_id
	if native_thread.entity_id == 0 { native_thread.entity_id = cx.allocate_id() }
	session_id := native_thread.id.clone()
	mut acp_thread := AcpThreadState{
		entity_id:          cx.allocate_id()
		session_id:         session_id.clone()
		project_id:         project_id
		parent_session_id:  execution_optional_string(native_thread.parent_thread_id)
		title:              execution_optional_string(native_thread.title)
		draft_prompt:       execution_optional_content(native_thread.draft_prompt)
		ui_scroll_position: native_thread.ui_scroll_position
		latest_token_usage: execution_optional_usage(native_thread.latest_token_usage)
	}
	if native_thread.is_subagent {
		// A native subagent's title is the label supplied by its parent.
		acp_thread.is_subagent = true
		acp_thread.subagent_title = execution_optional_string(native_thread.title)
		acp_thread.can_cancel = true
	}
	native_thread.summarization_model = execution_optional_model(cx.protocol_host.registry_thread_summary_model)
	native_thread.default_tools = true
	native_thread.skill_resolver_project_id = project_id
	cx.execution_request(ExecutionRequest{
		operation:  .add_default_tools
		agent_id:   agent.id
		project_id: project_id
		session_id: session_id.clone()
	})
	// The skill resolver reads current project skills at each invocation. SKILL.md
	// changes therefore remain visible without reopening the session.
	cx.execution_request(ExecutionRequest{
		operation:  .add_skill_tool
		agent_id:   agent.id
		project_id: project_id
		session_id: session_id.clone()
		payload:    {
			'resolver': 'current_project_skills'
		}
	})
	subscriptions := ['title_updated', 'token_usage_updated', 'cancellation_requested',
		'thread_observed', 'acp_local_action_event', 'acp_released']
	for subscription in subscriptions {
		cx.execution_request(ExecutionRequest{
			operation:  .subscribe_thread
			agent_id:   agent.id
			session_id: session_id.clone()
			text:       subscription.clone()
		})
	}
	worker_id := cx.allocate_id()
	database_request := cx.execution_request(ExecutionRequest{ operation: .connect_database, agent_id: agent.id, session_id: session_id.clone() })
	agent.execution.save_workers[session_id] = SaveWorker{ id: worker_id, session_id: session_id.clone(), database_request: database_request }
	agent.sessions[session_id] = Session{
		thread:        native_thread.clone()
		acp_thread:    acp_thread.clone()
		project_id:    project_id
		save_worker:   worker_id
		subscriptions: subscriptions.clone()
	}
	agent.update_available_commands_for_project(project_id, mut cx)
	return agent.sessions[session_id].acp_thread.clone()
}

pub fn (mut agent NativeAgent) cancel_session(session_id string, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	mut session := saved.clone()
	session.pending_cancellation++
	mut pending := false
	for _, submission in agent.execution.submissions {
		if submission.session_id == session_id {
			pending = true
			break
		}
	}
	if !pending { cx.logs << 'No pending native submissions to cancel' }
	if current := session.execution {
		mut execution := current.clone()
		if execution.cancellation_sender {
			execution.cancellation_sender = false
			execution.cancellation = NativeCancellation.cancelled
			if done := cx.task(execution.completion.id) {
				if done.state != .pending { cx.logs << 'Native execution already completed' }
			}
			session.execution = execution.clone()
		}
	}
	agent.sessions[session_id] = session.clone()
	agent.poll_execution(mut cx)
}

pub fn (mut agent NativeAgent) request_cancel_session(session_id string, mut cx NativeContext) TaskHandle {
	mut completion := ?TaskHandle(none)
	if session := agent.sessions[session_id] {
		if execution := session.execution { completion = execution.completion.clone() }
	}
	agent.cancel_session(session_id, mut cx)
	if task := completion { return cx.task(task.id) or { task.clone() } }
	return cx.ready_task()
}

pub fn (mut agent NativeAgent) handle_thread_title_updated(session_id string, mut cx NativeContext) {
	session := agent.sessions[session_id] or { return }
	// Reading the title is deferred, as in the source task: a newer title set
	// before this task runs is the one that reaches ACP.
	agent.execution.deferred_titles << DeferredTitle{ session_id: session_id.clone(), thread_entity_id: session.thread.entity_id, acp_entity_id: session.acp_thread.entity_id }
	cx.request(HostRequest{ agent_id: agent.id, session_id: session_id.clone(), kind: 'schedule_native_title_update' })
}

pub fn (mut agent NativeAgent) handle_thread_token_usage_updated(session_id string, usage ?TokenUsage, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	if !saved.acp_thread.live { return }
	mut session := saved.clone()
	session.acp_thread.latest_token_usage = execution_optional_usage(usage)
	agent.sessions[session_id] = session.clone()
	cx.notify(agent.id)
}

// This entry point is the registration-time ACP subscription. Only the five
// action events listed by the Rust match synchronize local action state.
pub fn (mut agent NativeAgent) handle_acp_action_event(session_id string, event string, mut cx NativeContext) {
	if event !in ['tool_authorization_requested', 'tool_authorization_received', 'elicitation_requested',
		'elicitation_responded', 'entries_removed'] {
		return
	}
	saved := agent.sessions[session_id] or { return }
	mut session := saved.clone()
	session.acp_thread.local_action_revision++
	agent.sessions[session_id] = session.clone()
	cx.notify(agent.id)
}

pub fn (mut agent NativeAgent) load_thread(id string, project_id u64, mut cx NativeContext) TaskHandle {
	mut task := cx.pending_task()
	task.thread_id = id.clone()
	task.session_id = id.clone()
	cx.complete_task(task)
	connect_id := cx.execution_request(ExecutionRequest{
		operation:  .connect_database
		agent_id:   agent.id
		session_id: id.clone()
	})
	agent.execution.continuations[task.id] = ExecutionContinuation{
		id:         task.id
		kind:       .load
		task:       task.clone()
		dependency: connect_id
		session_id: id.clone()
		project_id: project_id
	}
	agent.poll_execution(mut cx)
	return cx.task(task.id) or { task.clone() }
}

pub fn (mut agent NativeAgent) open_thread(id string, project_id u64, mut cx NativeContext) TaskHandle {
	if session := agent.sessions[id] {
		if session.acp_thread.live {
			mut task := cx.ready_task()
			task.session_id = id.clone()
			task.thread_id = id.clone()
			cx.complete_task(task)
			return task
		}
		acp_id := session.acp_thread.entity_id
		draft := session.draft_prompt()
		agent.release_session(id, acp_id, draft, mut cx)
	}
	if pending := agent.pending_sessions[id] {
		return cx.task(pending.task.id) or { pending.task.clone() }
	}
	load := agent.load_thread(id, project_id, mut cx)
	mut task := cx.pending_task()
	task.session_id = id.clone()
	task.thread_id = id.clone()
	cx.complete_task(task)
	agent.pending_sessions[id] = PendingSession{ task: task.clone(), load_task: load.clone(), project_id: project_id }
	agent.execution.continuations[task.id] = ExecutionContinuation{
		id:         task.id
		kind:       .open
		task:       task.clone()
		dependency: load.id
		session_id: id.clone()
		project_id: project_id
	}
	agent.poll_execution(mut cx)
	return cx.task(task.id) or { task.clone() }
}

pub fn (mut agent NativeAgent) thread_summary(id string, project_id u64, mut cx NativeContext) TaskHandle {
	opened := agent.open_thread(id, project_id, mut cx)
	mut task := cx.pending_task()
	task.session_id = id.clone()
	task.thread_id = id.clone()
	cx.complete_task(task)
	agent.execution.continuations[task.id] = ExecutionContinuation{
		id:         task.id
		kind:       .summary
		task:       task.clone()
		dependency: opened.id
		session_id: id.clone()
		project_id: project_id
	}
	agent.poll_execution(mut cx)
	return cx.task(task.id) or { task.clone() }
}

pub fn (mut agent NativeAgent) release_session(session_id string, acp_thread_id u64, draft_prompt ?[]ContentBlock, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	if saved.acp_thread.entity_id != acp_thread_id { return }
	if saved.acp_thread.retained_by_tasks > 0 {
		mut session := saved.clone()
		session.acp_thread.release_requested = true
		session.acp_thread.draft_prompt = execution_optional_content(draft_prompt)
		agent.sessions[session_id] = session.clone()
		return
	}
	cx.execution_request(ExecutionRequest{ operation: .cancel_thread, agent_id: agent.id, session_id: session_id.clone() })
	agent.enqueue_save(session_id, draft_prompt, mut cx)
	agent.release_pending_local_actions(session_id.clone(), mut cx)
	project_id := saved.project_id
	if execution := saved.execution {
		if saved.thread.turn_complete {
			agent.cancel_native_preparation(session_id.clone(), &execution, mut cx)
		}
		if result := cx.task(execution.completion.id) {
			if result.state == .pending {
				mut operation := ?TaskHandle(none)
				if task := execution.operation_task { operation = task.clone() }
				agent.execution.released_drivers[execution.driver_id] = ReleasedExecution{ completion: execution.completion.clone(), operation_task: operation, model_started: !saved.thread.turn_complete }
			}
		}
	}
	agent.sessions.delete(session_id)
	if worker := agent.execution.save_workers[session_id] {
		mut detached := worker.clone()
		detached.closed = true
		detached.detached = true
		detached.wake_generation++
		agent.execution.save_workers[session_id] = detached.clone()
	}
	mut remaining := false
	for _, session in agent.sessions {
		if session.project_id == project_id {
			remaining = true
			break
		}
	}
	if !remaining {
		agent.projects.delete(project_id)
		cx.catalog_host.skill_index.remote_global_skills.delete(project_id)
		agent.publish_skill_index(mut cx)
	}
	agent.run_save_worker(session_id, mut cx)
	agent.poll_execution(mut cx)
}

fn execution_optional_content(value ?[]ContentBlock) ?[]ContentBlock {
	if content := value { return content.clone() }
	return none
}

fn execution_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn execution_optional_usage(value ?TokenUsage) ?TokenUsage {
	if usage := value { return usage.clone() }
	return none
}

fn execution_optional_model(value ?LanguageModel) ?LanguageModel {
	if model := value { return model.clone() }
	return none
}

fn (mut agent NativeAgent) complete_execution_task(task TaskHandle, reason string, failure ?string, mut cx NativeContext) {
	mut completed := task.clone()
	completed.stop_reason = reason.clone()
	if message := failure {
		completed.state = .failed
		completed.error = message.clone()
	} else {
		completed.state = .succeeded
	}
	cx.complete_task(completed)
}
