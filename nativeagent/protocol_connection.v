// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

import json2

pub fn (connection &NativeAgentConnection) thread(session_id string, cx &NativeContext) ?ThreadState {
	agent := connection.agent(cx) or { return none }
	if session := agent.sessions[session_id] { return session.thread.clone() }
	return none
}

pub fn (connection &NativeAgentConnection) ensure_skills_scan_started(mut cx NativeContext) {
	mut agent := connection.agent(cx) or { return }
	agent.ensure_skills_scan_started(mut cx)
}

pub fn (connection &NativeAgentConnection) refresh_skills_for_project(project Project, mut cx NativeContext) {
	mut agent := connection.agent(cx) or { return }
	project_id := agent.get_or_create_project_state(project, mut cx)
	agent.ensure_skills_scan_started(mut cx)
	agent.request_project_refresh(project_id, mut cx)
}

pub fn (connection &NativeAgentConnection) available_skills(session_id string, cx &NativeContext) []NativeAvailableSkill {
	agent := connection.agent(cx) or { return []NativeAvailableSkill{} }
	session := agent.sessions[session_id] or { return []NativeAvailableSkill{} }
	project := agent.projects[session.project_id] or { return []NativeAvailableSkill{} }
	mut skills := []NativeAvailableSkill{}
	for skill in project.skills { skills << NativeAvailableSkill.from_skill(skill) }
	return skills
}

pub fn (connection &NativeAgentConnection) load_thread(session_id string, project_id u64, mut cx NativeContext) TaskHandle {
	mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
	return agent.load_thread(session_id, project_id, mut cx)
}

pub fn (submissions &NativeSessionSubmissions) submit(content []ContentBlock, mut cx NativeContext) TaskHandle {
	return submissions.connection.submit_native(submissions.session_id, content.clone(), mut cx).receipt
}

pub fn (submissions &NativeSessionSubmissions) supports_retry() bool { return true }

pub fn (submissions &NativeSessionSubmissions) retry(mut cx NativeContext) TaskHandle {
	return submissions.connection.submit_native(submissions.session_id, none, mut cx).receipt
}

pub fn (connection &NativeAgentConnection) identity() string { return zed_agent_id }

pub fn (connection &NativeAgentConnection) telemetry_id() string { return 'zed' }

pub fn (connection &NativeAgentConnection) new_session(project_id u64, work_dirs []string, mut cx NativeContext) TaskHandle {
	cx.logs << 'Creating new thread for project at: ${work_dirs}'
	mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
	created_thread := agent.new_session(project_id, mut cx) or { return cx.failed_task(err.msg()) }
	mut task := cx.ready_task()
	task.session_id = created_thread.session_id.clone()
	task.thread_id = created_thread.session_id.clone()
	cx.complete_task(task)
	return task
}

pub fn (connection &NativeAgentConnection) supports_load_session() bool { return true }

pub fn (connection &NativeAgentConnection) load_session(session_id string, project_id u64, work_dirs []string, title ?string, mut cx NativeContext) TaskHandle {
	mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
	load := agent.open_thread(session_id, project_id, mut cx)
	mut task := cx.pending_task()
	task.session_id = session_id.clone()
	cx.complete_task(task)
	agent.protocol.continuations[task.id] = ProtocolContinuation{ task_id: task.id, dependency_id: load.id, kind: 'load_session', session_id: session_id.clone(), title: protocol_optional_string(title) }
	agent.poll_protocol(mut cx)
	return cx.task(task.id) or { task.clone() }
}

pub fn (connection &NativeAgentConnection) auth_methods() []AuthMethod {
	return []AuthMethod{} // No authentication for an in-process connection.
}

pub fn (connection &NativeAgentConnection) authenticate(method_id string, mut cx NativeContext) TaskHandle {
	return cx.ready_task()
}

pub fn (connection &NativeAgentConnection) model_selector(session_id string) ?NativeAgentModelSelector {
	return NativeAgentModelSelector{ session_id: session_id.clone(), connection: connection.clone() }
}

pub fn (connection &NativeAgentConnection) receipt_submissions(session_id string) ?NativeSessionSubmissions {
	return NativeSessionSubmissions{ session_id: session_id.clone(), connection: connection.clone() }
}

