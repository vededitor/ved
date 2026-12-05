// SPDX-License-Identifier: GPL-3.0-or-later
module rpcpeer

import sync.arc

pub fn new(epoch u32) Peer {
	return Peer{
		owner: arc.new(PeerData{
			epoch_number:       arc.new_atomic(epoch)
			next_connection_id: arc.new_atomic(u32(0))
			storage:            &PeerStorage{}
		})
	}
}

pub fn (peer &Peer) epoch() u32 { return peer.owner.get().epoch_number.load() }

pub struct AddedConnection {
pub:
	id ConnectionId
pub mut:
	io       IoTask
	incoming IncomingStream
}

pub fn (peer &Peer) add_connection(transport arc.Arc[NativeHandle], _ u64, mut runtime Runtime) AddedConnection {
	// For outgoing messages, use an unbounded channel so that application code
	// can always send messages without yielding. For incoming messages, use a
	// bounded channel so that other peers will receive backpressure if they send
	// messages faster than this peer can process them.
	mut incoming := runtime.channel(.bounded, incoming_buffer_size)
	defer { incoming.drop() }
	mut outgoing := runtime.channel(.unbounded, 0)
	defer { outgoing.drop() }
	id := ConnectionId{peer.epoch(), peer.owner.get().next_connection_id.add(1)}
	state := ConnectionState{
		outgoing:         outgoing.sender.clone()
		next_message_id:  arc.new_atomic(u32(0))
		responses:        new_table()
		stream_responses: new_table()
	}
	io := IoTask{
		trace:     [runtime.trace_sink()]
		peer:      peer.clone()
		id:        id
		responses: state.responses.clone()
		streams:   state.stream_responses.clone()
		outgoing:  outgoing.receiver.clone()
		incoming:  incoming.sender.clone()
		transport: transport
	}
	stream := peer.register_connection(id, state, incoming.receiver.clone(), runtime.trace_sink())
	return AddedConnection{ id: id, io: io, incoming: stream }
}

