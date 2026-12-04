// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub enum Operation {
	agent_id
	telemetry_id
	agent_version
	description_format
	shutdown
	new_session
	supports_load_session
	load_session
	supports_close_session
	announces_subagents
	answers_permission_requests_on_cancel
	should_close_sessions_on_release
	close_session
	supports_resume_session
	resume_session
	supports_session_history
	supports_session_additional_directories
	auth_status
	refresh_auth_status
	terminal_auth_task
	authenticate
	supports_logout
	logout
	client_user_message_ids
	receipt_submissions
	validate_prompt_content
	prompt
	retry
	cancel
	cancel_tool_call
	cancel_terminal
	request_elicitations
	truncate
	set_title
	model_selector
	telemetry
	session_modes
	session_config_options
	session_list
	truncate_run
	client_new_id
	client_prompt
	receipt_submit
	receipt_supports_retry
	receipt_retry
	retry_run
	set_title_run
	thread_data
	current_mode
	all_modes
	set_mode
	config_options
	config_description_format
	config_is_read_only
	set_config_option
	config_watch
	list_sessions
	supports_delete
	delete_session
	delete_sessions
	list_watch
	notify_refresh
	list_models
	select_model
	mark_thread_only
	selected_model
	favorite_model_ids
	toggle_favorite_model
	model_watch
	should_render_footer
}

pub struct NativeRequest implements Owned, Drop {
pub mut:
	texts          []SharedText
	entities       []Entity
	work_dirs      []PathList
	titles         []SharedText
	prompts        []PromptRequest
	client_ids     []ClientUserMessageId
	content        []ContentBlock
	list_requests  []AgentSessionListRequest
	json           []JsonValue
	model_ids      []AgentModelId
	flag           bool
	thread_context voidptr = unsafe { nil }
mut:
	released bool
}

pub struct NativeReply implements Owned, Drop {
pub mut:
	flag           bool
	format         AgentDescriptionFormat
	texts          []SharedText
	handles        []SharedHandle
	entities       []Entity
	receivers      []WatchReceiver
	tasks          []Task
	modes          []SessionConfigSelectOption
	config_options []SessionConfigOption
	model_ids      []AgentModelId
mut:
	released bool
}

pub struct AgentHooks implements Owned {
pub:
	// Presence means the external trait implementation overrides that default.
	overrides              map[Operation]bool
	auth_methods_installed bool
	auth_methods           []AuthMethod
	query                  fn (&SharedHandle, Operation, &NativeRequest, &App) !NativeReply = missing_query
	task                   fn (SharedHandle, Operation, NativeRequest, &App) !Task          = missing_agent_task
	notify                 fn (&SharedHandle, Operation, &NativeRequest, &App) !            = missing_notify
}

fn missing_query(handle &SharedHandle, operation Operation, request &NativeRequest, app &App) !NativeReply {
	return error('Missing dependency: Agent capability query ${operation}')
}

fn missing_agent_task(handle SharedHandle, operation Operation, request NativeRequest, app &App) !Task {
	defer {
		drop_owned(handle)
		drop_owned(request)
	}
	return error('Missing dependency: Agent capability task ${operation}')
}

fn missing_notify(handle &SharedHandle, operation Operation, request &NativeRequest, app &App) ! {
	return error('Missing dependency: Agent capability operation ${operation}')
}

fn (handle &SharedHandle) overrides(operation Operation) bool {
	return handle.hooks().overrides[operation] or { false }
}

fn query(handle &SharedHandle, operation Operation, request NativeRequest, app &App) NativeReply {
	defer { drop_owned(request) }
	return handle.hooks().query(handle, operation, &request, app) or { panic(err) }
}

fn bool_override(handle &SharedHandle, operation Operation, default_value bool) bool {
	if !handle.overrides(operation) { return default_value }
	reply := query(handle, operation, NativeRequest{}, &App{})
	result := reply.flag
	drop_owned(reply)
	return result
}