pub fn (connection &NativeAgentConnection) validate_prompt_content(content []ContentBlock) ! {
	for block in content {
		if block.kind == .unknown {
			return error('Native agent does not support this content block variant')
		}
		if block.kind == .resource {
			variant := block.resource_kind
			if variant !in ['text', 'blob'] {
				return error('Native agent does not support this embedded resource variant')
			}
		}
	}
}

pub fn (connection &NativeAgentConnection) cancel(session_id string, mut cx NativeContext) ! {
	cx.logs << 'Cancelling on session: ${session_id}'
	mut agent := connection.agent(cx)!
	agent.cancel_session(session_id, mut cx)
}

pub fn (connection &NativeAgentConnection) truncate(session_id string, cx &NativeContext) ?NativeAgentSessionTruncate {
	agent := connection.agent(cx) or { return none }
	if session_id !in agent.sessions { return none }
	return NativeAgentSessionTruncate{ agent_id: connection.agent_id, session_id: session_id.clone() }
}

pub fn (connection &NativeAgentConnection) set_title(session_id string, cx &NativeContext) ?NativeAgentSessionSetTitle {
	agent := connection.agent(cx) or { return none }
	session := agent.sessions[session_id] or { return none }
	if session.thread.is_subagent { return none }
	return NativeAgentSessionSetTitle{ agent_id: connection.agent_id, session_id: session_id.clone() }
}

pub fn (connection &NativeAgentConnection) session_list(mut cx NativeContext) ?NativeAgentSessionList {
	connection.agent(cx) or { return none }
	return NativeAgentSessionList.new_list(connection.agent_id, mut cx)
}

pub fn (connection &NativeAgentConnection) telemetry() ?NativeAgentConnection {
	return connection.clone()
}

pub fn (connection &NativeAgentConnection) into_any() NativeAgentConnection {
	return connection.clone()
}

pub fn (connection &NativeAgentConnection) execute_retry_action(session_id string, message_id string, retry_action ?NativeRetryAction, mut cx NativeContext) TaskHandle {
	if action := retry_action {
		match action.kind {
			.prompt {
				return connection.execute_prompt(message_id, session_id, action.content, mut cx)
			}
			.mcp {
				mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
				return agent.send_mcp_prompt(message_id, session_id, action.prompt_name, action.server_id, action.arguments, action.content, mut cx)
			}
			.skill {
				mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
				skill := action.skill or { return cx.failed_task('Skill retry is missing its skill') }
				return agent.send_skill_invocation(message_id, session_id, skill, action.content, mut cx)
			}
			.compact {
				mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
				return agent.send_compact_command(message_id, session_id, mut cx)
			}
		}
	}
	return connection.run_turn(session_id, 'resume', mut cx)
}

pub fn (connection &NativeAgentConnection) execute_prompt(message_id string, session_id string, prompt []ContentBlock, mut cx NativeContext) TaskHandle {
	cx.logs << 'Received prompt request for session: ${session_id}'
	cx.logs << 'Prompt blocks count: ${prompt.len}'
	mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
	session := agent.sessions[session_id] or {
		cx.errors << 'Session not found in prompt: ${session_id}'
		return cx.failed_task('Session not found')
	}
	project := agent.projects[session.project_id] or {
		cx.errors << 'Session not found in prompt: ${session_id}'
		cx.errors << 'Session found in sessions map, but not in project state: ${session_id}'
		return cx.failed_task('Session not found')
	}
	connection.validate_prompt_content(prompt) or { return cx.failed_task(err.msg()) }
	agent.protocol.prepared_prompts[session_id] = PreparedPrompt{ message_id: message_id.clone(), content: prompt.clone(), path_style: project.project.path_style.clone() }
	return connection.run_turn(session_id, 'prompt', mut cx)
}

