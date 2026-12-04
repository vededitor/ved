// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub fn (connection &AgentConnection) agent_id() SharedText {
	return text_query(&connection.handle, .agent_id)
}

pub fn (connection &AgentConnection) telemetry_id() SharedText {
	return text_query(&connection.handle, .telemetry_id)
}

pub fn (connection &AgentConnection) should_close_sessions_on_release() bool {
	if connection.handle.overrides(.should_close_sessions_on_release) {
		return bool_override(&connection.handle, .should_close_sessions_on_release, false)
	}
	return connection.supports_close_session()
}

pub fn (connection &AgentConnection) supports_session_history() bool {
	if connection.handle.overrides(.supports_session_history) {
		return bool_override(&connection.handle, .supports_session_history, false)
	}
	return connection.supports_load_session() || connection.supports_resume_session()
}

pub fn (connection &AgentConnection) agent_version() []SharedText {
	mut reply := optional_query(&connection.handle, .agent_version, NativeRequest{}, &App{})
	defer { drop_owned(reply) }
	if reply.texts.len == 0 { return []SharedText{} }
	return [reply.texts.pop()]
}

pub fn (connection &AgentConnection) description_format() AgentDescriptionFormat {
	if !connection.handle.overrides(.description_format) { return .plain_text }
	reply := query(&connection.handle, .description_format, NativeRequest{}, &App{})
	result := reply.format
	drop_owned(reply)
	return result
}

pub fn (connection &AgentConnection) shutdown() {
	if connection.handle.overrides(.shutdown) {
		notify(&connection.handle, .shutdown, NativeRequest{}, &App{}) or { panic(err) }
	}
}

pub fn (connection AgentConnection) new_session(project Entity, work_dirs PathList, app &App) Task {
	return invoke_task(connection.handle, .new_session, NativeRequest{ entities: [project], work_dirs: [work_dirs] }, .thread, app)
}

pub fn (connection AgentConnection) close_session(session_id &SharedText, app &App) Task {
	if !connection.handle.overrides(.close_session) {
		drop_owned(connection)
		return ready_error(.unit, 'Closing sessions is not supported')
	}
	return invoke_task(connection.handle, .close_session, NativeRequest{ texts: [session_id.clone()] }, .unit, app)
}

pub fn (connection &'a AgentConnection) auth_methods['a]() &'a []AuthMethod {
	if !connection.handle.hooks().auth_methods_installed {
		panic('Missing dependency: AgentConnection::auth_methods')
	}
	return &connection.handle.hooks().auth_methods
}

pub fn (connection &AgentConnection) auth_status() []WatchReceiver {
	mut reply := optional_query(&connection.handle, .auth_status, NativeRequest{}, &App{})
	defer { drop_owned(reply) }
	if reply.receivers.len == 0 { return []WatchReceiver{} }
	return [reply.receivers.pop()]
}

pub fn (connection &AgentConnection) refresh_auth_status(app &App) {
	if connection.handle.overrides(.refresh_auth_status) {
		notify(&connection.handle, .refresh_auth_status, NativeRequest{}, app) or { panic(err) }
	}
}

pub fn (connection &AgentConnection) terminal_auth_task(method &SharedText, app &App) []Task {
	mut reply := optional_query(&connection.handle, .terminal_auth_task, NativeRequest{ texts: [method.clone()] }, app)
	defer { drop_owned(reply) }
	if reply.tasks.len == 0 { return []Task{} }
	return [reply.tasks.pop()]
}

pub fn (connection &AgentConnection) authenticate(method SharedText, app &App) Task {
	return invoke_task(connection.handle.clone(), .authenticate, NativeRequest{ texts: [method] }, .unit, app)
}

pub fn (connection &AgentConnection) logout(app &App) Task {
	if !connection.handle.overrides(.logout) {
		return ready_error(.unit, 'Logout is not supported')
	}
	return invoke_task(connection.handle.clone(), .logout, NativeRequest{}, .unit, app)
}

pub fn (connection &AgentConnection) validate_prompt_content(content &[]ContentBlock) ! {
	if !connection.handle.overrides(.validate_prompt_content) { return }
	mut owned := []ContentBlock{}
	for i in 0 .. content.len { owned << ContentBlock{ json: (*content)[i].json.clone() } }
	notify(&connection.handle, .validate_prompt_content, NativeRequest{ content: owned }, &App{})!
}

pub fn (connection &AgentConnection) prompt(params PromptRequest, app &App) Task {
	request := NativeRequest{ prompts: [params] }
	if !connection.handle.overrides(.prompt) {
		drop_owned(request)
		return ready_error(.prompt, 'This agent does not support completion-based prompts')
	}
	return invoke_task(connection.handle.clone(), .prompt, request, .prompt, app)
}

pub fn (connection &AgentConnection) cancel(session_id &SharedText, app &App) ! {
	notify(&connection.handle, .cancel, NativeRequest{ texts: [session_id.clone()] }, app)!
}

pub fn (connection &AgentConnection) request_elicitations() []Entity {
	mut reply := optional_query(&connection.handle, .request_elicitations, NativeRequest{}, &App{})
	defer { drop_owned(reply) }
	if reply.entities.len == 0 { return []Entity{} }
	return [reply.entities.pop()]
}

pub fn (connection &AgentConnection) supports_load_session() bool {
	return bool_override(&connection.handle, .supports_load_session, false)
}

pub fn (connection &AgentConnection) supports_close_session() bool {
	return bool_override(&connection.handle, .supports_close_session, false)
}