fn invoke_task(handle SharedHandle, operation Operation, request NativeRequest, kind TaskKind, app &App) Task {
	invoke := handle.hooks().task
	mut result := invoke(handle, operation, request, app) or { return ready_error(kind, err.msg()) }
	if result.expected != kind {
		result.drop()
		return ready_error(kind, 'ACP task adapter returned the wrong result type')
	}
	return result
}

fn notify(handle &SharedHandle, operation Operation, request NativeRequest, app &App) ! {
	defer { drop_owned(request) }
	handle.hooks().notify(handle, operation, &request, app)!
}

fn optional_query(handle &SharedHandle, operation Operation, request NativeRequest, app &App) NativeReply {
	if !handle.overrides(operation) {
		drop_owned(request)
		return NativeReply{}
	}
	return query(handle, operation, request, app)
}

fn text_query(handle &SharedHandle, operation Operation) SharedText {
	mut reply := query(handle, operation, NativeRequest{}, &App{})
	defer { drop_owned(reply) }
	if reply.texts.len != 1 { panic('ACP adapter ${operation} requires one identifier') }
	return reply.texts.pop()
}

@[markused]
pub fn (mut request NativeRequest) drop() {
	if request.released { return }
	request.released = true
	for request.texts.len > 0 {
		value := request.texts.pop()
		drop_owned(value)
	}
	unsafe { request.texts.free() }
	for request.entities.len > 0 {
		value := request.entities.pop()
		drop_owned(value)
	}
	unsafe { request.entities.free() }
	for request.work_dirs.len > 0 {
		value := request.work_dirs.pop()
		drop_owned(value)
	}
	unsafe { request.work_dirs.free() }
	for request.titles.len > 0 {
		value := request.titles.pop()
		drop_owned(value)
	}
	unsafe { request.titles.free() }
	for request.prompts.len > 0 {
		value := request.prompts.pop()
		drop_owned(value)
	}
	unsafe { request.prompts.free() }
	for request.client_ids.len > 0 {
		value := request.client_ids.pop()
		drop_owned(value)
	}
	unsafe { request.client_ids.free() }
	for request.content.len > 0 {
		value := request.content.pop()
		drop_owned(value)
	}
	unsafe { request.content.free() }
	for request.list_requests.len > 0 {
		value := request.list_requests.pop()
		drop_owned(value)
	}
	unsafe { request.list_requests.free() }
	for request.json.len > 0 {
		value := request.json.pop()
		drop_owned(value)
	}
	unsafe { request.json.free() }
	for request.model_ids.len > 0 {
		value := request.model_ids.pop()
		drop_owned(value)
	}
	unsafe { request.model_ids.free() }
}

@[markused]
pub fn (mut reply NativeReply) drop() {
	if reply.released { return }
	reply.released = true
	for reply.texts.len > 0 {
		value := reply.texts.pop()
		drop_owned(value)
	}
	unsafe { reply.texts.free() }
	for reply.handles.len > 0 {
		value := reply.handles.pop()
		drop_owned(value)
	}
	unsafe { reply.handles.free() }
	for reply.entities.len > 0 {
		value := reply.entities.pop()
		drop_owned(value)
	}
	unsafe { reply.entities.free() }
	for reply.receivers.len > 0 {
		value := reply.receivers.pop()
		drop_owned(value)
	}
	unsafe { reply.receivers.free() }
	for reply.tasks.len > 0 {
		value := reply.tasks.pop()
		drop_owned(value)
	}
	unsafe { reply.tasks.free() }
	for reply.modes.len > 0 {
		value := reply.modes.pop()
		drop_owned(value)
	}
	unsafe { reply.modes.free() }
	for reply.config_options.len > 0 {
		value := reply.config_options.pop()
		drop_owned(value)
	}
	unsafe { reply.config_options.free() }
	for reply.model_ids.len > 0 {
		value := reply.model_ids.pop()
		drop_owned(value)
	}
	unsafe { reply.model_ids.free() }
}
