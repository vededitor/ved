// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

// Advance ready continuations until the scheduler reaches a fixed point.
// Unavailable host results remain pending and resume through typed callbacks;
// there is no timer sleep or speculative success in this scheduler.
pub fn (mut agent NativeAgent) poll_execution(mut cx NativeContext) {
	if agent.execution.polling { return }
	agent.execution.polling = true
	defer { agent.execution.polling = false }
	for {
		before := execution_progress_key(&agent, cx)
		agent.poll_deferred_titles(mut cx)
		for id in agent.execution.continuations.keys() {
			continuation := agent.execution.continuations[id] or { continue }
			match continuation.kind {
				.load { agent.poll_load_thread(continuation, mut cx) }
				.open { agent.poll_open_thread(continuation, mut cx) }
				.summary { agent.poll_thread_summary(continuation, mut cx) }
				.mcp_prompt, .skill_body, .skill_envelope {
					agent.poll_preparation(continuation, mut cx)
				}
				.quit_flush { agent.poll_quit_flush(continuation, mut cx) }
				.title_update {
					if response := cx.execution_host.responses[continuation.request_id] {
						if failure := response.error { cx.errors << failure.clone() }
						agent.finish_continuation(continuation, '', execution_optional_string(response.error), mut cx)
						cx.execution_host.responses.delete(continuation.request_id)
					}
				}
			}
		}
		for id in agent.execution.streams.keys() { agent.poll_thread_stream(id, mut cx) }
		agent.poll_native_submissions(mut cx)
		for id in agent.sessions.keys() { agent.drive_execution(id, mut cx) }
		for id in agent.execution.released_drivers.keys() {
			released := agent.execution.released_drivers[id] or { continue }
			if released.model_started {
				if operation := released.operation_task {
					if task := cx.task(operation.id) {
						if task.state == .pending { continue }
						if failure := task.error {
							cx.logs << 'Native cancellation drain: ${failure}'
						}
					}
				}
			}
			agent.complete_execution_task(released.completion, '', 'Session was released', mut cx)
			agent.execution.released_drivers.delete(id)
		}
		for id in agent.execution.save_workers.keys() { agent.run_save_worker(id, mut cx) }
		agent.poll_completion_waits(mut cx)
		agent.poll_protocol(mut cx)
		if before == execution_progress_key(&agent, cx) { break }
	}
}

fn execution_progress_key(agent &NativeAgent, cx &NativeContext) string {
	mut task_states := u64(0)
	for _, task in cx.tasks { task_states += u64(task.state) }
	mut phases := u64(0)
	for _, session in agent.sessions {
		if execution := session.execution {
			phases += u64(execution.phase)
			if execution.cancellation != none { phases += 10 }
		}
	}
	mut save_phases := u64(0)
	for _, worker in agent.execution.save_workers { save_phases += u64(worker.phase) }
	return '${cx.next_id}:${task_states}:${phases}:${save_phases}:${agent.execution.continuations.len}:${agent.execution.submissions.len}:${agent.execution.released_drivers.len}:${agent.protocol.continuations.len}'
}

pub fn (mut agent NativeAgent) complete_execution_request(response ExecutionResponse, mut cx NativeContext) {
	cx.deliver_execution_response(response)
	agent.poll_execution(mut cx)
}

fn (mut agent NativeAgent) finish_continuation(continuation &ExecutionContinuation, reason string, failure ?string, mut cx NativeContext) {
	agent.complete_execution_task(continuation.task, reason, failure, mut cx)
	agent.execution.continuations.delete(continuation.id)
}