pub fn (connection &AgentConnection) announces_subagents() bool {
	return bool_override(&connection.handle, .announces_subagents, false)
}

pub fn (connection &AgentConnection) answers_permission_requests_on_cancel() bool {
	return bool_override(&connection.handle, .answers_permission_requests_on_cancel, true)
}

pub fn (connection &AgentConnection) supports_resume_session() bool {
	return bool_override(&connection.handle, .supports_resume_session, false)
}

pub fn (connection &AgentConnection) supports_session_additional_directories() bool {
	return bool_override(&connection.handle, .supports_session_additional_directories, false)
}

pub fn (connection &AgentConnection) supports_logout() bool {
	return bool_override(&connection.handle, .supports_logout, false)
}

pub fn (connection AgentConnection) load_session(session_id SharedText, project Entity, work_dirs PathList, title []SharedText, app &App) Task {
	request := NativeRequest{ texts: [session_id], entities: [project], work_dirs: [work_dirs], titles: title }
	if !connection.handle.overrides(.load_session) {
		drop_owned(request)
		drop_owned(connection)
		return ready_error(.thread, 'Loading sessions is not supported')
	}
	return invoke_task(connection.handle, .load_session, request, .thread, app)
}

pub fn (connection AgentConnection) resume_session(session_id SharedText, project Entity, work_dirs PathList, title []SharedText, app &App) Task {
	request := NativeRequest{ texts: [session_id], entities: [project], work_dirs: [work_dirs], titles: title }
	if !connection.handle.overrides(.resume_session) {
		drop_owned(request)
		drop_owned(connection)
		return ready_error(.thread, 'Resuming sessions is not supported')
	}
	return invoke_task(connection.handle, .resume_session, request, .thread, app)
}

pub fn (connection &AgentConnection) cancel_tool_call(session_id &SharedText, tool_call_id &SharedText, app &App) Task {
	if !connection.handle.overrides(.cancel_tool_call) {
		return ready_error(.unit, 'Cancelling tool calls is not supported')
	}
	return invoke_task(connection.handle.clone(), .cancel_tool_call, NativeRequest{
		texts: [
			session_id.clone(),
			tool_call_id.clone(),
		]
	}, .unit, app)
}

pub fn (connection &AgentConnection) cancel_terminal(session_id &SharedText, terminal_id &SharedText, app &App) Task {
	if !connection.handle.overrides(.cancel_terminal) {
		return ready_error(.unit, 'Cancelling terminals is not supported')
	}
	return invoke_task(connection.handle.clone(), .cancel_terminal, NativeRequest{
		texts: [
			session_id.clone(),
			terminal_id.clone(),
		]
	}, .unit, app)
}

pub fn (connection &AgentConnection) client_user_message_ids(app &App) []AgentSessionClientUserMessageIds {
	mut reply := optional_query(&connection.handle, .client_user_message_ids, NativeRequest{}, app)
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentSessionClientUserMessageIds{} }
	return [AgentSessionClientUserMessageIds{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) receipt_submissions(session_id &SharedText, app &App) []ReceiptSessionSubmissions {
	mut reply := optional_query(&connection.handle, .receipt_submissions, NativeRequest{ texts: [session_id.clone()] }, app)
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []ReceiptSessionSubmissions{} }
	return [ReceiptSessionSubmissions{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) retry(session_id &SharedText, app &App) []AgentSessionRetry {
	mut reply := optional_query(&connection.handle, .retry, NativeRequest{ texts: [session_id.clone()] }, app)
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentSessionRetry{} }
	return [AgentSessionRetry{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) truncate(session_id &SharedText, app &App) []AgentSessionTruncate {
	mut reply := optional_query(&connection.handle, .truncate, NativeRequest{ texts: [session_id.clone()] }, app)
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentSessionTruncate{} }
	return [AgentSessionTruncate{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) set_title(session_id &SharedText, app &App) []AgentSessionSetTitle {
	mut reply := optional_query(&connection.handle, .set_title, NativeRequest{ texts: [session_id.clone()] }, app)
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentSessionSetTitle{} }
	return [AgentSessionSetTitle{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) model_selector(session_id &SharedText) []AgentModelSelector {
	mut reply := optional_query(&connection.handle, .model_selector, NativeRequest{ texts: [session_id.clone()] }, &App{})
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentModelSelector{} }
	return [AgentModelSelector{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) telemetry() []AgentTelemetry {
	mut reply := optional_query(&connection.handle, .telemetry, NativeRequest{}, &App{})
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentTelemetry{} }
	return [AgentTelemetry{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) session_modes(session_id &SharedText, app &App) []AgentSessionModes {
	mut reply := optional_query(&connection.handle, .session_modes, NativeRequest{ texts: [session_id.clone()] }, app)
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentSessionModes{} }
	return [AgentSessionModes{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) session_config_options(session_id &SharedText, app &App) []AgentSessionConfigOptions {
	mut reply := optional_query(&connection.handle, .session_config_options, NativeRequest{ texts: [session_id.clone()] }, app)
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentSessionConfigOptions{} }
	return [AgentSessionConfigOptions{ handle: reply.handles.pop() }]
}

pub fn (connection &AgentConnection) session_list(app &App) []AgentSessionList {
	mut reply := optional_query(&connection.handle, .session_list, NativeRequest{}, app)
	defer { drop_owned(reply) }
	if reply.handles.len == 0 { return []AgentSessionList{} }
	return [AgentSessionList{ handle: reply.handles.pop() }]
}
