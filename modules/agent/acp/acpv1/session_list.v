// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2
import time

pub fn AcpSessionList.new() AcpSessionList { return AcpSessionList{} }

pub fn (list &AcpSessionList) notify_update(mut c AcpConnection) {
	c.session_list_updates << SessionListUpdate{ kind: .refresh }
}

pub fn (list &AcpSessionList) send_info_update(session_id string, update json2.Any, mut c AcpConnection) {
	c.session_list_updates << SessionListUpdate{ kind: .session_info, session_id: session_id.clone(), info: clone_protocol(&update) }
}

pub fn (list &AcpSessionList) list_sessions(request &AgentSessionListRequest, mut c AcpConnection) !u64 {
	mut fields := map[string]json2.Any{}
	if cwd := request.cwd { fields['cwd'] = cwd.clone() }
	if cursor := request.cursor { fields['cursor'] = cursor.clone() }
	id := c.rpc.send_request('session/list', json2.Any(fields))!
	c.list_operations[id] = SessionListOperation{ kind: .list }
	return id
}

pub fn (list &AcpSessionList) supports_delete(c &AcpConnection) bool {
	return c.capabilities.session_delete
}

pub fn (list &AcpSessionList) delete_session(session_id string, mut c AcpConnection) !u64 {
	if !list.supports_delete(c) { return error('delete_session not supported') }
	if session := c.session_snapshot(session_id) {
		if session.subagent_root != none { return error('Cannot delete a subagent session') }
	}
	id := c.rpc.send_request('session/delete', json2.Any({
		'sessionId': json2.Any(session_id.clone())
	}))!
	c.list_operations[id] = SessionListOperation{ kind: .delete }
	return id
}

pub fn (list &AcpSessionList) watch() ?SessionListWatch { return SessionListWatch{} }

pub fn (watch &SessionListWatch) receive(mut c AcpConnection) ?SessionListUpdate {
	if c.session_list_updates.len == 0 { return none }
	update := c.session_list_updates[0].clone()
	c.session_list_updates.delete(0)
	return update
}

pub fn (list &AcpSessionList) notify_refresh(mut c AcpConnection) { list.notify_update(mut c) }

pub fn (list AcpSessionList) into_any() AcpSessionList { return list }

fn (c &AcpConnection) list_operation(id u64) ?SessionListOperation {
	if operation := c.list_operations[id] { return operation.clone() }
	return none
}

pub fn (c &AcpConnection) list_operation_result(id u64) !SessionListPoll {
	operation := c.list_operation(id) or { return error('Unknown session-list task') }
	if failure := operation.failure { return error(failure) }
	return SessionListPoll{ ready: operation.done, response: operation.response.clone() }
}

pub fn (mut c AcpConnection) progress_list_operations() {
	for id in c.list_operations.keys() {
		mut operation := c.list_operation(id) or { continue }
		if operation.done { continue }
		reply := c.rpc.poll_request(id) or { continue }
		operation.done = true
		if failure := reply.failure {
			// Deleting an already absent session is idempotent, but every other
			// protocol error is retained instead of reporting a false success.
			if operation.kind == .delete && failure.code == -32002 {
				AcpSessionList{}.notify_update(mut c)
			} else {
				operation.failure = failure.message.clone()
				operation.rpc_failure = failure.clone()
			}
		} else if operation.kind == .delete {
			AcpSessionList{}.notify_update(mut c)
		} else {
			response := cfg_list_response(reply.value) or {
				operation.failure = err.msg()
				c.list_operations[id] = operation.clone()
				continue
			}
			operation.response = response.clone()
		}
		c.list_operations[id] = operation.clone()
	}
}

fn cfg_list_response(value &json2.Any) !AgentSessionListResponse {
	sessions_value := cfg_field(value, 'sessions') or { return error('Missing sessions in list response') }
	entries := cfg_array(sessions_value)!
	mut sessions := []AgentSessionInfo{}
	for entry in entries {
		id := cfg_required_string(entry, 'sessionId')!
		cwd := cfg_required_string(entry, 'cwd')!
		mut work_dirs := [cwd.clone()]
		if additional := cfg_field(entry, 'additionalDirectories') {
			if additional !is json2.Null {
				paths := cfg_array(additional)!
				for path in paths {
					if path !is string { return error('Invalid additional directory') }
					if path !in work_dirs { work_dirs << path.clone() }
				}
			}
		}
		mut updated_at := ?string(none)
		if date := cfg_field_string(entry, 'updatedAt') {
			if parsed := time.parse_rfc3339(date) { updated_at = parsed.format_rfc3339_nano() }
		}
		sessions << AgentSessionInfo{ session_id: id, work_dirs: work_dirs, title: cfg_field_string(entry, 'title'), updated_at: updated_at, meta: cfg_present_field(entry, '_meta') }
	}
	return AgentSessionListResponse{ sessions: sessions, next_cursor: cfg_field_string(value, 'nextCursor'), meta: cfg_present_field(value, '_meta') }
}

fn cfg_present_field(value &json2.Any, key string) ?json2.Any {
	member := cfg_field(value, key) or { return none }
	if member is json2.Null { return none }
	return clone_protocol(&member)
}

pub fn (c &AcpConnection) list_operation_failure(id u64) ?RpcFailure {
	operation := c.list_operation(id) or { return none }
	return cfg_optional_failure(operation.rpc_failure)
}