pub fn (mut agent NativeAgent) prepare_protocol_prompt(session_id string, mut cx NativeContext) ! {
	prepared := agent.protocol.prepared_prompts[session_id] or { return error('Prompt preparation is unavailable') }
	agent.protocol.prepared_prompts.delete(session_id)
	mut content := []ContentBlock{}
	for block in prepared.content {
		content << protocol_convert_content(block, prepared.path_style, mut cx)!
	}
	cx.logs << 'Converted prompt to message: ${content.len} chars'
	cx.logs << 'Client user message id: ${prepared.message_id}'
	cx.logs << 'Message content: ${content}'
	mut session := agent.sessions[session_id] or { return error('Session not found') }
	message := ThreadMessage{ id: prepared.message_id.clone(), role: .user, content: content.clone() }
	mut replaced := false
	for i, old in session.thread.messages {
		if old.id == prepared.message_id {
			session.thread.messages[i] = message.clone()
			replaced = true
			break
		}
	}
	if !replaced { session.thread.messages << message.clone() }
	agent.sessions[session_id] = session.clone()
	agent.mark_execution_history_prepared(session_id)!
}

fn protocol_convert_content(block ContentBlock, path_style string, mut cx NativeContext) !ContentBlock {
	if message := cx.protocol_host.content_conversion_errors[block.uri] { return error(message) }
	match block.kind {
		.text, .image { return block.clone() }
		.audio { return ContentBlock{ kind: .text, text: '[audio]' } }
		.resource_link, .resource {
			if block.kind == .resource && (block.resource_kind) == 'blob' {
				return ContentBlock{ kind: .text, text: '[blob]' }
			}
			// MentionUri parsing belongs to another module. Its typed snapshot
			// supplies parsed URIs, while preserving the source's fallback text.
			if parsed := cx.protocol_host.mention_uris['${path_style}:${block.uri}'] {
				mut converted := block.clone()
				converted.uri = parsed.clone()
				return converted
			}
			cx.request(HostRequest{
				kind:    'parse_mention_uri'
				text:    block.uri.clone()
				payload: {
					'path_style': path_style.clone()
				}
			})
			if message := cx.protocol_host.mention_errors['${path_style}:${block.uri}'] {
				cx.errors << 'Failed to parse mention link: ${message}'
				if block.kind == .resource_link {
					return ContentBlock{ kind: .text, text: '[${block.name}](${block.uri})' }
				}
				return ContentBlock{ kind: .text, text: '```${block.uri}\n${block.text}\n```' }
			}
			// A missing external parser retains URI, embedded content and path
			// style as an unresolved mention. It never fabricates a parse error.
			mut unresolved := block.clone()
			unresolved.mention_kind = 'unresolved'
			unresolved.metadata['path_style'] = path_style.clone()
			return unresolved
		}
		.unknown { return error('Native agent does not support this content block variant') }
	}
}

pub fn (connection &NativeAgentConnection) thread_data(session_id string, mut cx NativeContext) TaskHandle {
	mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
	if session_id !in agent.sessions { return cx.failed_task('Session not found') }
	task := cx.pending_task()
	agent.protocol.continuations[task.id] = ProtocolContinuation{ task_id: task.id, kind: 'thread_data', session_id: session_id.clone() }
	cx.request(HostRequest{ id: task.id, agent_id: agent.id, session_id: session_id.clone(), kind: 'thread_to_db_for_telemetry' })
	return task
}

pub fn (mut agent NativeAgent) complete_thread_data(task_id u64, db_thread DbThread, failure ?string, mut cx NativeContext) {
	continuation := agent.protocol.continuations[task_id] or { return }
	if continuation.kind != 'thread_data' { return }
	mut task := cx.task(task_id) or { return }
	if message := failure {
		task.state = .failed
		task.error = 'Failed to serialize thread: ${message}'
	} else {
		task.state = .succeeded
		task.text = json2.encode(db_thread, escape_unicode: true, time_as_unix: true)
		cx.protocol_host.thread_data_results[task_id] = task.text.clone()
	}
	cx.complete_task(task)
	agent.protocol.continuations.delete(task_id)
}

pub fn NativeAgentSessionList.new_list(agent_id u64, mut cx NativeContext) NativeAgentSessionList {
	watch_id := cx.allocate_id()
	if mut agent := agent_handle(cx, agent_id) {
		agent.protocol.session_watch_revisions[watch_id] = 0
	}
	cx.request(HostRequest{
		agent_id: agent_id
		kind:     'observe_thread_store'
		payload:  {
			'watch_id': watch_id.str()
		}
	})
	return NativeAgentSessionList{ agent_id: agent_id, watch_id: watch_id }
}

