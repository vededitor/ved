// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub const gemini_terminal_auth_method_id = 'spawn-gemini-cli'
pub const parameterized_model_picker_meta_key = 'parameterizedModelPicker'
pub const minimum_supported_version = 1

pub struct AgentCapabilities implements IClone {
pub mut:
	load_session                   bool
	session_close                  bool
	session_resume                 bool
	session_additional_directories bool
	session_options                bool
	session_list                   bool
	session_delete                 bool
	auth_status                    bool
	auth_logout                    bool
	prompt                         json2.Any = json2.null
	raw                            json2.Any = json2.null
}

pub fn (caps &AgentCapabilities) clone() AgentCapabilities {
	return AgentCapabilities{ load_session: caps.load_session, session_close: caps.session_close, session_resume: caps.session_resume, session_additional_directories: caps.session_additional_directories, session_options: caps.session_options, session_list: caps.session_list, session_delete: caps.session_delete, auth_status: caps.auth_status, auth_logout: caps.auth_logout, prompt: clone_protocol(&caps.prompt), raw: clone_protocol(&caps.raw) }
}

pub struct DebugMessage implements IClone {
pub:
	direction string
	content   json2.Any = json2.null
}

pub fn (message &DebugMessage) clone() DebugMessage {
	return DebugMessage{ direction: message.direction.clone(), content: clone_protocol(&message.content) }
}

pub struct DebugSubscription implements IClone {
pub mut:
	history []DebugMessage
	cursor  int
}

pub struct AuthStatusWatch implements IClone {
pub:
	revision u64
	value    ?json2.Any
}

pub enum RootOperationKind {
	authenticate
	logout
	prompt
	auth_query
	terminal_auth
	close_and_drain
}

pub struct RootOperation implements IClone {
pub mut:
	id         u64
	kind       RootOperationKind
	request_id u64
	session_id string
	generation u64
	drain_id   u64
	done       bool
	abandoned  bool
	result     json2.Any = json2.null
	failure    ?RpcFailure
}

pub fn (operation &RootOperation) clone() RootOperation {
	mut failure := ?RpcFailure(none)
	if item := operation.failure { failure = item.clone() }
	return RootOperation{ id: operation.id, kind: operation.kind, request_id: operation.request_id, session_id: operation.session_id.clone(), generation: operation.generation, drain_id: operation.drain_id, done: operation.done, abandoned: operation.abandoned, result: clone_protocol(&operation.result), failure: failure }
}

pub struct RootTask implements Owned {
pub:
	id u64
}

pub struct RootTaskResult implements IClone {
pub:
	done    bool
	value   json2.Any = json2.null
	failure ?RpcFailure
}

pub struct ThreadLoadError implements IClone {
pub:
	thread_id u64
	error     json2.Any = json2.null
}

pub struct SpawnInTerminal implements IClone {
pub:
	id      string
	label   string
	command string
	args    []string
	env     map[string]string
}

pub struct RootExternalRequest implements IClone {
pub:
	id                    u64
	agent_server_store_id u64
	agent_id              string
	method                json2.Any = json2.null
}

pub struct RootAdapter implements Owned {
pub mut:
	enabled bool
	// Weak AgentServerStore identity; the native adapter verifies it is live.
	agent_server_store_id u64
	next_id               u64
	requests              []RootExternalRequest
	completions           map[u64]RpcReply
}

pub fn (mut adapter RootAdapter) first_class_terminal_auth(agent_id string, method json2.Any) !u64 {
	if !adapter.enabled { return error('AgentServerStore terminal-auth adapter is unavailable') }
	adapter.next_id++
	id := adapter.next_id
	adapter.requests << RootExternalRequest{ id: id, agent_server_store_id: adapter.agent_server_store_id, agent_id: agent_id, method: method }
	return id
}

pub fn (adapter &RootAdapter) completion(id u64) ?RpcReply {
	if result := adapter.completions[id] { return result.clone() }
	return none
}

pub fn (mut adapter RootAdapter) complete(id u64, reply RpcReply) ! {
	if id == 0 || id > adapter.next_id || id in adapter.completions {
		return error('Unknown or already completed root adapter request')
	}
	adapter.completions[id] = reply
}

pub struct ClientBuilder implements IClone {
pub:
	name                  string
	transport_version     int = 1
	foreground_runtime_id u64
	request_handlers      []string
	notification_handlers []string
	v2_ingress            bool
}

pub struct RuntimeHandle implements IClone {
pub mut:
	id                 u64
	builder            ClientBuilder
	started            bool
	published          bool
	shutdown_requested bool
	cleanup_requested  bool
	cleanup_finished   bool
	process_exited     bool
	transport_drained  bool
	stderr_drained     bool
}

pub struct ChildHandle {
pub mut:
	id                 u64
	installation_lease u64
	released           bool
}
