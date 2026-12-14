// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub enum ThreadFeedback {
	positive
	negative
}

pub enum ThreadErrorKind {
	zed_payment_required
	data_retention_consent_required
	refusal
	authentication_required
	rate_limit_exceeded
	server_overloaded
	prompt_too_large
	no_credentials
	stream_error
	authentication_failed
	permission_denied
	provider_rejection
	max_output_tokens
	no_model_selected
	api_error
	other
}

pub struct ThreadError implements IClone {
pub mut:
	kind            ThreadErrorKind
	provider        string
	message         string
	message_present bool
	acp_error_code  ?string
}

// conversation_view.rs:166
pub fn thread_error_from_owned(err ExternalError) ThreadError {
	return thread_error_from_error(&err)
}

// conversation_view.rs:172
pub fn thread_error_from_error(err &ExternalError) ThreadError {
	if err.max_output_tokens { return ThreadError{ kind: .max_output_tokens } }
	if err.no_model_configured { return ThreadError{ kind: .no_model_selected } }
	if err.auth_required {
		message := err.auth_description or { err.auth_display.clone() }
		return ThreadError{ kind: .authentication_required, message: message.clone(), message_present: true }
	}
	if language_error := err.language_model {
		match language_error.kind {
			.provider_rejection {
				match language_error.category {
					.rate_limit {
						return ThreadError{ kind: .rate_limit_exceeded, provider: language_error.provider.clone() }
					}
					.overloaded {
						return ThreadError{ kind: .server_overloaded, provider: language_error.provider.clone() }
					}
					.prompt_too_large { return ThreadError{ kind: .prompt_too_large } }
					.payment_required {
						if language_error.provider == 'Zed' {
							return ThreadError{ kind: .zed_payment_required }
						}
						return ThreadError{ kind: .provider_rejection, message: language_error.message.clone(), message_present: true }
					}
					.authentication {
						return ThreadError{ kind: .authentication_failed, provider: language_error.provider.clone() }
					}
					.permission {
						return ThreadError{ kind: .permission_denied, provider: language_error.provider.clone(), message: language_error.message.clone(), message_present: true }
					}
					.endpoint_not_found {
						return ThreadError{ kind: .api_error, provider: language_error.provider.clone() }
					}
					.invalid_encrypted_content, .content_policy, .invalid_request, .conflict,
					.timeout, .internal_server, .other {
						return ThreadError{ kind: .provider_rejection, message: language_error.message.clone(), message_present: true }
					}
				}
			}
			.no_api_key {
				return ThreadError{ kind: .no_credentials, provider: language_error.provider.clone() }
			}
			.stream_ended_unexpectedly, .api_read_response_error, .deserialize_response,
			.http_send {
				return ThreadError{ kind: .stream_error, provider: language_error.provider.clone() }
			}
			.data_retention_consent_required {
				return ThreadError{ kind: .data_retention_consent_required }
			}
			.other {
				return ThreadError{ kind: .other, message: err.message.clone(), message_present: true }
			}
		}
	}
	return ThreadError{
		kind:            .other
		message:         err.message.clone()
		message_present: true
		acp_error_code:  if code := err.protocol_code { code.clone() } else { none }
	}
}

@[heap]
pub struct Conversation {
pub mut:
	threads               map[string]&acpthread.AcpThread
	permission_requests   map[string][]acpthread.PermissionRequestId
	permission_order      []string
	permission_selections map[string]PermissionSelection
	elicitation_requests  map[string][]string
	elicitation_order     []string
	subscriptions         []ThreadSubscription
	updated_at            ?i64
}

pub struct SessionPermissionRequest implements IClone {
pub mut:
	session_id string
	request    acpthread.PermissionRequest
}

pub struct PendingToolCall implements IClone {
pub mut:
	session_id   string
	tool_call_id string
	options      acpthread.PermissionOptions
}

pub struct SessionPermissionCount implements IClone {
pub mut:
	session_id string
	count      int
}

// conversation_view.rs:315
pub fn (mut self Conversation) register_thread(acp_thread &acpthread.AcpThread, mut cx ViewContext) {
	session_id := acp_thread.session_info.session_id.clone()
	for request in acp_thread.pending_permission_requests() {
		self.add_permission_request(session_id.clone(), acpthread.PermissionRequestId(string(request.id).clone()))
	}
	self.subscriptions << ThreadSubscription{ session_id: session_id.clone() }
	self.threads[session_id.clone()] = acp_thread
	cx.effect(HostEffect{ kind: 'subscribe_conversation_thread', session_id: session_id.clone() })
	cx.notify()
}

