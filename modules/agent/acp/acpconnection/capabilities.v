// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub fn (capability &AgentSessionTruncate) run(client_user_message_id ClientUserMessageId, app &App) Task {
	return invoke_task(capability.handle.clone(), .truncate_run, NativeRequest{ client_ids: [client_user_message_id] }, .unit, app)
}

pub fn (capability &AgentSessionClientUserMessageIds) prompt(client_user_message_id ClientUserMessageId, params PromptRequest, app &App) Task {
	return invoke_task(capability.handle.clone(), .client_prompt, NativeRequest{ client_ids: [client_user_message_id], prompts: [params] }, .prompt, app)
}

pub fn (capability &AgentSessionRetry) run(app &App) Task {
	return invoke_task(capability.handle.clone(), .retry_run, NativeRequest{}, .prompt, app)
}

pub fn (capability &AgentSessionSetTitle) run(title SharedText, app &App) Task {
	return invoke_task(capability.handle.clone(), .set_title_run, NativeRequest{ texts: [title] }, .unit, app)
}

pub fn (capability &AgentTelemetry) thread_data(session_id &SharedText, app &App) Task {
	return invoke_task(capability.handle.clone(), .thread_data, NativeRequest{ texts: [session_id.clone()] }, .json, app)
}

pub fn (capability &AgentSessionModes) set_mode(mode SharedText, app &App) Task {
	return invoke_task(capability.handle.clone(), .set_mode, NativeRequest{ texts: [mode] }, .unit, app)
}

pub fn (capability &AgentSessionConfigOptions) set_config_option(config_id SharedText, value JsonValue, app &App) Task {
	return invoke_task(capability.handle.clone(), .set_config_option, NativeRequest{ texts: [config_id], json: [value] }, .config_options, app)
}

pub fn (capability &AgentSessionList) list_sessions(request AgentSessionListRequest, app &App) Task {
	return invoke_task(capability.handle.clone(), .list_sessions, NativeRequest{ list_requests: [request] }, .session_list, app)
}

pub fn (capability &AgentModelSelector) list_models(app &App) Task {
	return invoke_task(capability.handle.clone(), .list_models, NativeRequest{}, .model_list, app)
}

pub fn (capability &AgentModelSelector) select_model(model_id AgentModelId, app &App) Task {
	return invoke_task(capability.handle.clone(), .select_model, NativeRequest{ model_ids: [model_id] }, .unit, app)
}

pub fn (capability &AgentModelSelector) selected_model(app &App) Task {
	return invoke_task(capability.handle.clone(), .selected_model, NativeRequest{}, .model, app)
}

pub fn (capability &AgentSessionClientUserMessageIds) new_id() ClientUserMessageId {
	if !capability.handle.overrides(.client_new_id) { return new_client_user_message_id() }
	return ClientUserMessageId{ value: text_query(&capability.handle, .client_new_id) }
}

pub fn (capability &ReceiptSessionSubmissions) submit(content []ContentBlock, context &ThreadContext) ReceiptSubmission {
	return ReceiptSubmission{ task: invoke_task(capability.handle.clone(), .receipt_submit, NativeRequest{ content: content, thread_context: context.thread_context }, .receipt, &context.app) }
}

pub fn (capability &ReceiptSessionSubmissions) supports_retry() bool {
	return bool_override(&capability.handle, .receipt_supports_retry, false)
}

pub fn (capability &ReceiptSessionSubmissions) retry(context &ThreadContext) ReceiptSubmission {
	if !capability.handle.overrides(.receipt_retry) {
		return ReceiptSubmission{ task: ready_error(.receipt, 'Receipt-driven retry is not supported') }
	}
	return ReceiptSubmission{ task: invoke_task(capability.handle.clone(), .receipt_retry, NativeRequest{ thread_context: context.thread_context }, .receipt, &context.app) }
}

pub fn (capability &AgentSessionModes) current_mode() SharedText {
	return text_query(&capability.handle, .current_mode)
}

pub fn (capability &AgentSessionModes) all_modes() []SessionConfigSelectOption {
	mut reply := query(&capability.handle, .all_modes, NativeRequest{}, &App{})
	defer { drop_owned(reply) }
	mut values := []SessionConfigSelectOption{}
	for reply.modes.len > 0 { values << reply.modes.pop() }
	values.reverse_in_place()
	return values
}

