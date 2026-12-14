// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub fn (mut agent NativeAgent) mark_execution_history_prepared(session_id string) ! {
	saved := agent.sessions[session_id] or { return error('Native execution not found') }
	current := saved.execution or { return error('Native execution not found') }
	mut execution := current.clone()
	mut compact := false
	if action := current.retry_action { compact = action.kind == .compact }
	if !compact { execution.retry_action = none }
	mut session := saved.clone()
	session.execution = execution.clone()
	agent.sessions[session_id] = session.clone()
}

pub fn (mut agent NativeAgent) set_execution_retry_action(session_id string, retry_action NativeRetryAction) ! {
	saved := agent.sessions[session_id] or { return error('Native execution not found') }
	current := saved.execution or { return error('Native execution not found') }
	mut execution := current.clone()
	execution.retry_action = retry_action.clone()
	mut session := saved.clone()
	session.execution = execution.clone()
	agent.sessions[session_id] = session.clone()
}

pub fn (mut agent NativeAgent) send_mcp_prompt(client_user_message_id string, session_id string, prompt_name string,
	server_id string, arguments map[string]string, original_content []ContentBlock, mut cx NativeContext) TaskHandle {
	agent.set_execution_retry_action(session_id, NativeRetryAction{
		kind:        .mcp
		prompt_name: prompt_name.clone()
		server_id:   server_id.clone()
		arguments:   arguments.clone()
		content:     original_content.clone()
	}) or { return cx.failed_task(err.msg()) }
	state := agent.session_project_state(session_id) or { return cx.failed_task('Project state not found for session') }
	mut task := cx.pending_task()
	task.session_id = session_id.clone()
	cx.complete_task(task)
	request_id := cx.execution_request(ExecutionRequest{
		operation:  .get_mcp_prompt
		agent_id:   agent.id
		project_id: state.project.id
		session_id: session_id.clone()
		message_id: client_user_message_id.clone()
		text:       prompt_name.clone()
		arguments:  arguments.clone()
		payload:    {
			'server_id':       server_id.clone()
			'server_store_id': state.context_server_registry.server_store_id.str()
		}
	})
	agent.execution.continuations[task.id] = ExecutionContinuation{
		id:         task.id
		kind:       .mcp_prompt
		path_style: state.project.path_style.clone()
		task:       task.clone()
		session_id: session_id.clone()
		project_id: state.project.id
		message_id: client_user_message_id.clone()
		content:    original_content.clone()
		request_id: request_id
	}
	return task
}

// Run summary-based context compaction for the built-in /compact command.
pub fn (mut agent NativeAgent) send_compact_command(client_user_message_id string, session_id string, mut cx NativeContext) TaskHandle {
	saved := agent.sessions[session_id] or { return cx.failed_task('Failed to get session') }
	if !saved.acp_thread.live { return cx.failed_task('Session was released') }
	mut session := saved.clone()
	session.acp_thread.latest_token_usage = none
	agent.sessions[session_id] = session.clone()
	return agent.start_execution_stream(session_id, client_user_message_id, .compact_thread, true, mut cx)
}

// Activate a slash-command skill. The same envelope as the model-driven skill
// tool is followed by everything the user wrote or attached after the command.
pub fn (mut agent NativeAgent) send_skill_invocation(client_user_message_id string, session_id string,
	skill Skill, original_content []ContentBlock, mut cx NativeContext) TaskHandle {
	agent.set_execution_retry_action(session_id, NativeRetryAction{
		kind:    .skill
		skill:   skill.clone()
		content: original_content.clone()
	}) or { return cx.failed_task(err.msg()) }
	state := agent.session_project_state(session_id) or { return cx.failed_task('Project state not found for session') }
	if session_id !in agent.sessions { return cx.failed_task('Failed to get session') }
	mut task := cx.pending_task()
	task.session_id = session_id.clone()
	cx.complete_task(task)
	mut continuation := ExecutionContinuation{
		id:         task.id
		kind:       .skill_body
		path_style: state.project.path_style.clone()
		task:       task.clone()
		session_id: session_id.clone()
		project_id: state.project.id
		message_id: client_user_message_id.clone()
		content:    original_content.clone()
		skill:      skill.clone()
	}
	// Bodies are read only on materialization, keeping resident memory
	// proportional to frontmatter rather than the sum of complete skill files.
	if embedded := skill.embedded_body {
		continuation.kind = .skill_envelope
		continuation.request_id = cx.execution_request(ExecutionRequest{
			operation:  .render_skill_envelope
			agent_id:   agent.id
			session_id: session_id.clone()
			skill:      skill.clone()
			text:       embedded.clone()
		})
	} else {
		resolver := skill_body_resolver_for_project(state.project, agent.fs_id)
		continuation.dependency = resolver.start(skill, mut agent, mut cx)
	}
	agent.execution.continuations[task.id] = continuation.clone()
	return task
}

