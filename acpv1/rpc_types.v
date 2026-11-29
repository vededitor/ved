// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub struct RpcFailure implements IClone {
pub:
	code    int
	message string
	data    ?json2.Any
}

pub fn (failure &RpcFailure) clone() RpcFailure {
	return RpcFailure{ code: failure.code, message: failure.message.clone(), data: p_optional(failure.data) }
}

pub fn (failure &RpcFailure) msg() string { return failure.message.clone() }

pub struct RpcReply implements IClone {
pub:
	value   json2.Any = json2.null
	failure ?RpcFailure
}

pub fn (reply &RpcReply) clone() RpcReply {
	mut failure := ?RpcFailure(none)
	if item := reply.failure { failure = item.clone() }
	return RpcReply{ value: clone_protocol(&reply.value), failure: failure }
}

pub enum RpcIncomingKind {
	request
	notification
}

pub struct RpcIncoming implements IClone {
pub:
	kind      RpcIncomingKind
	id        u64
	method    string
	params    json2.Any = json2.null
	cancelled bool
}

pub fn (incoming &RpcIncoming) clone() RpcIncoming {
	return RpcIncoming{ kind: incoming.kind, id: incoming.id, method: incoming.method.clone(), params: clone_protocol(&incoming.params), cancelled: incoming.cancelled }
}

pub enum RpcOutgoingKind {
	request
	notification
	response
	error_response
	cancel
}

pub struct RpcOutgoing implements IClone {
pub:
	kind    RpcOutgoingKind
	id      u64
	method  string
	params  json2.Any = json2.null
	failure ?RpcFailure
}

pub fn (outgoing &RpcOutgoing) clone() RpcOutgoing {
	mut failure := ?RpcFailure(none)
	if item := outgoing.failure { failure = item.clone() }
	return RpcOutgoing{ kind: outgoing.kind, id: outgoing.id, method: outgoing.method.clone(), params: clone_protocol(&outgoing.params), failure: failure }
}

pub struct RpcRequestState implements IClone {
pub mut:
	id        u64
	method    string
	params    json2.Any = json2.null
	ordered   bool
	published bool
	cancelled bool
	received  bool
	ready     bool
	released  bool
	reply     ?RpcReply
}

pub fn (request &RpcRequestState) clone() RpcRequestState {
	mut reply := ?RpcReply(none)
	if item := request.reply { reply = item.clone() }
	return RpcRequestState{ id: request.id, method: request.method.clone(), params: clone_protocol(&request.params), ordered: request.ordered, published: request.published, cancelled: request.cancelled, received: request.received, ready: request.ready, released: request.released, reply: reply }
}

enum RpcQueueKind {
	incoming
	response
	barrier
}

struct RpcQueueEntry implements IClone {
	kind     RpcQueueKind
	id       u64
	incoming ?RpcIncoming
}

struct RpcResponder {
mut:
	cancelled bool
	abandoned bool
	responded bool
}

// ConnectionTo, cancellation handles, oneshot response barriers and foreground
// queue ownership are represented by one canonical registry, never a copy of
// live transport state. A native adapter consumes outgoing and supplies replies.
pub struct RpcRuntime implements Owned {
pub mut:
	connected bool = true
	next_id   u64
	requests  map[u64]RpcRequestState
	outgoing  []RpcOutgoing
mut:
	queue              []RpcQueueEntry
	responders         map[u64]RpcResponder
	active_gate        u64
	foreground_busy    bool
	next_barrier       u64
	completed_barriers map[u64]bool
}

pub fn (rpc &RpcRuntime) request(id u64) ?RpcRequestState {
	if request := rpc.requests[id] { return request.clone() }
	return none
}

pub fn (rpc &RpcRuntime) poll_request(id u64) ?RpcReply {
	request := rpc.requests[id] or { return none }
	if !request.ready { return none }
	if reply := request.reply { return reply.clone() }
	return none
}

pub fn (rpc &RpcRuntime) request_ready(id u64) bool {
	request := rpc.requests[id] or { return false }
	return request.ready
}

pub fn (rpc &RpcRuntime) incoming_cancellation(id u64) bool {
	responder := rpc.responders[id] or { return true }
	return responder.cancelled || responder.abandoned
}

pub fn (rpc &RpcRuntime) drain_complete(token u64) bool {
	return rpc.completed_barriers[token] or { false }
}