// Body of the subscription installed by register_thread. The host dispatches
// each source thread's event with the captured session ID.
pub fn (mut self Conversation) on_thread_event(session_id string, event &acpthread.AcpThreadEvent, mut cx ViewContext) {
	match event.kind {
		.notices_updated { return }
		.tool_authorization_requested {
			self.add_permission_request(session_id.clone(), acpthread.PermissionRequestId(event.id.clone()))
			cx.notify()
		}
		.tool_authorization_received {
			self.permission_selections.delete(event.id.clone())
			if existing := self.permission_requests[session_id] {
				mut requests := []acpthread.PermissionRequestId{}
				for request_id in existing {
					if string(request_id) != event.id {
						requests << acpthread.PermissionRequestId(string(request_id).clone())
					}
				}
				if requests.len == 0 {
					self.permission_requests.delete(session_id.clone())
					index := self.permission_order.index(session_id)
					if index >= 0 { self.permission_order.delete(index) }
				} else {
					self.permission_requests[session_id.clone()] = requests
				}
			}
			cx.notify()
		}
		.elicitation_requested {
			if session_id !in self.elicitation_requests {
				self.elicitation_order << session_id.clone()
			}
			mut requests := self.elicitation_requests[session_id].clone()
			requests << event.id.clone()
			self.elicitation_requests[session_id.clone()] = requests
		}
		.elicitation_responded {
			if existing := self.elicitation_requests[session_id] {
				mut requests := []string{}
				for request_id in existing {
					if request_id != event.id { requests << request_id.clone() }
				}
				if requests.len == 0 {
					self.elicitation_requests.delete(session_id.clone())
					index := self.elicitation_order.index(session_id)
					if index >= 0 { self.elicitation_order.delete(index) }
				} else {
					self.elicitation_requests[session_id.clone()] = requests
				}
			}
		}
		.new_entry, .activity_confirmed_idle, .status_changed, .submission_updated, .title_updated,
		.token_usage_updated, .entry_updated, .entries_removed, .retry, .subagent_spawned,
		.subagent_association_updated, .stopped, .error, .connection_lost, .load_error,
		.prompt_capabilities_updated, .refusal, .available_commands_updated, .mode_updated,
		.config_options_updated, .working_directories_updated, .prompt_updated {
		}
	}
	self.updated_at = cx.now_ms
}

// conversation_view.rs:386
pub fn (mut self Conversation) set_permission_choice(session_id string, request_id acpthread.PermissionRequestId, index int, mut cx ViewContext) {
	request := self.permission_request(session_id.clone(), acpthread.PermissionRequestId(string(request_id).clone()), &cx) or { return }
	request.legacy_options() or { return }
	self.permission_selections[string(request_id).clone()] = PermissionSelection{ kind: .choice, index: index }
	cx.notify()
}

// conversation_view.rs:405
pub fn (mut self Conversation) toggle_permission_pattern(session_id string, request_id acpthread.PermissionRequestId, pattern_index int, mut cx ViewContext) {
	request := self.permission_request(session_id.clone(), acpthread.PermissionRequestId(string(request_id).clone()), &cx) or { return }
	options := request.legacy_options() or { return }
	if options.kind != .dropdown_with_patterns || pattern_index < 0 || pattern_index >= options.patterns.len {
		return
	}
	if existing := self.permission_selections[string(request_id)] {
		if existing.kind == .selected_patterns {
			mut selection := existing.clone()
			selection.toggle_pattern(pattern_index)
			if selection.has_any_checked_patterns() {
				self.permission_selections[string(request_id).clone()] = selection
			} else {
				self.permission_selections.delete(string(request_id).clone())
			}
		} else {
			self.permission_selections[string(request_id).clone()] = PermissionSelection{ kind: .selected_patterns, checked: [pattern_index] }
		}
	} else {
		self.permission_selections[string(request_id).clone()] = PermissionSelection{ kind: .selected_patterns, checked: [pattern_index] }
	}
	cx.notify()
}

// conversation_view.rs:438
pub fn (mut self Conversation) add_permission_request(session_id string, request_id acpthread.PermissionRequestId) {
	if session_id !in self.permission_requests {
		self.permission_order << session_id.clone()
	}
	mut requests := self.permission_requests[session_id].clone()
	if request_id !in requests {
		requests << acpthread.PermissionRequestId(string(request_id).clone())
	}
	self.permission_requests[session_id.clone()] = requests
}

// conversation_view.rs:452
pub fn (self &Conversation) permission_request(session_id string, request_id acpthread.PermissionRequestId, _ &ViewContext) ?acpthread.PermissionRequest {
	acp_thread := self.threads[session_id] or { return none }
	return acp_thread.permission_request(request_id)
}