fn (mut agent NativeAgent) prepare_mcp_prompt(input &ExecutionContinuation, response ExecutionResponse, mut cx NativeContext) !TaskHandle {
	session_id := input.session_id.clone()
	if session_id !in agent.sessions { return error('Failed to get session') }
	mut extra_content := []ContentBlock{}
	if input.content.len > 1 { extra_content = input.content[1..].clone() }
	agent.push_thread_user_with_path(session_id.clone(), input.message_id, extra_content, input.path_style, mut cx)!
	mut last_is_user := true
	for message in response.prompt_messages {
		block := mcp_message_content_to_acp_content_block(message.content)
		match message.role {
			.user {
				message_id := 'message-${cx.allocate_id()}'
				agent.push_thread_user_with_path(session_id.clone(), message_id, [block.clone()], input.path_style, mut cx)!
				agent.push_acp_entry(session_id.clone(), ThreadEntry{
					kind:       'user'
					message_id: message_id.clone()
					content:    [block.clone()]
					indented:   true
				}, mut cx)!
			}
			.assistant {
				agent.push_acp_entry(session_id.clone(), ThreadEntry{
					kind:     'assistant'
					content:  [block.clone()]
					text:     block.text.clone()
					indented: true
				}, mut cx)!
				saved := agent.sessions[session_id] or { return error('Failed to get session') }
				mut session := saved.clone()
				session.thread.messages << ThreadMessage{ role: .assistant, content: [block.clone()] }
				agent.sessions[session_id] = session.clone()
			}
		}
		last_is_user = message.role == .user
	}
	agent.mark_execution_history_prepared(session_id.clone())!
	// Resume when the MCP prompt did not end in a user message.
	operation := if last_is_user {
		ExecutionOperation.send_existing
	} else {
		ExecutionOperation.resume_thread
	}
	return agent.start_execution_stream(session_id, input.message_id, operation, true, mut cx)
}

fn (mut agent NativeAgent) prepare_skill_envelope(input &ExecutionContinuation, envelope string, mut cx NativeContext) !TaskHandle {
	if input.session_id !in agent.sessions { return error('Failed to get session') }
	envelope_block := ContentBlock{ kind: .text, text: envelope.clone() }
	mut user_blocks := input.content.clone()
	if user_blocks.len > 0 && user_blocks[0].kind == .text {
		stripped := strip_slash_command_prefix(user_blocks[0].text)
		whitespace_start, whitespace_end := whitespace_bounds(stripped.clone())
		if whitespace_start >= whitespace_end {
			user_blocks.delete(0)
		} else {
			user_blocks[0].text = stripped.clone()
		}
	}
	// Display the envelope as a sibling user message. The user's original
	// prompt already has its normal UI row, so it is not inserted a second time.
	injected_id := 'message-${cx.allocate_id()}'
	agent.push_acp_entry(input.session_id, ThreadEntry{
		kind:       'user'
		message_id: injected_id
		content:    [envelope_block.clone()]
		indented:   true
	}, mut cx)!
	// Provider history receives one user message: envelope, then user content.
	mut combined := [envelope_block.clone()]
	combined << user_blocks.clone()
	agent.push_thread_user_with_path(input.session_id, input.message_id, combined, input.path_style, mut cx)!
	agent.mark_execution_history_prepared(input.session_id)!
	return agent.start_execution_stream(input.session_id, input.message_id, .send_existing, true, mut cx)
}

pub fn (connection &NativeAgentConnection) run_turn(session_id string, operation string, mut cx NativeContext) TaskHandle {
	mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
	if session_id !in agent.sessions {
		cx.errors << 'Session not found in run_turn: ${session_id}'
		return cx.failed_task('Session not found')
	}
	cx.logs << 'Found session for: ${session_id}'
	if operation == 'prompt' {
		agent.prepare_protocol_prompt(session_id, mut cx) or { return cx.failed_task(err.msg()) }
	}
	match operation {
		'prompt', 'send_existing' {
			return agent.start_execution_stream(session_id, '', .send_existing, true, mut cx)
		}
		'resume' {
			return agent.start_execution_stream(session_id, '', .resume_thread, true, mut cx)
		}
		'compact' {
			return agent.start_execution_stream(session_id, '', .compact_thread, true, mut cx)
		}
		else { return cx.failed_task('Unsupported native thread operation: ${operation}') }
	}
}

