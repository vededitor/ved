// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

pub fn (c &AcpV2Connection) auth_methods() []json2.Any {
	return array_field(&c.initialize_response_value, 'authMethods')
}

pub fn (c &AcpV2Connection) supports_logout() bool { return c.auth_methods().len > 0 }

pub fn (mut c AcpV2Connection) login(request &json2.Any) Task { return c.login_response(request) }

pub fn (mut c AcpV2Connection) login_response(request &json2.Any) Task {
	method_id := string_field(request, 'methodId') or { return c.failed_task('Authentication method is not supported for agent-managed login') }
	for method in c.auth_methods() {
		if (string_field(&method, 'type') or { '' }) == 'agent' && (string_field(&method, 'methodId') or { '' }) == method_id {
			return c.scoped_request('auth/login', request)
		}
	}
	return c.failed_task('Authentication method is not supported for agent-managed login')
}

pub fn (mut c AcpV2Connection) authenticate(method_id string) Task {
	task := c.login_response(&json2.Any({
		'methodId': json2.Any(method_id)
	}))
	c.discard_task_response(task.id)
	return task
}

pub fn (mut c AcpV2Connection) logout(request &json2.Any) Task { return c.logout_response(request) }

pub fn (mut c AcpV2Connection) logout_response(request &json2.Any) Task {
	if !c.supports_logout() { return c.failed_task('Logout is not advertised by this agent') }
	return c.scoped_request('auth/logout', request)
}

pub fn (mut c AcpV2Connection) logout_agent() Task {
	task := c.logout_response(&json2.Any(map[string]json2.Any{}))
	c.discard_task_response(task.id)
	return task
}

pub fn (mut c AcpV2Connection) terminal_auth_task(method_id string) ?Task {
	capabilities := field(&c.initialize_request_value, 'capabilities') or { return none }
	auth := field(&capabilities, 'auth') or { return none }
	if !has(&auth, 'terminal') { return none }
	for method in c.auth_methods() {
		if (string_field(&method, 'methodId') or { '' }) != method_id { continue }
		if (string_field(&method, 'type') or { '' }) != 'terminal' { return none }
		return c.add_operation(&Operation{ kind: .terminal_auth, params: acpv1.clone_protocol(&method) })
	}
	return none
}

fn (mut c AcpV2Connection) progress_terminal_auth(mut op Operation) bool {
	if op.native_id == 0 {
		op.native_id = c.native.enqueue(&NativeRequest{ kind: .first_class_terminal_auth, agent_id: c.id.clone(), agent_server_store_id: c.agent_server_store_id, payload: acpv1.clone_protocol(&op.params) }) or {
			c.fail_operation(mut op, ordinary(err.msg()))
			return true
		}
		return true
	}
	reply := c.native.take_reply(op.native_id) or { return false }
	op.failure = clone_failure(reply.failure)
	op.response = acpv1.clone_protocol(&reply.value)
	c.finish_operation(mut op)
	return true
}

pub fn (c &AcpV2Connection) auth_status() ?acpv1.AuthStatusWatch {
	if !c.auth_status_enabled { return none }
	mut value := ?json2.Any(none)
	if status := c.auth_status_value { value = acpv1.clone_protocol(&status) }
	return acpv1.AuthStatusWatch{ revision: c.auth_revision, value: value }
}

pub fn (mut c AcpV2Connection) refresh_auth_status() {
	if !c.auth_status_enabled { return }
	c.auth_generation++
	c.add_operation(&Operation{ kind: .auth_query, method: 'auth/status', params: json2.Any(map[string]json2.Any{}), auth_generation: c.auth_generation })
}

pub fn (mut c AcpV2Connection) receive_auth_status(status &json2.Any) {
	if !c.auth_status_enabled { return }
	c.auth_generation++
	c.auth_revision++
	c.auth_status_value = acpv1.clone_protocol(status)
}