// conversation_view.rs:464
pub fn (self &Conversation) pending_permission_request_for_session(session_id string, cx &ViewContext) ?acpthread.PermissionRequest {
	requests := self.permission_requests[session_id] or { return none }
	for request_id in requests {
		if request := self.permission_request(session_id.clone(), acpthread.PermissionRequestId(string(request_id).clone()), cx) {
			return request.clone()
		}
	}
	return none
}

// conversation_view.rs:475
pub fn (self &Conversation) pending_permission_request(session_id string, cx &ViewContext) ?SessionPermissionRequest {
	acp_thread := self.threads[session_id] or { return none }
	if acp_thread.parent_session_id != none {
		request := self.pending_permission_request_for_session(session_id.clone(), cx) or { return none }
		return SessionPermissionRequest{ session_id: session_id.clone(), request: request }
	}
	for pending_session_id in self.permission_order {
		if request := self.pending_permission_request_for_session(pending_session_id.clone(), cx) {
			return SessionPermissionRequest{ session_id: pending_session_id.clone(), request: request }
		}
	}
	return none
}

// conversation_view.rs:500
pub fn (self &Conversation) pending_tool_call(session_id string, cx &ViewContext) ?PendingToolCall {
	pending := self.pending_permission_request(session_id, cx) or { return none }
	tool_call_id := pending.request.legacy_tool_call_id() or { return none }
	options := pending.request.legacy_options() or { return none }
	return PendingToolCall{ session_id: pending.session_id.clone(), tool_call_id: tool_call_id, options: options }
}

// conversation_view.rs:513
pub fn (self &Conversation) thread(session_id string) ?&acpthread.AcpThread {
	return self.threads[session_id] or { return none }
}

// conversation_view.rs:517
pub fn (self &Conversation) subagents_awaiting_permission(cx &ViewContext) []SessionPermissionCount {
	mut awaiting := []SessionPermissionCount{}
	for session_id in self.permission_order {
		acp_thread := self.threads[session_id] or { continue }
		count := self.pending_tool_call_count_for_session(session_id.clone(), cx)
		if acp_thread.parent_session_id != none && count > 0 {
			awaiting << SessionPermissionCount{ session_id: session_id.clone(), count: count }
		}
	}
	return awaiting
}

// Returns the first pending tool call request for exactly `session_id`.
// Unlike `pending_tool_call`, this does not use the global FIFO pending
// request for non-subagent sessions.
// conversation_view.rs:535
pub fn (self &Conversation) pending_tool_call_for_session(session_id string, cx &ViewContext) ?string {
	request := self.pending_permission_request_for_session(session_id, cx) or { return none }
	return request.legacy_tool_call_id()
}

// conversation_view.rs:547
pub fn (self &Conversation) pending_tool_call_count_for_session(session_id string, cx &ViewContext) int {
	requests := self.permission_requests[session_id] or { return 0 }
	mut count := 0
	for request_id in requests {
		if request := self.permission_request(session_id.clone(), acpthread.PermissionRequestId(string(request_id).clone()), cx) {
			if request.legacy_tool_call_id() != none { count++ }
		}
	}
	return count
}

// conversation_view.rs:565. A bool preserves Option<()> success/absence.
pub fn (mut self Conversation) respond_to_elicitation(session_id string, elicitation_id string, response acpthread.AcpCreateElicitationResponse, mut cx ViewContext) bool {
	mut acp_thread := self.threads[session_id] or { return false }
	acp_thread.respond_to_elicitation(elicitation_id, response, mut cx.acp)
	return true
}

// conversation_view.rs:579
pub fn (mut self Conversation) authorize_pending_tool_call(session_id string, kind acpthread.PermissionOptionKind, mut cx ViewContext) bool {
	pending := self.pending_permission_request(session_id, &cx) or { return false }
	options := pending.request.legacy_options() or { return false }
	option := permission_option_for_action(&options, kind) or { return false }
	self.authorize_permission_request(pending.session_id.clone(), acpthread.PermissionRequestId(string(pending.request.id).clone()), acpthread.new_selected_permission(option.id.clone(), option.kind), mut cx)
	return true
}

// conversation_view.rs:596
pub fn (mut self Conversation) authorize_with_granularity(session_id string, request_id acpthread.PermissionRequestId, is_allow bool, mut cx ViewContext) bool {
	request := self.permission_request(session_id.clone(), acpthread.PermissionRequestId(string(request_id).clone()), &cx) or { return false }
	options := request.legacy_options() or { return false }
	selection := if stored := self.permission_selections[string(request_id)] {
		?PermissionSelection(stored.clone())
	} else {
		none
	}
	outcome := resolve_outcome_from_selection(&options, selection, is_allow) or { return false }
	self.authorize_permission_request(session_id.clone(), acpthread.PermissionRequestId(string(request_id).clone()), outcome, mut cx)
	return true
}

