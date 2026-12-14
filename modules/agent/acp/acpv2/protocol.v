// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

fn clone_values(values &[]json2.Any) []json2.Any {
	mut result := []json2.Any{}
	for value in values { result << acpv1.clone_protocol(value) }
	return result
}

fn clone_string(value ?string) ?string {
	if item := value { return item.clone() }
	return none
}

fn clone_failure(value ?Failure) ?Failure {
	if item := value { return item.clone() }
	return none
}

fn field(value &json2.Any, name string) ?json2.Any {
	if value is map[string]json2.Any {
		if item := value[name] { return acpv1.clone_protocol(&item) }
	}
	return none
}

fn string_field(value &json2.Any, name string) ?string {
	item := field(value, name) or { return none }
	if item is string { return item.clone() }
	return none
}

fn has(value &json2.Any, name string) bool {
	item := field(value, name) or { return false }
	return item !is json2.Null
}

fn array_field(value &json2.Any, name string) []json2.Any {
	item := field(value, name) or { return []json2.Any{} }
	if item is []json2.Any { return clone_values(item) }
	return []json2.Any{}
}

fn required_string(value &json2.Any, name string) !string {
	return string_field(value, name) or { return error('Missing or invalid ${name}') }
}

fn strings(values []string) json2.Any {
	mut result := []json2.Any{}
	for value in values { result << json2.Any(value.clone()) }
	return json2.Any(result)
}

fn equal_json(a &json2.Any, b &json2.Any) bool {
	if a is map[string]json2.Any {
		if b is map[string]json2.Any {
			if a.len != b.len { return false }
			for key, value in a {
				other := b[key] or { return false }
				if !equal_json(&value, &other) { return false }
			}
			return true
		}
		return false
	}
	if a is []json2.Any {
		if b is []json2.Any {
			if a.len != b.len { return false }
			for i, value in a { if !equal_json(&value, b[i]) { return false } }
			return true
		}
		return false
	}
	return json2.encode(acpv1.clone_protocol(a)) == json2.encode(acpv1.clone_protocol(b))
}

fn ordinary(message string) Failure { return Failure{ message: message } }

// Preserve protocol identity/data through the anyhow/shared-error boundary.
pub fn protocol_failure(failure &acpv1.RpcFailure, disconnect bool, resource_not_found bool) Failure {
	kind := if disconnect {
		FailureKind.disconnect
	} else if resource_not_found {
		FailureKind.resource_not_found
	} else {
		FailureKind.protocol
	}
	return Failure{ kind: kind, message: failure.message.clone(), protocol: failure.clone() }
}

pub fn is_connection_closed(c &AcpV2Connection) bool {
	return c.incoming_closed || c.terminated || !c.rpc.connected
}

pub fn validate_prompt_content(capabilities &json2.Any, content &[]json2.Any) ! {
	if content.len == 0 { return error('Prompt must not be empty') }
	for block in content {
		kind := string_field(block, 'type') or { '' }
		supported := match kind {
			'text', 'resource_link' { true }
			'image' { has(capabilities, 'image') }
			'audio' { has(capabilities, 'audio') }
			'resource' { has(capabilities, 'embeddedContext') }
			else { false }
		}
		if !supported { return error('Prompt content is not supported by this agent') }
	}
}

pub fn config_option_supports_value(option &json2.Any, value &json2.Any) bool {
	kind := string_field(option, 'type') or { return false }
	value_kind := string_field(value, 'type') or { return false }
	if kind == 'boolean' {
		member := field(value, 'value') or { return false }
		return value_kind == 'boolean' && member is bool
	}
	if kind != 'select' || value_kind != 'id' { return false }
	wanted := string_field(value, 'value') or { return false }
	for choice in array_field(option, 'options') {
		if id := string_field(&choice, 'value') {
			if id == wanted { return true }
		}
		for nested in array_field(&choice, 'options') {
			if id := string_field(&nested, 'value') {
				if id == wanted { return true }
			}
		}
	}
	return false
}

fn (c &AcpV2Connection) session_capabilities() ?json2.Any {
	capabilities := field(&c.initialize_response_value, 'capabilities') or { return none }
	session := field(&capabilities, 'session') or { return none }
	if session is json2.Null { return none }
	return acpv1.clone_protocol(&session)
}

