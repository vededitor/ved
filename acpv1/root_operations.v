// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

fn (mut c AcpConnection) add_root_operation(operation RootOperation) RootTask {
	id := u64(c.root_operations.len + 1)
	mut stored := operation.clone()
	stored.id = id
	c.root_operations[id] = stored
	return RootTask{ id: id }
}

fn (c &AcpConnection) root_operation(id u64) ?RootOperation {
	if operation := c.root_operations[id] { return operation.clone() }
	return none
}

pub fn (c &AcpConnection) root_task(task &RootTask) ?RootTaskResult {
	operation := c.root_operation(task.id) or { return none }
	mut failure := ?RpcFailure(none)
	if value := operation.failure { failure = value.clone() }
	return RootTaskResult{ done: operation.done, value: clone_protocol(&operation.result), failure: failure }
}

pub fn (mut c AcpConnection) abandon_root_task(task RootTask) {
	mut operation := c.root_operation(task.id) or { return }
	if operation.done || operation.abandoned { return }
	operation.abandoned = true
	if operation.kind != .terminal_auth && operation.request_id != 0 {
		c.rpc.cancel_request(operation.request_id)
	}
	c.root_operations[task.id] = operation
}

pub fn close_session_and_drain(mut c AcpConnection, session_id string, supports_close bool) !RootTask {
	mut operation := RootOperation{ kind: .close_and_drain, session_id: session_id.clone() }
	if supports_close {
		operation.request_id = c.rpc.send_request('session/close', json2.Any({
			'sessionId': json2.Any(session_id)
		})) or {
			c.logs << err.msg()
			u64(0)
		}
	}
	if operation.request_id == 0 { operation.drain_id = c.rpc.drain_foreground()! }
	return c.add_root_operation(operation)
}

pub fn (mut c AcpConnection) progress_root_operations() {
	ids := c.root_operations.keys()
	for id in ids {
		mut operation := c.root_operation(id) or { continue }
		if operation.done || operation.abandoned { continue }
		if operation.kind == .close_and_drain && operation.drain_id != 0 {
			operation.done = c.rpc.drain_complete(operation.drain_id)
			c.root_operations[id] = operation
			continue
		}
		reply := if operation.kind == .terminal_auth {
			c.root_adapter.completion(operation.request_id) or { continue }
		} else {
			c.rpc.poll_request(operation.request_id) or { continue }
		}
		operation.result = clone_protocol(&reply.value)
		if failure := reply.failure { operation.failure = failure.clone() }
		if operation.kind == .auth_query {
			if operation.generation == c.auth_status_revision && c.auth_request == ?u64(operation.request_id) {
				value := if reply.failure == none {
					auth_status_from_v1(clone_protocol(&reply.value))
				} else {
					json2.Any({
						'state':    json2.Any('unknown')
						'accounts': json2.Any([]json2.Any{})
					})
				}
				c.auth_status_value = value
				c.auth_status_revision++
				c.auth_request = none
			}
		} else if operation.kind == .prompt {
			mut suppress := false
			if mut session := c.session_snapshot(operation.session_id.clone()) {
				suppress = session.suppress_abort_err
				session.suppress_abort_err = false
				c.sessions[operation.session_id] = session
			}
			if failure := reply.failure {
				if failure.code == -32603 {
					if data := failure.data {
						if object := p_object(&data) {
							// Temporary workaround until the Gemini abort fix is widespread:
							// https://github.com/google-gemini/gemini-cli/pull/6656
							// deny_unknown_fields is significant: unrelated error data is retained.
							if object.len == 1 {
								if details := p_string_field(&data, 'details') {
									if suppress && (details.contains('This operation was aborted') || details.contains('The user aborted a request')) {
										operation.result = json2.Any({
											'stopReason': json2.Any('cancelled')
										})
										operation.failure = none
									} else {
										operation.failure = p_failure(details)
									}
								}
							}
						}
					}
				}
			}
		} else if operation.kind == .close_and_drain {
			if failure := reply.failure { c.logs << failure.message.clone() }
			operation.failure = none
			operation.drain_id = c.rpc.drain_foreground() or {
				operation.failure = p_failure(err.msg())
				u64(0)
			}
			operation.done = operation.drain_id == 0 || c.rpc.drain_complete(operation.drain_id)
			c.root_operations[id] = operation
			continue
		}
		operation.done = true
		c.root_operations[id] = operation
	}
}

pub fn emit_load_error_to_all_sessions(mut c AcpConnection, failure json2.Any) {
	mut thread_ids := []u64{}
	for _, session in c.sessions { thread_ids << session.thread_id }
	for thread_id in thread_ids {
		if !c.thread_alive(thread_id) { continue }
		c.load_error_events << ThreadLoadError{ thread_id: thread_id, error: clone_protocol(&failure) }
	}
}

// One foreground turn; callers repeat after supplying external completions.
// Native synchronous handlers retain the dispatch barrier until their actual
// completion; detached permission/file tasks do not retain the barrier.
pub fn (mut c AcpConnection) progress() {
	c.progress_client_handlers()
	if !c.client_foreground_blocked() { c.rpc.finish_incoming() }
	for !c.client_foreground_blocked() {
		incoming := c.rpc.take_incoming() or { break }
		c.dispatch_client_message(incoming)
		c.progress_client_handlers()
		if !c.client_foreground_blocked() { c.rpc.finish_incoming() }
	}
	if c.client_foreground_blocked() { return }
	c.progress_session_operations()
	c.progress_config_operations()
	c.progress_default_operations()
	c.progress_list_operations()
	c.progress_root_operations()
}
