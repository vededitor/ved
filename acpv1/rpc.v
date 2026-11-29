// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn (mut rpc RpcRuntime) send_request(method string, params json2.Any) !u64 {
	return rpc.publish_request(method, params, false)
}

pub fn (mut rpc RpcRuntime) send_ordered_request(method string, params json2.Any) !u64 {
	return rpc.publish_request(method, params, true)
}

fn (mut rpc RpcRuntime) publish_request(method string, params json2.Any, ordered bool) !u64 {
	if !rpc.connected { return error('ACP connection is closed') }
	rpc.next_id++
	id := rpc.next_id
	rpc.requests[id] = RpcRequestState{ id: id, method: method.clone(), params: clone_protocol(&params), ordered: ordered, published: true }
	rpc.outgoing << RpcOutgoing{ kind: .request, id: id, method: method, params: params }
	return id
}

// Later agent messages wait until the caller has applied the response. Replay
// notifications before the response are dispatched before the reply is visible.
pub fn ordered_response(mut rpc RpcRuntime, method string, params json2.Any) !u64 {
	return rpc.send_ordered_request(method, params)
}

pub fn (mut rpc RpcRuntime) send_notification(method string, params json2.Any) ! {
	if !rpc.connected { return error('ACP connection is closed') }
	rpc.outgoing << RpcOutgoing{ kind: .notification, method: method, params: params }
}

pub fn (mut rpc RpcRuntime) cancel_request(id u64) {
	mut request := rpc.request(id) or { return }
	if request.cancelled || !request.published { return }
	request.cancelled = true
	// The native SDK cancellation handle owns the wire encoding. This typed
	// event deliberately does not invent a JSON-RPC cancellation method name.
	rpc.outgoing << RpcOutgoing{ kind: .cancel, id: request.id, params: json2.Any({
		'requestId': json2.Any(request.id)
	}) }
	rpc.requests[request.id] = request
}

pub fn (mut rpc RpcRuntime) receive_reply(id u64, reply RpcReply) ! {
	mut request := rpc.request(id) or { return error('Unknown ACP request ${id}') }
	if request.received { return error('Duplicate ACP response ${id}') }
	request.received = true
	request.reply = reply
	rpc.requests[id] = request
	rpc.queue << RpcQueueEntry{ kind: .response, id: id }
	rpc.advance_boundaries()
}

// Adapter-friendly spelling. Cancellation does not erase a late successful
// new-session response: its abandoned-session cleanup still needs the ID.
pub fn (mut rpc RpcRuntime) complete_request(id u64, reply RpcReply) ! {
	rpc.receive_reply(id, reply)!
}

pub fn (mut rpc RpcRuntime) receive_incoming(incoming RpcIncoming) ! {
	if !rpc.connected { return error('ACP connection is closed') }
	if incoming.kind == .request {
		if incoming.id in rpc.responders {
			return error('Duplicate incoming ACP request ${incoming.id}')
		}
		rpc.responders[incoming.id] = RpcResponder{ cancelled: incoming.cancelled }
	}
	rpc.queue << RpcQueueEntry{ kind: .incoming, id: incoming.id, incoming: incoming }
}

fn (mut rpc RpcRuntime) advance_boundaries() {
	for !rpc.foreground_busy && rpc.active_gate == 0 && rpc.queue.len > 0 {
		entry := rpc.queue[0].clone()
		if entry.kind == .incoming { return }
		rpc.queue.delete(0)
		if entry.kind == .barrier {
			rpc.completed_barriers[entry.id] = true
			continue
		}
		mut request := rpc.request(entry.id) or { continue }
		request.ready = true
		if request.ordered && !request.released { rpc.active_gate = request.id }
		rpc.requests[entry.id] = request
	}
}

pub fn (mut rpc RpcRuntime) take_incoming() ?RpcIncoming {
	rpc.advance_boundaries()
	if rpc.foreground_busy || rpc.active_gate != 0 || rpc.queue.len == 0 { return none }
	entry := rpc.queue[0].clone()
	if entry.kind != .incoming { return none }
	rpc.queue.delete(0)
	if incoming := entry.incoming {
		rpc.foreground_busy = true
		return incoming.clone()
	}
	return none
}

// A synchronous foreground handler must finish before a response boundary or
// drain barrier can pass. Asynchronous request continuations do not hold this.
pub fn (mut rpc RpcRuntime) finish_incoming() {
	rpc.foreground_busy = false
	rpc.advance_boundaries()
}

pub fn (mut rpc RpcRuntime) begin_foreground() {
	rpc.foreground_busy = true
}

// Both sending and dropping the Rust oneshot sender release this gate.
pub fn (mut rpc RpcRuntime) release_response(id u64) {
	mut request := rpc.request(id) or { return }
	request.released = true
	rpc.requests[id] = request
	if rpc.active_gate == id { rpc.active_gate = 0 }
	rpc.advance_boundaries()
}

pub fn (mut rpc RpcRuntime) take_reply(id u64) ?RpcReply {
	reply := rpc.poll_request(id) or { return none }
	rpc.release_response(id)
	rpc.requests.delete(id)
	return reply
}

pub fn (mut rpc RpcRuntime) drain_foreground() !u64 {
	rpc.next_barrier++
	id := rpc.next_barrier
	// An ordered response suspends the background receiver. Entries behind
	// its gate have not reached the foreground queue, so they cannot prevent
	// draining the already dispatched replay on a failed load.
	if rpc.active_gate != 0 && !rpc.foreground_busy {
		rpc.completed_barriers[id] = true
		return id
	}
	rpc.queue << RpcQueueEntry{ kind: .barrier, id: id }
	rpc.advance_boundaries()
	return id
}

pub fn (mut rpc RpcRuntime) cancel_incoming(id u64) {
	mut responder := rpc.responders[id] or { return }
	responder.cancelled = true
	rpc.responders[id] = responder
}

pub fn (mut rpc RpcRuntime) abandon_incoming(id u64) {
	mut responder := rpc.responders[id] or { return }
	responder.abandoned = true
	rpc.responders[id] = responder
}

pub fn (mut rpc RpcRuntime) respond(id u64, value json2.Any) ! {
	mut responder := rpc.responders[id] or { return error('ACP responder unavailable') }
	if responder.abandoned || responder.responded {
		return error('ACP responder was dropped or already used')
	}
	responder.responded = true
	rpc.responders[id] = responder
	rpc.outgoing << RpcOutgoing{ kind: .response, id: id, params: value }
}

pub fn (mut rpc RpcRuntime) respond_error(id u64, failure RpcFailure) ! {
	mut responder := rpc.responders[id] or { return error('ACP responder unavailable') }
	if responder.abandoned || responder.responded {
		return error('ACP responder was dropped or already used')
	}
	responder.responded = true
	rpc.responders[id] = responder
	rpc.outgoing << RpcOutgoing{ kind: .error_response, id: id, failure: failure }
}

pub fn (mut rpc RpcRuntime) take_outgoing() []RpcOutgoing {
	mut result := []RpcOutgoing{}
	for entry in rpc.outgoing { result << entry.clone() }
	rpc.outgoing.clear()
	return result
}

pub fn (mut rpc RpcRuntime) disconnect(message string) {
	rpc.connected = false
	ids := rpc.requests.keys()
	for id in ids {
		mut request := rpc.request(id) or { continue }
		if request.received { continue }
		request.received = true
		request.reply = RpcReply{ failure: p_failure(message.clone()) }
		rpc.requests[id] = request
		rpc.queue << RpcQueueEntry{ kind: .response, id: id }
	}
	rpc.advance_boundaries()
}