pub fn (mut c AcpV2Connection) request_prompt_receipt(request &json2.Any) Task {
	// Dropping acceptance only cancels the RPC, not accepted session work.
	// Registration and submission tracking remain the caller's responsibility.
	if !c.supports_load_session() {
		return c.failed_task('Sessions are not advertised by this agent')
	}
	session_id := string_field(request, 'sessionId') or { return c.failed_task('Missing or invalid sessionId') }
	if c.is_subagent_session(session_id.clone()) {
		return c.failed_task('Cannot prompt a subagent session')
	}
	content := array_field(request, 'prompt')
	c.validate_prompt_content(&content) or { return c.failed_task(err.msg()) }
	return c.ordered_request('session/prompt', request)
}

pub fn (c &AcpV2Connection) receipt_submissions(session_id string) ?V2SessionSubmissions {
	session := c.session_capabilities() or { return none }
	capabilities := field(&session, 'prompt') or { json2.Any(map[string]json2.Any{}) }
	return V2SessionSubmissions{ session_id: session_id, capabilities: capabilities }
}

pub fn (submissions &V2SessionSubmissions) request(mut c AcpV2Connection, owner_thread_id u64, content &[]json2.Any) ReceiptSubmission {
	validate_prompt_content(&submissions.capabilities, content) or {
		task := c.failed_task(err.msg())
		record := c.tasks[task.id] or { return ReceiptSubmission{ task_id: task.id } }
		return ReceiptSubmission{ task_id: task.id, operation_id: record.operation_id }
	}
	task := c.ordered_prepared_response(&Operation{
		kind:       .receipt
		method:     'session/prompt'
		params:     json2.Any({
			'sessionId': json2.Any(submissions.session_id.clone())
			'prompt':    json2.Any(clone_values(content))
		})
		session_id: submissions.session_id.clone()
		thread_id:  owner_thread_id
	})
	record := c.tasks[task.id] or { return ReceiptSubmission{ task_id: task.id } }
	return ReceiptSubmission{ task_id: task.id, operation_id: record.operation_id }
}

pub fn (submissions &V2SessionSubmissions) submit(mut c AcpV2Connection, owner_thread_id u64, content &[]json2.Any) ReceiptSubmission {
	return submissions.request(mut c, owner_thread_id, content)
}

pub fn (mut c AcpV2Connection) acknowledge_receipt(submission &ReceiptSubmission, applied bool) ! {
	mut op := c.operations[submission.operation_id] or { return error('Unknown receipt submission') }
	if op.kind != .receipt || op.phase != .waiting_native || op.native_id != 0 {
		return error('Receipt response is not awaiting application')
	}
	op.application_success = applied && op.failure == none
	c.acknowledge_operation(mut op)!
	c.operations[op.id] = op
}

pub fn (mut c AcpV2Connection) abandon_receipt(submission ReceiptSubmission) {
	c.abandon_task(submission.task_id)
}

pub fn (mut c AcpV2Connection) cancel(session_id string) ! {
	c.ensure_session_active(session_id)!
	c.rpc.send_notification('session/cancel', json2.Any({
		'sessionId': json2.Any(session_id)
	}))!
}

pub fn (mut c AcpV2Connection) cancel_tool_call(session_id string, tool_call_id string) Task {
	c.ensure_session_active(session_id) or { return c.failed_task(err.msg()) }
	return c.scoped_request('session/cancel_tool_call', &json2.Any({
		'sessionId':  json2.Any(session_id)
		'toolCallId': json2.Any(tool_call_id)
	}))
}

pub fn (mut c AcpV2Connection) cancel_terminal(session_id string, terminal_id string) Task {
	c.ensure_session_active(session_id) or { return c.failed_task(err.msg()) }
	return c.scoped_request('session/cancel_terminal', &json2.Any({
		'sessionId':  json2.Any(session_id)
		'terminalId': json2.Any(terminal_id)
	}))
}

fn (mut c AcpV2Connection) discard_task_response(task_id u64) {
	record := c.tasks[task_id] or { return }
	mut op := c.operations[record.operation_id] or { return }
	op.discard_result = true
	c.operations[op.id] = op
}