pub fn (capability &AgentSessionConfigOptions) config_options() []SessionConfigOption {
	mut reply := query(&capability.handle, .config_options, NativeRequest{}, &App{})
	defer { drop_owned(reply) }
	mut values := []SessionConfigOption{}
	for reply.config_options.len > 0 { values << reply.config_options.pop() }
	values.reverse_in_place()
	return values
}

pub fn (capability &AgentSessionConfigOptions) description_format() AgentDescriptionFormat {
	if !capability.handle.overrides(.config_description_format) { return .plain_text }
	reply := query(&capability.handle, .config_description_format, NativeRequest{}, &App{})
	result := reply.format
	drop_owned(reply)
	return result
}

pub fn (capability &AgentSessionConfigOptions) is_read_only() bool {
	return bool_override(&capability.handle, .config_is_read_only, false)
}

pub fn (capability &AgentSessionList) supports_delete() bool {
	return bool_override(&capability.handle, .supports_delete, false)
}

pub fn (capability &AgentSessionList) delete_session(session_id &SharedText, app &App) Task {
	if !capability.handle.overrides(.delete_session) {
		return ready_error(.unit, 'delete_session not supported')
	}
	return invoke_task(capability.handle.clone(), .delete_session, NativeRequest{ texts: [session_id.clone()] }, .unit, app)
}

pub fn (capability &AgentSessionList) delete_sessions(app &App) Task {
	if !capability.handle.overrides(.delete_sessions) {
		return ready_error(.unit, 'delete_sessions not supported')
	}
	return invoke_task(capability.handle.clone(), .delete_sessions, NativeRequest{}, .unit, app)
}

pub fn (capability &AgentSessionList) notify_refresh() {
	if capability.handle.overrides(.notify_refresh) {
		notify(&capability.handle, .notify_refresh, NativeRequest{}, &App{}) or { panic(err) }
	}
}

pub fn (capability &AgentModelSelector) mark_thread_only(app &App) {
	if capability.handle.overrides(.mark_thread_only) {
		notify(&capability.handle, .mark_thread_only, NativeRequest{}, app) or { panic(err) }
	}
}

pub fn (capability &AgentModelSelector) favorite_model_ids(app &App) ModelIdSet {
	mut reply := optional_query(&capability.handle, .favorite_model_ids, NativeRequest{}, app)
	defer { drop_owned(reply) }
	mut values := []AgentModelId{}
	for reply.model_ids.len > 0 { values << reply.model_ids.pop() }
	values.reverse_in_place()
	return ModelIdSet{ values: values }
}

pub fn (capability &AgentModelSelector) toggle_favorite_model(model_id AgentModelId, should_be_favorite bool, app &App) {
	request := NativeRequest{ model_ids: [model_id], flag: should_be_favorite }
	if capability.handle.overrides(.toggle_favorite_model) {
		notify(&capability.handle, .toggle_favorite_model, request, app) or { panic(err) }
	} else {
		drop_owned(request)
	}
}

pub fn (capability &AgentModelSelector) should_render_footer() bool {
	return bool_override(&capability.handle, .should_render_footer, false)
}

pub fn (capability &AgentSessionConfigOptions) watch(app &App) []WatchReceiver {
	mut reply := optional_query(&capability.handle, .config_watch, NativeRequest{}, app)
	defer { drop_owned(reply) }
	if reply.receivers.len == 0 { return []WatchReceiver{} }
	return [reply.receivers.pop()]
}

pub fn (capability &AgentSessionList) watch(app &App) []WatchReceiver {
	mut reply := optional_query(&capability.handle, .list_watch, NativeRequest{}, app)
	defer { drop_owned(reply) }
	if reply.receivers.len == 0 { return []WatchReceiver{} }
	return [reply.receivers.pop()]
}

pub fn (capability &AgentModelSelector) watch(app &App) []WatchReceiver {
	mut reply := optional_query(&capability.handle, .model_watch, NativeRequest{}, app)
	defer { drop_owned(reply) }
	if reply.receivers.len == 0 { return []WatchReceiver{} }
	return [reply.receivers.pop()]
}