pub fn (list &NativeAgentSessionList) thread_store(cx &NativeContext) !ThreadStore {
	agent := agent_handle(cx, list.agent_id)!
	return agent.thread_store.clone()
}

pub fn (list &NativeAgentSessionList) list_sessions(request AgentSessionListRequest, mut cx NativeContext) !AgentSessionListResponse {
	agent := agent_handle(cx, list.agent_id)!
	mut sessions := []AgentSessionInfo{}
	for id, entry in agent.thread_store.threads {
		sessions << AgentSessionInfo{ session_id: id.clone(), title: protocol_optional_string(entry.thread.title), folder_paths: entry.folder_paths.clone() }
	}
	return AgentSessionListResponse{ sessions: sessions.clone() }
}

pub fn (list &NativeAgentSessionList) supports_delete() bool { return true }

pub fn (list &NativeAgentSessionList) delete_session(session_id string, mut cx NativeContext) TaskHandle {
	mut agent := agent_handle(cx, list.agent_id) or { return cx.failed_task(err.msg()) }
	task := cx.pending_task()
	agent.protocol.continuations[task.id] = ProtocolContinuation{ task_id: task.id, kind: 'delete_session', session_id: session_id.clone() }
	cx.request(HostRequest{ id: task.id, agent_id: agent.id, session_id: session_id.clone(), kind: 'thread_store_delete_thread' })
	return task
}

pub fn (list &NativeAgentSessionList) delete_sessions(mut cx NativeContext) TaskHandle {
	mut agent := agent_handle(cx, list.agent_id) or { return cx.failed_task(err.msg()) }
	task := cx.pending_task()
	agent.protocol.continuations[task.id] = ProtocolContinuation{ task_id: task.id, kind: 'delete_sessions' }
	cx.request(HostRequest{ id: task.id, agent_id: agent.id, kind: 'thread_store_delete_threads' })
	return task
}

pub fn (list &NativeAgentSessionList) watch(cx &NativeContext) ?SessionListWatch {
	agent := agent_handle(cx, list.agent_id) or { return none }
	return SessionListWatch{ id: list.watch_id, revision: agent.protocol.session_watch_revisions[list.watch_id] or { 0 } }
}

pub fn (list &NativeAgentSessionList) notify_refresh(mut cx NativeContext) {
	mut agent := agent_handle(cx, list.agent_id) or { return }
	agent.protocol.session_watch_revisions[list.watch_id]++
}

pub fn (list &NativeAgentSessionList) into_any() NativeAgentSessionList { return list.clone() }

pub fn (mut agent NativeAgent) notify_session_lists() {
	for id, revision in agent.protocol.session_watch_revisions {
		agent.protocol.session_watch_revisions[id] = revision + 1
	}
}

pub fn (truncate &NativeAgentSessionTruncate) run(message_id string, mut cx NativeContext) TaskHandle {
	mut agent := agent_handle(cx, truncate.agent_id) or { return cx.failed_task(err.msg()) }
	session := agent.sessions[truncate.session_id] or { return cx.failed_task('ACP thread has been released') }
	if !session.acp_thread.live { return cx.failed_task('ACP thread has been released') }
	cancellation := agent.request_cancel_session(truncate.session_id, mut cx)
	task := cx.pending_task()
	// An MCP prompt, skill, or compaction may still be preparing before the
	// model turn starts, so cancel it before truncating.
	agent.protocol.continuations[task.id] = ProtocolContinuation{ task_id: task.id, dependency_id: cancellation.id, kind: 'truncate_cancel', session_id: truncate.session_id.clone(), message_id: message_id.clone() }
	agent.poll_protocol(mut cx)
	return cx.task(task.id) or { task.clone() }
}

pub fn (title_setter &NativeAgentSessionSetTitle) run(title string, mut cx NativeContext) TaskHandle {
	mut agent := agent_handle(cx, title_setter.agent_id) or { return cx.failed_task(err.msg()) }
	mut session := agent.sessions[title_setter.session_id] or { return cx.failed_task('Thread has been released') }
	session.thread.title = title.clone()
	agent.sessions[title_setter.session_id] = session.clone()
	cx.request(HostRequest{ agent_id: agent.id, session_id: title_setter.session_id.clone(), kind: 'set_thread_title', text: title.clone() })
	return cx.ready_task()
}