fn (mut agent NativeAgent) start_execution_stream(session_id string, message_id string, operation ExecutionOperation,
	connection bool, mut cx NativeContext) TaskHandle {
	saved := agent.sessions[session_id] or { return cx.failed_task('Failed to get session') }
	if !saved.acp_thread.live { return cx.failed_task('Session was released') }
	if failure := cx.execution_host.acp_errors['${operation}'] { return cx.failed_task(failure) }
	mut task := cx.pending_task()
	task.session_id = session_id.clone()
	cx.complete_task(task)
	request_id := cx.execution_request(ExecutionRequest{
		operation:  operation
		agent_id:   agent.id
		project_id: saved.project_id
		session_id: session_id.clone()
		message_id: message_id.clone()
	})
	agent.execution.streams[request_id] = ExecutionStream{
		id:            request_id
		task:          task.clone()
		session_id:    session_id.clone()
		acp_entity_id: saved.acp_thread.entity_id
		connection:    connection
	}
	if operation != .replay_thread {
		mut session := saved.clone()
		session.thread.turn_complete = false
		agent.sessions[session_id] = session.clone()
	}
	return task
}

fn (mut agent NativeAgent) push_thread_user(session_id string, message_id string, content []ContentBlock, mut cx NativeContext) ! {
	saved := agent.sessions[session_id] or { return error('Failed to get session') }
	state := agent.projects[saved.project_id] or { return error('Project state not found for session') }
	agent.push_thread_user_with_path(session_id, message_id, content, state.project.path_style, mut cx)!
}

fn (mut agent NativeAgent) push_thread_user_with_path(session_id string, message_id string, content []ContentBlock, path_style string, mut cx NativeContext) ! {
	saved := agent.sessions[session_id] or { return error('Failed to get session') }
	mut converted := []ContentBlock{}
	for block in content {
		converted << protocol_convert_content(block, path_style.clone(), mut cx)!
	}
	mut session := saved.clone()
	message := ThreadMessage{ id: message_id.clone(), role: .user, content: converted.clone() }
	mut found := false
	for i, previous in session.thread.messages {
		if previous.role == .user && previous.id == message_id {
			session.thread.messages[i] = message.clone()
			found = true
			break
		}
	}
	if !found { session.thread.messages << message.clone() }
	session.thread.streaming_save_key.message_count = session.thread.messages.len
	session.thread.streaming_save_key.last_message_id = message_id.clone()
	session.thread.streaming_save_key.revision++
	agent.sessions[session_id] = session.clone()
}

fn (mut agent NativeAgent) push_acp_entry(session_id string, entry ThreadEntry, mut cx NativeContext) ! {
	saved := agent.sessions[session_id] or { return error('Session was released') }
	if !saved.acp_thread.live { return error('Session was released') }
	if failure := cx.execution_host.acp_errors['push_entry'] { return error(failure) }
	mut session := saved.clone()
	session.acp_thread.entries << entry.clone()
	session.acp_thread.entry_count = session.acp_thread.entries.len
	agent.sessions[session_id] = session.clone()
	cx.notify(agent.id)
}

fn (mut agent NativeAgent) upsert_acp_user(session_id string, message_id string, content []ContentBlock, mut cx NativeContext) ! {
	saved := agent.sessions[session_id] or { return error('Session was released') }
	if !saved.acp_thread.live { return error('Session was released') }
	if failure := cx.execution_host.acp_errors['upsert_user'] { return error(failure) }
	mut session := saved.clone()
	entry := ThreadEntry{ kind: 'user', message_id: message_id.clone(), content: content.clone() }
	mut found := false
	for i, previous in session.acp_thread.entries {
		if previous.kind == 'user' && previous.message_id == message_id {
			session.acp_thread.entries[i] = entry.clone()
			found = true
			break
		}
	}
	if !found { session.acp_thread.entries << entry.clone() }
	session.acp_thread.entry_count = session.acp_thread.entries.len
	agent.sessions[session_id] = session.clone()
	cx.notify(agent.id)
}