// conversation_view.rs:631
pub fn (mut self Conversation) authorize_permission_request(session_id string, request_id acpthread.PermissionRequestId, outcome acpthread.SelectedPermissionOutcome, mut cx ViewContext) {
	mut acp_thread := self.threads[session_id] or { return }
	request := acp_thread.permission_request(acpthread.PermissionRequestId(string(request_id).clone())) or { return }
	request.legacy_options() or { return }
	cx.effect(HostEffect{
		kind:       'Agent Tool Call Authorized'
		session_id: acp_thread.session_info.session_id.clone()
		request_id: string(request_id).clone()
		payload:    {
			'agent':  acp_thread.connection.telemetry_id.clone()
			'option': outcome.option_kind.str()
		}
	})
	acp_thread.authorize_permission_request(request_id, outcome, mut cx.acp)
	cx.notify()
}

// conversation_view.rs:665
pub fn (mut self Conversation) select_permission_option(session_id string, request_id acpthread.PermissionRequestId, option_id string, mut cx ViewContext) {
	mut acp_thread := self.threads[session_id] or { return }
	acp_thread.select_permission_option(request_id, option_id, mut cx.acp)
	cx.notify()
}

// conversation_view.rs:681
pub fn (mut self Conversation) cancel_permission_request(session_id string, request_id acpthread.PermissionRequestId, mut cx ViewContext) {
	mut acp_thread := self.threads[session_id] or { return }
	acp_thread.cancel_permission_request(request_id, mut cx.acp)
	cx.notify()
}

// conversation_view.rs:696
pub fn (mut self Conversation) set_work_dirs(work_dirs []string, mut cx ViewContext) {
	for _, mut acp_thread in self.threads {
		acp_thread.set_work_dirs(work_dirs.clone(), mut cx.acp)
	}
}

// conversation_view.rs:709
pub fn permission_option_for_action(options &acpthread.PermissionOptions, kind acpthread.PermissionOptionKind) ?acpthread.PermissionOption {
	if kind == .allow_always && options.kind == .flat {
		for option in options.options {
			if option.id == acpthread.SandboxPermission.allow_always.as_id() {
				return option.clone()
			}
		}
	}
	return options.first_option_of_kind(kind)
}

// conversation_view.rs:729
pub fn resolve_outcome_from_selection(options &acpthread.PermissionOptions, selection ?PermissionSelection, is_allow bool) ?acpthread.SelectedPermissionOutcome {
	if options.kind == .flat {
		kind := if is_allow {
			acpthread.PermissionOptionKind.allow_once
		} else {
			acpthread.PermissionOptionKind.reject_once
		}
		option := options.first_option_of_kind(kind) or { return none }
		return acpthread.new_selected_permission(option.id.clone(), option.kind)
	}
	// When in per-command pattern mode, use the checked patterns.
	mut selected_index := if options.choices.len > 0 { options.choices.len - 1 } else { 0 }
	if selected := selection {
		if selected.kind == .selected_patterns {
			if outcome := options.build_outcome_for_checked_patterns(selected.checked.clone(), is_allow) {
				return outcome
			}
		}
		if index := selected.choice_index() { selected_index = index }
	}
	// Use the selected granularity choice ("Always for terminal" or "Only this time").
	if options.choices.len == 0 { return none }
	if selected_index < 0 || selected_index >= options.choices.len {
		selected_index = options.choices.len - 1
	}
	return options.choices[selected_index].build_outcome(is_allow)
}

// conversation_view.rs:766
pub fn subagent_sessions_referenced_by_tool_calls(acp_thread &acpthread.AcpThread) []string {
	mut sessions := []string{}
	for entry in acp_thread.entries {
		if entry.kind == .tool_call {
			if info := entry.tool_call.subagent_session_info { sessions << info.session_id.clone() }
		}
	}
	return sessions
}

// conversation_view.rs:778
pub fn affects_thread_metadata(event &acpthread.AcpThreadEvent) bool {
	return match event.kind {
		.new_entry, .title_updated, .tool_authorization_requested, .tool_authorization_received,
		.elicitation_requested, .elicitation_responded, .stopped, .error, .connection_lost,
		.load_error, .refusal, .working_directories_updated {
			true
		}
		// --
		.entry_updated, .activity_confirmed_idle, .status_changed, .submission_updated,
		.entries_removed, .retry, .token_usage_updated, .prompt_capabilities_updated,
		.available_commands_updated, .mode_updated, .config_options_updated, .subagent_spawned,
		.subagent_association_updated, .notices_updated, .prompt_updated {
			false
		}
	}
}

pub struct RootThreadUpdated {}

pub struct StateChange {}

pub enum AcpServerViewEvent {
	active_thread_changed
}
