// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

fn permission_clone_string(value ?string) ?string {
	if present := value { return present.clone() }
	return none
}

pub fn (value &ToolPermissionContext) clone() ToolPermissionContext {
	return ToolPermissionContext{ tool_name: value.tool_name.clone(), input_values: value.input_values.clone(), scope: value.scope }
}

pub fn (value &PermissionOption) clone() PermissionOption {
	return PermissionOption{ option_id: value.option_id.clone(), name: value.name.clone(), kind: value.kind }
}

pub fn (value &PermissionOptionChoice) clone() PermissionOptionChoice {
	return PermissionOptionChoice{ allow: value.allow.clone(), deny: value.deny.clone(), sub_patterns: value.sub_patterns.clone() }
}

pub fn (value &PermissionOptions) clone() PermissionOptions {
	mut c_flat := []PermissionOption{}
	for item in value.flat { c_flat << item.clone() }
	mut c_choices := []PermissionOptionChoice{}
	for item in value.choices { c_choices << item.clone() }
	return PermissionOptions{ kind: value.kind, flat: c_flat, choices: c_choices, patterns: value.patterns.clone(), tool_name: value.tool_name.clone() }
}

pub fn (value &SelectedPermissionOutcome) clone() SelectedPermissionOutcome {
	mut c_params := ?[]string(none)
	if present := value.params { c_params = present.clone() }
	return SelectedPermissionOutcome{ option_id: value.option_id.clone(), kind: value.kind, params: c_params }
}

pub fn (value &ExtractedPermissionPattern) clone() ExtractedPermissionPattern {
	mut c_pattern := ?string(none)
	if present := value.pattern { c_pattern = present.clone() }
	mut c_display := ?string(none)
	if present := value.display { c_display = present.clone() }
	return ExtractedPermissionPattern{ pattern: c_pattern, display: c_display }
}

pub fn (value &PermissionCheck) clone() PermissionCheck {
	return PermissionCheck{ tool_name: value.tool_name.clone(), input_values: value.input_values.clone() }
}

pub fn (value &PermissionDecision) clone() PermissionDecision {
	return PermissionDecision{ mode: value.mode, reason: value.reason.clone() }
}

pub fn (value &SandboxWritePath) clone() SandboxWritePath {
	return SandboxWritePath{ requested: value.requested.clone(), resolved: value.resolved.clone() }
}

pub fn (value &SandboxRequest) clone() SandboxRequest {
	mut c_write_paths := []SandboxWritePath{}
	for item in value.write_paths { c_write_paths << item.clone() }
	return SandboxRequest{ network: value.network, network_hosts: value.network_hosts.clone(), allow_fs_write_all: value.allow_fs_write_all, unsandboxed: value.unsandboxed, write_paths: c_write_paths }
}

pub fn (value &SandboxGrantSnapshot) clone() SandboxGrantSnapshot {
	mut c_requests := []SandboxRequest{}
	for item in value.requests { c_requests << item.clone() }
	return SandboxGrantSnapshot{ requests: c_requests, fallback_granted: value.fallback_granted, unsandboxed_granted: value.unsandboxed_granted }
}

pub fn (value &ParsedPermissionHost) clone() ParsedPermissionHost {
	mut c_pattern := ?string(none)
	if present := value.pattern { c_pattern = present.clone() }
	return ParsedPermissionHost{ pattern: c_pattern }
}

pub fn (value &PermissionStreamConfig) clone() PermissionStreamConfig {
	mut c_weak_thread_id := ?string(none)
	if present := value.weak_thread_id { c_weak_thread_id = present.clone() }
	return PermissionStreamConfig{ tool_use_id: value.tool_use_id.clone(), tool_call_id: value.tool_call_id.clone(), event_stream_id: value.event_stream_id, filesystem_available: value.filesystem_available, grants_id: value.grants_id, weak_thread_id: c_weak_thread_id }
}

pub fn (value &PermissionAuthorizationDetails) clone() PermissionAuthorizationDetails {
	mut c_command := ?string(none)
	if present := value.command { c_command = present.clone() }
	mut c_docs_section := ?string(none)
	if present := value.docs_section { c_docs_section = present.clone() }
	return PermissionAuthorizationDetails{ command: c_command, reason: value.reason.clone(), docs_section: c_docs_section, request: value.request.clone(), fallback: value.fallback }
}