pub fn (mut agent NativeAgent) complete_protocol_request(task_id u64, failure ?string, mut cx NativeContext) {
	continuation := agent.protocol.continuations[task_id] or { return }
	mut task := cx.task(task_id) or { return }
	if message := failure {
		task.state = .failed
		task.error = message.clone()
	} else {
		task.state = .succeeded
		match continuation.kind {
			'delete_session' {
				agent.thread_store.threads.delete(continuation.session_id)
				agent.notify_session_lists()
			}
			'delete_sessions' {
				agent.thread_store.threads.clear()
				agent.notify_session_lists()
			}
			'truncate_apply' {
				if mut session := agent.sessions[continuation.session_id] {
					if session.acp_thread.live {
						session.acp_thread.latest_token_usage = protocol_optional_usage(session.thread.latest_token_usage)
					} else {
						cx.errors << 'ACP thread has been released'
					}
					agent.sessions[continuation.session_id] = session.clone()
				}
			}
			else {}
		}
	}
	cx.complete_task(task)
	agent.protocol.continuations.delete(task_id)
}

fn protocol_optional_usage(usage ?TokenUsage) ?TokenUsage {
	if value := usage { return value.clone() }
	return none
}

pub fn (mut agent NativeAgent) poll_protocol(mut cx NativeContext) {
	if agent.protocol.polling { return }
	agent.protocol.polling = true
	defer { agent.protocol.polling = false }
	ids := agent.protocol.continuations.keys()
	for id in ids {
		mut continuation := agent.protocol.continuations[id] or { continue }
		if continuation.dependency_id == 0 { continue }
		dependency := cx.task(continuation.dependency_id) or { continue }
		if dependency.state == .pending { continue }
		mut task := cx.task(continuation.task_id) or { continue }
		if dependency.state == .failed {
			task.state = .failed
			task.error = protocol_optional_string(dependency.error)
			cx.complete_task(task)
			agent.protocol.continuations.delete(id)
			continue
		}
		match continuation.kind {
			'load_session' {
				if mut session := agent.sessions[continuation.session_id] {
					if title := continuation.title {
						if session.acp_thread.title == none {
							session.acp_thread.title = title.clone()
							cx.request(HostRequest{ agent_id: agent.id, session_id: continuation.session_id.clone(), kind: 'set_provisional_thread_title', text: title.clone() })
						}
					}
					agent.sessions[continuation.session_id] = session.clone()
					task.state = .succeeded
					task.session_id = continuation.session_id.clone()
					task.thread_id = dependency.thread_id.clone()
				} else {
					task.state = .failed
					task.error = 'Session not found'
				}
				cx.complete_task(task)
				agent.protocol.continuations.delete(id)
			}
			'truncate_cancel' {
				// Thread::truncate is an external operation. Its completion arrives
				// only after cancellation, then the current token usage is forwarded.
				continuation.kind = 'truncate_apply'
				continuation.dependency_id = 0
				agent.protocol.continuations[id] = continuation.clone()
				cx.request(HostRequest{
					id:         task.id
					agent_id:   agent.id
					session_id: continuation.session_id.clone()
					kind:       'truncate_thread'
					payload:    {
						'message_id': continuation.message_id.clone()
					}
				})
			}
			else {}
		}
	}
	agent.poll_subagent_runs(mut cx)
	cx.drain_terminal_releases()
}

// The foreign Thread::truncate adapter returns its resulting owned snapshot.
// Forward token usage only after both cancellation and truncation have succeeded.
pub fn (mut agent NativeAgent) complete_truncation(task_id u64, truncated ThreadState, failure ?string, mut cx NativeContext) {
	continuation := agent.protocol.continuations[task_id] or { return }
	if continuation.kind != 'truncate_apply' { return }
	if failure == none {
		if mut session := agent.sessions[continuation.session_id] {
			session.thread = truncated.clone()
			agent.sessions[continuation.session_id] = session.clone()
		}
	}
	agent.complete_protocol_request(task_id, failure, mut cx)
}
