// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

// These operations are the missing sibling-module boundary. An enabled adapter
// must explicitly complete each request; no file, process or permission result
// is fabricated by the translation.
pub enum HandlerOperation {
	authorize_permission
	wait_permission
	cancel_permission
	write_text_file
	read_text_file
	convert_elicitation_request
	handle_elicitation
	convert_elicitation_response
	complete_elicitation
	convert_subagent_update
	apply_subagent_update
	clear_session_state
	update_session_state
	create_display_terminal
	forward_session_update
	terminal_output_event
	terminal_exit_event
	create_terminal_entity
	register_terminal_created
	release_created_terminal_entity
	kill_terminal
	release_terminal
	current_terminal_output
	wait_terminal_exit
}

pub struct HandlerRequest implements IClone {
pub:
	id         u64
	operation  HandlerOperation
	thread_id  u64
	project_id u64
	params     json2.Any = json2.Null{}
	// TerminalProviderEvent::Output owns the exact UTF-8 bytes, including NUL.
	byte_data []u8
}

pub struct HandlerReply implements IClone {
pub:
	request_id u64
	value      json2.Any = json2.Null{}
	failure    ?RpcFailure
	thread_id  u64
}

enum HandlerStep {
	permission_begin
	permission_wait
	permission_cancel
	write_file
	read_file
	elicitation_convert
	elicitation_handle
	elicitation_response
	elicitation_complete
	subagent_convert
	subagent_apply
	subagent_state
	notification_pre
	notification_forward
	notification_output
	notification_exit
	terminal_create
	terminal_register
	terminal_dispose
	terminal_kill
	terminal_release
	terminal_output
	terminal_wait
}

struct PendingHandler implements IClone {
mut:
	request_id            u64
	responder_id          ?u64
	thread_id             u64
	owns_thread_lease     bool
	extra_thread_lease    ?u64
	step                  HandlerStep
	params                json2.Any = json2.Null{}
	update                json2.Any = json2.Null{}
	permission_request_id ?u64
	blocks_foreground     bool
}

pub struct HandlerRuntime {
pub mut:
	enabled bool
mut:
	next_id            u64 = 1
	requests           []HandlerRequest
	active             map[u64]bool
	replies            map[u64]HandlerReply
	pending            map[u64]PendingHandler
	foreground_blocked bool
	backlog            []RpcIncoming
	cancellations      []u64
}

pub fn (request &HandlerRequest) clone() HandlerRequest {
	return HandlerRequest{
		id:         request.id
		operation:  request.operation
		thread_id:  request.thread_id
		project_id: request.project_id
		params:     clone_protocol(&request.params)
		byte_data:  request.byte_data.clone()
	}
}

pub fn (reply &HandlerReply) clone() HandlerReply {
	mut failure := ?RpcFailure(none)
	if value := reply.failure { failure = value.clone() }
	return HandlerReply{
		request_id: reply.request_id
		value:      clone_protocol(&reply.value)
		failure:    failure
		thread_id:  reply.thread_id
	}
}

fn (pending &PendingHandler) clone() PendingHandler {
	return PendingHandler{
		request_id:            pending.request_id
		responder_id:          pending.responder_id
		thread_id:             pending.thread_id
		owns_thread_lease:     pending.owns_thread_lease
		extra_thread_lease:    pending.extra_thread_lease
		step:                  pending.step
		params:                clone_protocol(&pending.params)
		update:                clone_protocol(&pending.update)
		permission_request_id: pending.permission_request_id
		blocks_foreground:     pending.blocks_foreground
	}
}

pub fn (mut host HandlerRuntime) take_request() ?HandlerRequest {
	if host.requests.len == 0 { return none }
	request := host.requests[0].clone()
	host.requests.delete(0)
	return request
}

pub fn (mut host HandlerRuntime) complete_request(reply HandlerReply) ! {
	if !(reply.request_id in host.active) {
		return error('Unknown or already completed ACP sibling request ${reply.request_id}')
	}
	if reply.request_id in host.replies { return error('Duplicate ACP sibling completion') }
	host.replies[reply.request_id] = reply.clone()
}

// Dropping a Rust cancellation future drops its native awaitable. The adapter
// consumes these IDs to cancel/drop the corresponding native request capture
// and any owned native result it produced before the completion was applied.
// In particular, an unregistered terminal entity must be destroyed on cancel.
pub fn (mut host HandlerRuntime) take_cancellation() ?u64 {
	if host.cancellations.len == 0 { return none }
	id := host.cancellations[0]
	host.cancellations.delete(0)
	return id
}