pub fn (peer &Peer) disconnect(id ConnectionId) {
	mut data := unsafe { peer.owner.get().storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	data.connections.delete(id.key())
}

pub fn (peer &Peer) teardown() {
	mut data := unsafe { peer.owner.get().storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	data.connections.clear()
}

pub fn (peer &Peer) connection_state(id ConnectionId) !ConnectionState {
	mut data := unsafe { peer.owner.get().storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	if id.key() in data.connections { return data.connections[id.key()].clone() }
	return error('no such connection: ${id}')
}

pub struct ReceivedEnvelope {
pub:
	envelope    Envelope
	received_at u64
}

pub struct DynamicPoll {
pub:
	ready  bool
	values []ReceivedEnvelope
}

pub struct DynamicFuture implements Drop {
mut:
	receivers  []arc.Arc[NativeHandle]
	send_error string
	type_name  string
	finished   bool
}

pub fn (mut future DynamicFuture) poll(mut runtime Runtime) !DynamicPoll {
	if future.finished { return error('request future already completed') }
	if future.send_error.len > 0 {
		future.finished = true
		return error(future.send_error.clone())
	}
	mut event := runtime.poll_delivery(&future.receivers[0])
	if event.state == .pending { return DynamicPoll{} }
	future.finished = true
	if event.state == .closed { return error('connection was closed') }
	if event.values.len != 1 { return error('channel returned invalid response count') }
	mut response := event.values.pop()
	defer { release_handles(mut response.barriers) }
	// wait for reception
	if response.failure.len > 0 { return error(response.failure.clone()) }
	if response.envelope.payload.kind == .rpc_error {
		return response_error(&response.envelope.payload, &future.type_name)
	}
	return DynamicPoll{ ready: true, values: [ReceivedEnvelope{ envelope: response.envelope, received_at: response.received_at }] }
}

pub struct RequestFuture {
mut:
	dynamic       DynamicFuture
	receiver      ConnectionId
	response_type string
}

pub fn (mut future RequestFuture) poll(mut runtime Runtime) !RequestPoll {
	mut response := future.dynamic.poll(mut runtime)!
	if !response.ready { return RequestPoll{} }
	value := response.values.pop()
	if value.envelope.payload.type_name != future.response_type {
		return error('received response of the wrong type')
	}
	return RequestPoll{
		ready:     true
		envelopes: [TypedEnvelope{
			message_id:         value.envelope.id
			sender_id:          future.receiver.to_peer_id()
			original_sender_id: value.envelope.original_sender_id
			payload:            value.envelope.payload
			received_at:        value.received_at
		}]
	}
}

pub struct PayloadPoll {
pub:
	ready  bool
	values []Payload
}

pub struct PayloadFuture {
mut:
	inner RequestFuture
}

pub fn (mut future PayloadFuture) poll(mut runtime Runtime) !PayloadPoll {
	mut result := future.inner.poll(mut runtime)!
	if !result.ready { return PayloadPoll{} }
	value := result.envelopes.pop()
	return PayloadPoll{ ready: true, values: [value.payload] }
}

/// Make a request and wait for a response.
pub fn (peer &Peer) request(receiver ConnectionId, request Request, mut runtime Runtime) PayloadFuture {
	return PayloadFuture{ inner: peer.request_internal(none, receiver, request, mut runtime) }
}

pub fn (peer &Peer) request_envelope(receiver ConnectionId, request Request, mut runtime Runtime) RequestFuture {
	return peer.request_internal(none, receiver, request, mut runtime)
}

pub fn (peer &Peer) forward_request(sender ConnectionId, receiver ConnectionId, request Request, mut runtime Runtime) PayloadFuture {
	return PayloadFuture{ inner: peer.request_internal(sender, receiver, request, mut runtime) }
}

fn (peer &Peer) request_internal(sender ?ConnectionId, receiver ConnectionId, request Request, mut runtime Runtime) RequestFuture {
	original_sender := if id := sender { ?PeerId(id.to_peer_id()) } else { ?PeerId(none) }
	name := request.payload.type_name.clone()
	envelope := Envelope{ payload: request.payload, original_sender_id: original_sender }
	return RequestFuture{
		dynamic:       peer.request_dynamic(receiver, envelope, name, mut runtime)
		receiver:      receiver
		response_type: request.response_type
	}
}

/// Make a request and wait for a response.
///
/// The caller must make sure to deserialize the response into the request's
/// response type. This interface is only useful in trait objects, where
/// generics can't be used. If you have a concrete type, use `request`.
pub fn (peer &Peer) request_dynamic(receiver ConnectionId, envelope Envelope, type_name string, mut runtime Runtime) DynamicFuture {
	mut channel := runtime.channel(.oneshot, 1)
	defer { channel.drop() }
	mut result := DynamicFuture{ receivers: [channel.receiver.clone()], type_name: type_name }
	mut state := peer.connection_state(receiver) or {
		result.send_error = err.msg()
		return result
	}
	defer { state.drop() }
	mut message := envelope
	message.id = state.next_message_id.add(1)
	// requesting to forward the response on the oneshot tx
	// when it's envelope.id matches the one for the request we are about to send
	state.responses.get().insert(message.id, channel.sender.clone()) or {
		result.send_error = err.msg()
		return result
	}
	// request that the message is send at some point in the future
	if !runtime.send_message(&state.outgoing, Message{ envelope: message }) {
		result.send_error = 'connection was closed'
	}
	return result
}

pub fn (peer &Peer) send(receiver ConnectionId, payload Payload, mut runtime Runtime) ! {
	mut state := peer.connection_state(receiver)!
	defer { state.drop() }
	id := state.next_message_id.add(1)
	if !runtime.send_message(&state.outgoing, Message{ envelope: Envelope{ id: id, payload: payload } }) {
		return error('connection was closed')
	}
}

pub fn (peer &Peer) send_dynamic(receiver ConnectionId, envelope Envelope, mut runtime Runtime) ! {
	mut state := peer.connection_state(receiver)!
	defer { state.drop() }
	if !runtime.send_message(&state.outgoing, Message{ envelope: envelope }) {
		return error('connection was closed')
	}
}

pub fn (peer &Peer) forward_send(sender ConnectionId, receiver ConnectionId, payload Payload, mut runtime Runtime) ! {
	mut state := peer.connection_state(receiver)!
	defer { state.drop() }
	id := state.next_message_id.add(1)
	if !runtime.send_message(&state.outgoing, Message{ envelope: Envelope{ id: id, payload: payload, original_sender_id: sender.to_peer_id() } }) {
		return error('connection was closed')
	}
}

pub fn (peer &Peer) respond(receipt Receipt, response Payload, mut runtime Runtime) ! {
	mut state := peer.connection_state(from_peer_id(receipt.sender_id))!
	defer { state.drop() }
	id := state.next_message_id.add(1)
	if !runtime.send_message(&state.outgoing, Message{ envelope: Envelope{ id: id, payload: response, responding_to: receipt.message_id } }) {
		return error('connection was closed')
	}
}

pub fn (peer &Peer) end_stream(receipt Receipt, mut runtime Runtime) ! {
	peer.respond(receipt, Payload{ kind: .end_stream, type_name: 'EndStream' }, mut runtime)!
}

pub fn (peer &Peer) respond_with_error(receipt Receipt, response Payload, mut runtime Runtime) ! {
	peer.respond(receipt, response, mut runtime)!
}

pub fn (peer &Peer) respond_with_unhandled_message(sender ConnectionId, request_message_id u32, message_type_name &string, mut runtime Runtime) ! {
	peer.respond(Receipt{ sender_id: sender.to_peer_id(), message_id: request_message_id },
		Payload{ kind: .rpc_error, type_name: 'Error', error_code: 0, error_message: 'message ${*message_type_name} was not handled' }, mut runtime)!
}

pub fn (peer &Peer) serialize(mut serializer Serializer) !string {
	mut data := unsafe { peer.owner.get().storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	mut connections := []ConnectionSnapshot{}
	for key in data.connections.keys() {
		connections << ConnectionSnapshot{ id: ConnectionId{u32(key >> 32), u32(key)}, next_message_id: data.connections[key].next_message_id.load() }
	}
	type_name := 'Peer'
	field_name := 'connections'
	return serializer.serialize_peer(&type_name, 2, &field_name, connections)!
}

@[markused]
fn (mut future DynamicFuture) drop() {
	release_handles(mut future.receivers)
	unsafe {
		future.receivers.free()
		future.send_error.free()
		future.type_name.free()
	}
}