pub fn (value &PermissionToolCallUpdate) clone() PermissionToolCallUpdate {
	mut c_title := ?string(none)
	if present := value.title { c_title = present.clone() }
	mut c_content := ?[]string(none)
	if present := value.content { c_content = present.clone() }
	mut c_details := ?PermissionAuthorizationDetails(none)
	if present := value.details { c_details = present.clone() }
	return PermissionToolCallUpdate{ id: value.id.clone(), title: c_title, content: c_content, details: c_details, fields_json: value.fields_json.clone() }
}

pub fn (value &PermissionEvent) clone() PermissionEvent {
	mut c_context := ?ToolPermissionContext(none)
	if present := value.context { c_context = present.clone() }
	mut c_outcome := ?SelectedPermissionOutcome(none)
	if present := value.outcome { c_outcome = present.clone() }
	return PermissionEvent{ kind: value.kind, event_stream_id: value.event_stream_id, task_id: value.task_id, tool_call_id: value.tool_call_id.clone(), update: value.update.clone(), options: value.options.clone(), context: c_context, action_choice: value.action_choice, outcome: c_outcome, diff_entity_id: value.diff_entity_id, message: value.message.clone(), schema_json: value.schema_json.clone() }
}

pub fn (value &PermissionSetting) clone() PermissionSetting {
	return PermissionSetting{ kind: value.kind, tool: value.tool.clone(), mode: value.mode, pattern: value.pattern.clone(), hosts: value.hosts.clone(), path: value.path.clone() }
}

pub fn (value &PermissionEffect) clone() PermissionEffect {
	mut c_settings := []PermissionSetting{}
	for item in value.settings { c_settings << item.clone() }
	return PermissionEffect{ kind: value.kind, settings: c_settings, weak_thread_id: value.weak_thread_id.clone(), weak_generation: value.weak_generation, message: value.message.clone() }
}

pub fn (value &PermissionTaskResult) clone() PermissionTaskResult {
	mut c_failure := ?string(none)
	if present := value.failure { c_failure = present.clone() }
	mut c_option_id := ?string(none)
	if present := value.option_id { c_option_id = present.clone() }
	mut c_fallback_decision := ?SandboxFallbackDecision(none)
	if present := value.fallback_decision { c_fallback_decision = present }
	mut c_elicitation_json := ?string(none)
	if present := value.elicitation_json { c_elicitation_json = present.clone() }
	return PermissionTaskResult{ done: value.done, failure: c_failure, option_id: c_option_id, fallback_decision: c_fallback_decision, elicitation_json: c_elicitation_json, abandoned: value.abandoned }
}

pub fn (value &PermissionStreamState) clone() PermissionStreamState {
	return PermissionStreamState{ config: value.config.clone(), cancelled: value.cancelled, cancellation_sender_alive: value.cancellation_sender_alive, event_sender_alive: value.event_sender_alive, weak_generation: value.weak_generation }
}

pub fn (value &PermissionWeakThread) clone() PermissionWeakThread {
	return PermissionWeakThread{ id: value.id.clone(), alive: value.alive, is_subagent: value.is_subagent, generation: value.generation }
}

pub fn (value &PermissionOperation) clone() PermissionOperation {
	mut c_check := ?PermissionCheck(none)
	if present := value.check { c_check = present.clone() }
	mut c_auto_allow := ?SelectedPermissionOutcome(none)
	if present := value.auto_allow { c_auto_allow = present.clone() }
	mut c_auto_deny := ?SelectedPermissionOutcome(none)
	if present := value.auto_deny { c_auto_deny = present.clone() }
	mut c_response := ?SelectedPermissionOutcome(none)
	if present := value.response { c_response = present.clone() }
	mut c_elicitation_response := ?string(none)
	if present := value.elicitation_response { c_elicitation_response = present.clone() }
	return PermissionOperation{ kind: value.kind, stream_id: value.stream_id, options: value.options.clone(), check: c_check, sandbox_request: value.sandbox_request.clone(), auto_allow: c_auto_allow, auto_deny: c_auto_deny, settings_subscription: value.settings_subscription, response_open: value.response_open, response: c_response, elicitation_response: c_elicitation_response, channel_closed: value.channel_closed, settings_changed: value.settings_changed, result: value.result.clone() }
}