fn (mut host HandlerRuntime) cancel_request(id u64) {
	if id in host.active { host.cancellations << id }
	host.active.delete(id)
	host.replies.delete(id)
	mut remaining := []HandlerRequest{}
	for request in host.requests {
		if request.id != id { remaining << request.clone() }
	}
	host.requests = remaining
}

fn (mut host HandlerRuntime) request(operation HandlerOperation, thread_id u64, project_id u64, params json2.Any) !u64 {
	if !host.enabled { return error('ACP sibling adapter unavailable: ${operation}') }
	id := host.next_id
	host.next_id++
	host.active[id] = true
	mut byte_data := []u8{}
	if operation == .terminal_output_event {
		if data := h_text(&params, 'data') { byte_data = data.bytes() }
	}
	host.requests << HandlerRequest{
		id:         id
		operation:  operation
		thread_id:  thread_id
		project_id: project_id
		params:     clone_protocol(&params)
		byte_data:  byte_data
	}
	return id
}

fn (host &HandlerRuntime) pending_snapshot(id u64) ?PendingHandler {
	if item := host.pending[id] { return item.clone() }
	return none
}

fn (host &HandlerRuntime) reply_snapshot(id u64) ?HandlerReply {
	if item := host.replies[id] { return item.clone() }
	return none
}

fn (mut host HandlerRuntime) take_reply(id u64) ?HandlerReply {
	reply := host.reply_snapshot(id) or { return none }
	host.replies.delete(id)
	host.active.delete(id)
	return reply
}

fn (host &HandlerRuntime) pending_ids() []u64 {
	mut ids := host.pending.keys()
	ids.sort()
	return ids
}

pub struct TerminalExitStatusV2 implements IClone {
pub:
	exit_code ?i64
	signal    ?string
	meta      ?json2.Any
}

pub struct TerminalExitStatusV1 implements IClone {
pub:
	exit_code ?u32
	signal    ?string
	meta      ?json2.Any
}

pub struct HandlerProcessOutput implements IClone {
pub:
	output      string
	truncated   bool
	exit_status ?TerminalExitStatusV2
}

fn h_object(value &json2.Any) !map[string]json2.Any {
	if value is map[string]json2.Any {
		mut result := map[string]json2.Any{}
		for key, item in value { result[key] = clone_protocol(&item) }
		return result
	}
	return error('Expected an ACP object')
}

fn h_field(value &json2.Any, name string) ?json2.Any {
	if value is map[string]json2.Any {
		if item := value[name] { return clone_protocol(&item) }
	}
	return none
}

fn h_string(value &json2.Any) ?string {
	if value is string { return value.clone() }
	return none
}

fn h_text(value &json2.Any, name string) ?string {
	item := h_field(value, name)?
	return h_string(&item)
}

fn h_u64(value &json2.Any) ?u64 {
	match value {
		u64 { return value }
		u32 { return u64(value) }
		int {
			if value >= 0 { return u64(value) }
		}
		i64 {
			if value >= 0 { return u64(value) }
		}
		f64 {
			if value >= 0 && value < 18446744073709551616.0 && f64(u64(value)) == value {
				return u64(value)
			}
		}
		f32 {
			converted := f64(value)
			if converted >= 0 && converted < 18446744073709551616.0 && f64(u64(converted)) == converted {
				return u64(converted)
			}
		}
		else {}
	}
	return none
}

fn h_i64(value &json2.Any) ?i64 {
	match value {
		i64 { return value }
		int { return i64(value) }
		u32 { return i64(value) }
		u64 {
			if value <= u64(9223372036854775807) { return i64(value) }
		}
		f64 {
			if value >= -9223372036854775808.0 && value < 9223372036854775808.0 && f64(i64(value)) == value {
				return i64(value)
			}
		}
		f32 {
			converted := f64(value)
			if converted >= -9223372036854775808.0 && converted < 9223372036854775808.0 && f64(i64(converted)) == converted {
				return i64(converted)
			}
		}
		else {}
	}
	return none
}

fn h_bool(value &json2.Any) ?bool {
	if value is bool { return value }
	return none
}

fn h_array(value &json2.Any) ![]json2.Any {
	if value is []json2.Any {
		mut result := []json2.Any{}
		for item in value { result << clone_protocol(&item) }
		return result
	}
	return error('Expected an ACP array')
}

fn h_error(message string) RpcFailure {
	return RpcFailure{ code: -32603, message: message }
}

fn h_invalid(message string) RpcFailure {
	return RpcFailure{ code: -32602, message: 'Invalid params', data: json2.Any(message) }
}

fn h_cancelled() RpcFailure {
	return RpcFailure{ code: -32800, message: 'Request cancelled' }
}

fn h_empty() json2.Any { return json2.Any(map[string]json2.Any{}) }
