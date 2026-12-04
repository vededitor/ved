// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import sync.arc

pub fn (value &Client) send(message Envelope) ! {
	value.send_dynamic(message, message.type_name.clone())!
}

pub fn (value &Client) send_dynamic(message Envelope, message_type string) ! {
	mut owned := message
	defer { owned.drop() }
	data := value.owner.get()
	data.host.log('rpc send. client_id:${value.id()}, name:${message_type}')
	id := value.connection_id()!
	data.host.call_void(NativeRequest{ kind: .peer_send, resources: [data.peer.clone()], connection_id: id, message: owned.clone(), request_type: message_type })!
}

pub fn (value &Client) send_response(message Envelope, message_type string) ! {
	mut owned := message
	defer { owned.drop() }
	data := value.owner.get()
	data.host.log('rpc respond. client_id:${value.id()}, name:${message_type}')
	id := value.connection_id()!
	data.host.call_void(NativeRequest{ kind: .peer_send_response, resources: [data.peer.clone()], connection_id: id, message: owned.clone(), request_type: message_type })!
}

pub fn (value &Client) request(message Envelope) Task {
	return value.begin_request(message, .request)
}

pub fn (value &Client) request_envelope(message Envelope) Task {
	return value.begin_request(message, .request_envelope)
}

pub fn (value &Client) request_stream(message Envelope) Task {
	return value.begin_request(message, .request_stream)
}

pub fn (value &Client) request_dynamic(message Envelope, request_type string) Task {
	mut request := message
	defer { request.drop() }
	request.type_name = request_type
	return value.begin_request(request.clone(), .request_dynamic)
}

pub fn (value &Client) request_stream_dynamic(message Envelope, request_type string) Task {
	mut request := message
	defer { request.drop() }
	request.type_name = request_type
	return value.begin_request(request.clone(), .request_stream_dynamic)
}

fn (value &Client) begin_request(message Envelope, kind TaskKind) Task {
	mut owned := message
	defer { owned.drop() }
	data := value.owner.get()
	id := value.id()
	if kind != .request_stream_dynamic {
		data.host.log('rpc request start. client_id:${id}. name:${owned.type_name}')
	}
	connection_id := value.connection_id() or {
		if kind == .request_stream_dynamic {
			return failed_stream_task(&data.host, id, &owned.type_name, err.msg())
		}
		return ready_task(Reply{ failure: err.msg() })
	}
	native_kind := match kind {
		.request { NativeKind.peer_request }
		.request_envelope { .peer_request_envelope }
		.request_stream { .peer_request_stream }
		.request_dynamic { .peer_request_dynamic }
		else { .peer_request_stream_dynamic }
	}
	operation := data.host.backend.begin(NativeRequest{ kind: native_kind, resources: [data.peer.clone()], connection_id: connection_id, message: owned.clone(), request_type: owned.type_name.clone() }) or { return ready_task(Reply{ failure: err.msg() }) }
	// Rust's returned RPC futures own the peer future and scalar logging metadata,
	// not a reference into Client. A client can be released while its response waits.
	return Task{ owner: arc.new(TaskCell{ job: [Job{ kind: kind, host: data.host.clone(), input: NativeRequest{ user_id: id, request_type: owned.type_name.clone() }, values: Reply{ operations: [operation] } }] }) }
}

fn (mut job Job) rpc_response() !Reply {
	if job.kind == .request_stream_dynamic && job.runner.once() {
		job.host.log('rpc stream request start. client_id:${job.input.user_id}. name:${job.input.request_type}')
	}
	if job.values.failure.len > 0 { return job.values.clone() }
	mut result := job.values.operations[0].poll()
	defer { result.drop() }
	if !result.ready { return Pending{} }
	if job.kind == .request_stream_dynamic {
		job.host.log('rpc stream request opened. client_id:${job.input.user_id}. name:${job.input.request_type}')
	} else {
		job.host.log('rpc request finish. client_id:${job.input.user_id}. name:${job.input.request_type}')
	}
	if result.reply.failure.len > 0 { return result.reply.clone() }
	if job.kind in [.request_stream, .request_stream_dynamic] { return result.reply.clone() }
	if job.kind == .request {
		if result.reply.messages.len != 1 {
			return error('RPC request returned no response payload')
		}
		return Reply{ bytes: result.reply.messages[0].body.clone(), resources: result.reply.messages[0].resources.clone() }
	}
	return Reply{ messages: result.reply.messages.clone() }
}

fn failed_stream_task(host &Host, client_id u64, request_type &string, failure string) Task {
	return Task{ owner: arc.new(TaskCell{ job: [Job{ kind: .request_stream_dynamic, host: host.clone(), input: NativeRequest{ user_id: client_id, request_type: request_type.clone() }, values: Reply{ failure: failure } }] }) }
}
