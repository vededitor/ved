// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

fn cfg_clone_options(values &[]json2.Any) []json2.Any {
	mut copied := []json2.Any{}
	for value in values { copied << clone_protocol(value) }
	return copied
}

fn cfg_field(value &json2.Any, key string) ?json2.Any {
	if value is map[string]json2.Any {
		if member := value[key] { return clone_protocol(&member) }
	}
	return none
}

fn cfg_field_string(value &json2.Any, key string) ?string {
	member := cfg_field(value, key) or { return none }
	if member is string { return member.clone() }
	return none
}

fn cfg_required_string(value &json2.Any, key string) !string {
	return cfg_field_string(value, key) or { return error('Missing or invalid field: ' + key) }
}

fn cfg_array(value &json2.Any) ![]json2.Any {
	if value is []json2.Any { return cfg_clone_options(value) }
	return error('Expected an array')
}

fn cfg_object(value &json2.Any) !map[string]json2.Any {
	if value is map[string]json2.Any {
		mut copied := map[string]json2.Any{}
		for key, member in value { copied[key] = clone_protocol(&member) }
		return copied
	}
	return error('Expected an object')
}

fn cfg_optional_json(value ?json2.Any) ?json2.Any {
	if present := value { return clone_protocol(&present) }
	return none
}

pub fn (options &ConfigOptions) clone() ConfigOptions {
	return ConfigOptions{ id: options.id, options: cfg_clone_options(options.options), revision: options.revision }
}

pub fn (state &SessionModeState) clone() SessionModeState {
	return SessionModeState{ current_mode_id: state.current_mode_id.clone(), available_modes: cfg_clone_options(state.available_modes) }
}

pub fn (operation &ConfigOperation) clone() ConfigOperation {
	return ConfigOperation{ kind: operation.kind, cell_id: operation.cell_id, request_id: operation.request_id, old_mode: operation.old_mode.clone(), done: operation.done, failure: cfg_optional_string(operation.failure), rpc_failure: cfg_optional_failure(operation.rpc_failure), result: cfg_clone_options(operation.result) }
}

pub fn (attempt &DefaultAttempt) clone() DefaultAttempt {
	return DefaultAttempt{ config_id: attempt.config_id.clone(), state: cfg_clone_options(attempt.state) }
}

pub fn (operation &DefaultConfigOperation) clone() DefaultConfigOperation {
	mut attempts := []DefaultAttempt{}
	for attempt in operation.attempts { attempts << attempt.clone() }
	return DefaultConfigOperation{ session_id: operation.session_id.clone(), cell_id: operation.cell_id, attempts: attempts, waiting: operation.waiting, done: operation.done, cancelled: operation.cancelled }
}

pub fn (update &SessionListUpdate) clone() SessionListUpdate {
	return SessionListUpdate{ kind: update.kind, session_id: update.session_id.clone(), info: clone_protocol(&update.info) }
}

pub fn (info &AgentSessionInfo) clone() AgentSessionInfo {
	return AgentSessionInfo{ session_id: info.session_id.clone(), work_dirs: info.work_dirs.clone(), title: cfg_optional_string(info.title), updated_at: cfg_optional_string(info.updated_at), created_at: cfg_optional_string(info.created_at), meta: cfg_optional_json(info.meta) }
}

pub fn (response &AgentSessionListResponse) clone() AgentSessionListResponse {
	mut sessions := []AgentSessionInfo{}
	for session in response.sessions { sessions << session.clone() }
	return AgentSessionListResponse{ sessions: sessions, next_cursor: cfg_optional_string(response.next_cursor), meta: cfg_optional_json(response.meta) }
}

pub fn (operation &SessionListOperation) clone() SessionListOperation {
	return SessionListOperation{ kind: operation.kind, done: operation.done, failure: cfg_optional_string(operation.failure), rpc_failure: cfg_optional_failure(operation.rpc_failure), response: operation.response.clone() }
}

fn cfg_same_value(left &json2.Any, right &json2.Any) bool {
	if left is map[string]json2.Any {
		if right is map[string]json2.Any {
			if left.len != right.len { return false }
			for key, value in left {
				if other := right[key] {
					if !cfg_same_value(value, other) { return false }
				} else {
					return false
				}
			}
			return true
		}
		return false
	}
	if left is []json2.Any {
		if right is []json2.Any { return cfg_same_options(left, right) }
		return false
	}
	return json2.encode(clone_protocol(left)) == json2.encode(clone_protocol(right))
}

fn cfg_same_options(left &[]json2.Any, right &[]json2.Any) bool {
	if left.len != right.len { return false }
	for i, value in left { if !cfg_same_value(value, right[i]) { return false } }
	return true
}

fn cfg_optional_failure(value ?RpcFailure) ?RpcFailure {
	if failure := value { return failure.clone() }
	return none
}