pub fn (c &AcpV2Connection) initialize_request() json2.Any {
	return acpv1.clone_protocol(&c.initialize_request_value)
}

pub fn (c &AcpV2Connection) initialize_response() json2.Any {
	return acpv1.clone_protocol(&c.initialize_response_value)
}

pub fn (c &AcpV2Connection) agent_id() string { return c.id.clone() }

pub fn (c &AcpV2Connection) telemetry_id() string {
	info := field(&c.initialize_response_value, 'info') or { return '' }
	return string_field(&info, 'name') or { '' }
}

pub fn (c &AcpV2Connection) agent_version() ?string {
	info := field(&c.initialize_response_value, 'info') or { return none }
	version := string_field(&info, 'version') or { return none }
	if version == '' { return none }
	return version.clone()
}

pub fn (c &AcpV2Connection) description_format() string { return 'markdown' }

pub fn (mut c AcpV2Connection) request_elicitations() !ElicitationLease {
	if c.elicitation_native_lease == 0 || c.elicitation_strong_refs <= 0 {
		return error('Native elicitation Entity lease is unavailable')
	}
	c.elicitation_strong_refs++
	return ElicitationLease{ entity_id: c.elicitation_store_id, native_lease: c.elicitation_native_lease }
}

pub fn (mut c AcpV2Connection) optional_request_elicitations() ?ElicitationLease {
	return c.request_elicitations() or { none }
}

pub fn (c &AcpV2Connection) supports_load_session() bool { return c.session_capabilities() != none }

pub fn (c &AcpV2Connection) supports_resume_session() bool {
	return c.session_capabilities() != none
}

pub fn (c &AcpV2Connection) supports_close_session() bool {
	return c.session_capabilities() != none
}

pub fn (c &AcpV2Connection) announces_subagents() bool {
	// Subagents are part of v2's baseline session model.
	return true
}

pub fn (c &AcpV2Connection) answers_permission_requests_on_cancel() bool {
	// Only the agent knows which requests belong to cancelled foreground work.
	// Background requests remain open; the others receive SDK cancellation.
	return false
}

pub fn (c &AcpV2Connection) should_close_sessions_on_release() bool {
	// V2 close cancels agent-owned work; disposing a view must only detach.
	return false
}

pub fn (c &AcpV2Connection) supports_session_additional_directories() bool {
	session := c.session_capabilities() or { return false }
	return has(&session, 'additionalDirectories')
}

pub fn (c &AcpV2Connection) supports_initial_config_options() bool {
	// session/options is a draft and remains behind the ACP beta flag.
	session := c.session_capabilities() or { return false }
	return c.acp_beta && has(&session, 'options')
}

pub fn (c &AcpV2Connection) validate_prompt_content(content &[]json2.Any) ! {
	session := c.session_capabilities() or { return error('This agent does not advertise session support') }
	prompt := field(&session, 'prompt') or { json2.Any(map[string]json2.Any{}) }
	validate_prompt_content(&prompt, content)!
}

pub fn (c &AcpV2Connection) into_any() ConnectionFacade {
	return ConnectionFacade{ agent_id: c.id.clone(), sdk_connection_handle: c.runtime.connection_handle }
}

pub fn (c &AcpV2Connection) subscribe_debug_messages() acpv1.DebugSubscription {
	mut messages := []acpv1.DebugMessage{}
	for message in c.debug_messages { messages << message.clone() }
	return acpv1.DebugSubscription{ history: messages, cursor: c.debug_messages.len }
}

pub fn (c &AcpV2Connection) poll_debug_messages(mut subscription acpv1.DebugSubscription) []acpv1.DebugMessage {
	mut result := []acpv1.DebugMessage{}
	for i := subscription.cursor; i < c.debug_messages.len; i++ {
		result << c.debug_messages[i].clone()
	}
	subscription.cursor = c.debug_messages.len
	return result
}

pub fn example_summary() string {
	connection := AcpV2Connection{ id: 'acp-v2' }
	return 'ACP v2: ${connection.agent_id()}, ${connection.description_format()}, subagents=${connection.announces_subagents()}, active sessions=${connection.sessions.len}'
}