fn (mut agent NativeAgent) poll_load_thread(input ExecutionContinuation, mut cx NativeContext) {
	mut continuation := input.clone()
	mut database_ready := cx.execution_host.database_ready
	mut database_error := execution_optional_string(cx.execution_host.database_error)
	if response := cx.execution_host.responses[continuation.dependency] {
		database_ready = response.error == none
		database_error = execution_optional_string(response.error)
	}
	if failure := database_error {
		agent.finish_continuation(continuation, '', failure.clone(), mut cx)
		return
	}
	if !database_ready { return }
	if continuation.request_id == 0 {
		continuation.request_id = cx.execution_request(ExecutionRequest{
			operation:  .load_thread
			agent_id:   agent.id
			project_id: continuation.project_id
			session_id: continuation.session_id.clone()
		})
		agent.execution.continuations[continuation.id] = continuation.clone()
		if cx.execution_host.database_auto_complete {
			mut response := ExecutionResponse{ request_id: continuation.request_id }
			if snapshot := cx.execution_host.database_threads[continuation.session_id] {
				response.db_thread = snapshot.clone()
			}
			cx.deliver_execution_response(response)
		}
	}
	response := cx.execution_host.responses[continuation.request_id] or { return }
	cx.execution_host.responses.delete(continuation.request_id)
	if failure := response.error {
		agent.finish_continuation(continuation, '', failure.clone(), mut cx)
		return
	}
	snapshot := response.db_thread or {
		agent.finish_continuation(continuation, '', 'no thread found with ID: "${continuation.session_id}"', mut cx)
		return
	}
	project := catalog_project(continuation.project_id, cx) or {
		agent.finish_continuation(continuation, '', err.msg(), mut cx)
		return
	}
	project_id := agent.get_or_create_project_state(project, mut cx)
	if project_id !in agent.projects {
		agent.finish_continuation(continuation, '', 'project state not found', mut cx)
		return
	}
	mut native_thread := snapshot.thread.clone()
	native_thread.id = continuation.session_id.clone()
	native_thread.session_id = continuation.session_id.clone()
	native_thread.project_id = project_id
	native_thread.entity_id = cx.allocate_id()
	native_thread.summarization_model = execution_optional_model(cx.protocol_host.registry_thread_summary_model)
	cx.execution_request(ExecutionRequest{
		operation:  .create_thread
		agent_id:   agent.id
		project_id: project_id
		session_id: continuation.session_id.clone()
		db_thread:  snapshot.clone()
		payload:    {
			'mode': 'from_db'
		}
	})
	agent.execution.loaded_threads[continuation.task.id] = native_thread.clone()
	agent.finish_continuation(continuation, '', none, mut cx)
}

fn (mut agent NativeAgent) poll_open_thread(input ExecutionContinuation, mut cx NativeContext) {
	mut continuation := input.clone()
	dependency := cx.task(continuation.dependency) or { return }
	if dependency.state == .pending { return }
	if failure := dependency.error {
		agent.pending_sessions.delete(continuation.session_id)
		agent.release_continuation_retention(continuation, mut cx)
		agent.finish_continuation(continuation, '', failure.clone(), mut cx)
		return
	}
	if continuation.stage.len == 0 {
		native_thread := agent.execution.loaded_threads[continuation.dependency] or {
			agent.pending_sessions.delete(continuation.session_id)
			agent.finish_continuation(continuation, '', 'Loaded native thread is unavailable', mut cx)
			return
		}
		project := catalog_project(continuation.project_id, cx) or {
			agent.pending_sessions.delete(continuation.session_id)
			agent.finish_continuation(continuation, '', err.msg(), mut cx)
			return
		}
		project_id := agent.get_or_create_project_state(project, mut cx)
		agent.pending_sessions.delete(continuation.session_id)
		agent.register_session(native_thread, project_id, mut cx)
		if saved := agent.sessions[continuation.session_id] {
			mut session := saved.clone()
			session.acp_thread.retained_by_tasks++
			agent.sessions[continuation.session_id] = session.clone()
			continuation.summary_retained = true
		}
		replay := agent.start_execution_stream(continuation.session_id, '', .replay_thread, false, mut cx)
		continuation.dependency = replay.id
		continuation.stage = 'replay'
		agent.execution.continuations[continuation.id] = continuation.clone()
		return
	}
	if saved := agent.sessions[continuation.session_id] {
		mut session := saved.clone()
		if session.thread.subagent_outcomes.len > 0 {
			session.acp_thread.subagent_outcomes = session.thread.subagent_outcomes.clone()
			agent.sessions[continuation.session_id] = session.clone()
			cx.emit(NativeEvent{ kind: 'restore_subagent_outcomes', agent_id: agent.id, session_id: continuation.session_id.clone() })
		}
	} else {
		agent.finish_continuation(continuation, '', 'Session was released', mut cx)
		return
	}
	agent.finish_continuation(continuation, '', none, mut cx)
	agent.release_continuation_retention(continuation, mut cx)
}

fn (mut agent NativeAgent) poll_thread_summary(input ExecutionContinuation, mut cx NativeContext) {
	mut continuation := input.clone()
	if continuation.request_id == 0 {
		opened := cx.task(continuation.dependency) or { return }
		if opened.state == .pending { return }
		if failure := opened.error {
			agent.finish_continuation(continuation, '', failure.clone(), mut cx)
			return
		}
		saved := agent.sessions[continuation.session_id] or {
			agent.finish_continuation(continuation, '', 'session released before summary', mut cx)
			return
		}
		// Hold the ACP entity until summary generation ends, matching the source
		// task's local acp_thread binding and explicit drop after the await.
		mut session := saved.clone()
		session.acp_thread.retained_by_tasks++
		agent.sessions[continuation.session_id] = session.clone()
		continuation.summary_retained = true
		continuation.request_id = cx.execution_request(ExecutionRequest{
			operation:  .thread_summary
			agent_id:   agent.id
			session_id: continuation.session_id.clone()
		})
		agent.execution.continuations[continuation.id] = continuation.clone()
	}
	response := cx.execution_host.responses[continuation.request_id] or { return }
	cx.execution_host.responses.delete(continuation.request_id)
	if failure := response.error {
		agent.finish_continuation(continuation, '', 'Failed to generate summary: ${failure}', mut cx)
	} else {
		mut task := continuation.task.clone()
		task.state = .succeeded
		task.text = response.text.clone()
		cx.complete_task(task)
		agent.execution.continuations.delete(continuation.id)
	}
	agent.release_continuation_retention(continuation, mut cx)
}

fn (mut agent NativeAgent) release_continuation_retention(continuation &ExecutionContinuation, mut cx NativeContext) {
	if !continuation.summary_retained { return }
	saved := agent.sessions[continuation.session_id] or { return }
	mut session := saved.clone()
	if session.acp_thread.retained_by_tasks > 0 { session.acp_thread.retained_by_tasks-- }
	agent.sessions[continuation.session_id] = session.clone()
	if session.acp_thread.retained_by_tasks == 0 && session.acp_thread.release_requested {
		draft := session.draft_prompt()
		agent.release_session(continuation.session_id, session.acp_thread.entity_id, draft, mut cx)
	}
}

fn (mut agent NativeAgent) poll_preparation(input ExecutionContinuation, mut cx NativeContext) {
	mut continuation := input.clone()
	if continuation.stage == 'stream' {
		result := cx.task(continuation.dependency) or { return }
		if result.state == .pending { return }
		agent.finish_continuation(continuation, result.stop_reason, execution_optional_string(result.error), mut cx)
		return
	}
	if continuation.kind == .skill_body {
		body_task := agent.take_skill_body(continuation.dependency) or { return }
		skill := continuation.skill or {
			agent.finish_continuation(continuation, '', 'Skill preparation lost its skill', mut cx)
			return
		}
		if failure := body_task.error {
			agent.finish_continuation(continuation, '', 'Failed to read skill body from ${skill.skill_file_path}: ${failure}', mut cx)
			return
		}
		body := body_task.result or { '' }
		continuation.kind = .skill_envelope
		continuation.request_id = cx.execution_request(ExecutionRequest{
			operation:  .render_skill_envelope
			agent_id:   agent.id
			session_id: continuation.session_id.clone()
			skill:      skill.clone()
			text:       body.clone()
		})
		agent.execution.continuations[continuation.id] = continuation.clone()
		return
	}
	response := cx.execution_host.responses[continuation.request_id] or { return }
	cx.execution_host.responses.delete(continuation.request_id)
	if failure := response.error {
		agent.finish_continuation(continuation, '', failure.clone(), mut cx)
		return
	}
	stream := if continuation.kind == .mcp_prompt {
		agent.prepare_mcp_prompt(continuation, response, mut cx) or {
			agent.finish_continuation(continuation, '', err.msg(), mut cx)
			return
		}
	} else {
		agent.prepare_skill_envelope(continuation, response.text, mut cx) or {
			agent.finish_continuation(continuation, '', err.msg(), mut cx)
			return
		}
	}
	continuation.stage = 'stream'
	continuation.dependency = stream.id
	agent.execution.continuations[continuation.id] = continuation.clone()
}

fn (mut agent NativeAgent) poll_deferred_titles(mut cx NativeContext) {
	pending := agent.execution.deferred_titles.clone()
	agent.execution.deferred_titles.clear()
	for update in pending {
		saved := agent.sessions[update.session_id] or {
			cx.errors << 'Native thread was released'
			continue
		}
		if saved.thread.entity_id != update.thread_entity_id {
			cx.errors << 'Native thread was released'
			continue
		}
		if !saved.acp_thread.live || saved.acp_thread.entity_id != update.acp_entity_id {
			cx.errors << 'Session was released'
			continue
		}
		if title := saved.thread.title {
			mut session := saved.clone()
			session.acp_thread.title = title.clone()
			agent.sessions[update.session_id] = session.clone()
			request_id := cx.execution_request(ExecutionRequest{
				operation:  .set_thread_title
				agent_id:   agent.id
				session_id: update.session_id.clone()
				text:       title.clone()
			})
			task := cx.pending_task()
			agent.execution.continuations[task.id] = ExecutionContinuation{
				id:         task.id
				kind:       .title_update
				task:       task.clone()
				request_id: request_id
				session_id: update.session_id.clone()
			}
		}
	}
}
