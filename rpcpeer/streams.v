// SPDX-License-Identifier: GPL-3.0-or-later
module rpcpeer

import sync.arc

pub struct StreamFuture implements Drop {
mut:
	receivers     []arc.Arc[NativeHandle]
	tables        []arc.Arc[ResponseTable]
	message_id    u32
	request_type  string
	response_type string
	send_error    string
	started       bool
}

pub fn (mut future StreamFuture) start() !ResponseStream {
	if future.started { return error('stream future already completed') }
	future.started = true
	if future.send_error.len > 0 { return error(future.send_error.clone()) }
	mut table := future.tables.pop()
	defer { table.drop() }
	return ResponseStream{
		receiver:      future.receivers.pop()
		table:         table.downgrade()
		message_id:    future.message_id
		request_type:  future.request_type.clone()
		response_type: future.response_type.clone()
	}
}

pub fn (peer &Peer) request_stream(receiver ConnectionId, request Request, mut runtime Runtime) StreamFuture {
	name := request.payload.type_name.clone()
	mut stream := peer.request_stream_dynamic(receiver, Envelope{ payload: request.payload }, name, mut runtime)
	stream.response_type = request.response_type
	return stream
}

pub fn (peer &Peer) request_stream_dynamic(receiver ConnectionId, envelope Envelope, request_type string, mut runtime Runtime) StreamFuture {
	mut channel := runtime.channel(.unbounded, 0)
	defer { channel.drop() }
	mut result := StreamFuture{ receivers: [channel.receiver.clone()], request_type: request_type }
	mut state := peer.connection_state(receiver) or {
		result.send_error = err.msg()
		return result
	}
	defer { state.drop() }
	mut message := envelope
	message.id = state.next_message_id.add(1)
	result.message_id = message.id
	state.stream_responses.get().insert(message.id, channel.sender.clone()) or {
		result.send_error = err.msg()
		return result
	}
	if !runtime.send_message(&state.outgoing, Message{ envelope: message }) {
		state.stream_responses.get().remove(result.message_id)
		result.send_error = 'connection was closed'
		return result
	}
	result.tables << state.stream_responses.clone()
	return result
}

pub struct ResponseStream implements Drop {
mut:
	receiver      arc.Arc[NativeHandle]
	table         arc.Weak[ResponseTable]
	message_id    u32
	request_type  string
	response_type string
	ended         bool
}

fn (stream &ResponseStream) remove_channel() {
	if mut table := stream.table.upgrade() {
		defer { table.drop() }
		table.get().remove(stream.message_id)
	}
}

pub fn (mut stream ResponseStream) poll(mut runtime Runtime) !StreamPoll {
	if stream.ended { return StreamPoll{ state: .closed } }
	mut received := runtime.poll_delivery(&stream.receiver)
	if received.state == .pending { return StreamPoll{ state: .pending } }
	if received.state == .closed {
		stream.ended = true
		if mut table := stream.table.upgrade() {
			defer { table.drop() }
			if !table.get().is_open() { return error('connection closed') }
		} else {
			return error('connection closed')
		}
		return StreamPoll{ state: .closed }
	}
	if received.values.len != 1 { return error('channel returned invalid response count') }
	mut response := received.values.pop()
	defer { release_handles(mut response.barriers) }
	if response.failure.len > 0 { return error(response.failure.clone()) }
	if response.envelope.payload.kind == .rpc_error {
		// Remove the transmitting end of the response channel to end the stream.
		stream.remove_channel()
		stream.ended = true
		return response_error(&response.envelope.payload, &stream.request_type)
	}
	if response.envelope.payload.kind == .end_stream {
		// Remove the transmitting end of the response channel to end the stream.
		stream.remove_channel()
		stream.ended = true
		return StreamPoll{ state: .closed }
	}
	if stream.response_type.len > 0 && response.envelope.payload.type_name != stream.response_type {
		return error('received response of the wrong type')
	}
	return StreamPoll{ state: .ready, envelopes: [response.envelope] }
}

@[markused]
fn (mut stream ResponseStream) drop() {
	stream.remove_channel()
	stream.receiver.drop()
	stream.table.drop()
	unsafe {
		stream.request_type.free()
		stream.response_type.free()
	}
}

pub struct IncomingStream implements Drop {
mut:
	trace     []TraceSink
	id        ConnectionId
	receiver  arc.Arc[NativeHandle]
	responses arc.Arc[ResponseTable]
	streams   arc.Arc[ResponseTable]
	barriers  []arc.Arc[NativeHandle]
	ended     bool
}

fn (peer &Peer) register_connection(id ConnectionId, state ConnectionState, receiver arc.Arc[NativeHandle], trace TraceSink) IncomingStream {
	result := IncomingStream{ trace: [trace], id: id, receiver: receiver, responses: state.responses.clone(), streams: state.stream_responses.clone() }
	mut data := unsafe { peer.owner.get().storage }
	data.mutex.lock()
	data.connections[id.key()] = state
	data.mutex.unlock()
	return result
}

pub fn (mut incoming IncomingStream) next(mut runtime Runtime) !IncomingPoll {
	if incoming.ended { return IncomingPoll{ state: .closed } }
	for {
		if incoming.barriers.len > 0 {
			if runtime.poll_barrier(&incoming.barriers[0]) == .pending { return IncomingPoll{} }
			release_handles(mut incoming.barriers)
		}
		mut event := runtime.poll_message(&incoming.receiver)
		if event.state == .pending { return IncomingPoll{} }
		if event.state == .closed {
			incoming.ended = true
			return IncomingPoll{ state: .closed }
		}
		if event.values.len != 1 { return error('channel returned invalid message count') }
		message := event.values.pop()
		incoming.trace[0].emit(LogEvent{ connection: incoming.id, message_id: message.envelope.id, message: 'incoming message future: start' })
		if responding_to := message.envelope.responding_to {
			incoming.trace[0].emit(LogEvent{ connection: incoming.id, message_id: message.envelope.id, responding_to: responding_to + u32(0), message: 'incoming response: received' })
			mut response := incoming.responses.get().find(responding_to + u32(0), true) or { continue }
			defer {
				release_handles(mut response)
				unsafe { response.free() }
			}
			terminal := message.envelope.payload.kind in [.rpc_error, .end_stream]
			mut stream := incoming.streams.get().find(responding_to + u32(0), terminal) or { continue }
			defer {
				release_handles(mut stream)
				unsafe { stream.free() }
			}
			if response.len > 0 {
				mut channel := runtime.channel(.oneshot, 1)
				defer { channel.drop() }
				mut sender := response.pop()
				defer { sender.drop() }
				runtime.send_delivery(&sender, Delivery{ envelope: message.envelope, received_at: message.received_at, barriers: [channel.sender.clone()] })
				incoming.barriers << channel.receiver.clone()
			} else if stream.len > 0 {
				mut channel := runtime.channel(.oneshot, 1)
				defer { channel.drop() }
				mut sender := stream.pop()
				defer { sender.drop() }
				if !runtime.send_delivery(&sender, Delivery{ envelope: message.envelope, received_at: message.received_at, barriers: [channel.sender.clone()] }) {
					// The consumer has gone away, so drop the bookkeeping
					// for this stream rather than letting it accumulate
					// every subsequent message until a terminal frame.
					incoming.trace[0].emit(LogEvent{ level: .debug, connection: incoming.id, message_id: message.envelope.id, responding_to: responding_to + u32(0), message: 'incoming stream response: request future dropped' })
					incoming.streams.get().remove(responding_to + u32(0))
				} else {
					incoming.barriers << channel.receiver.clone()
				}
			} else {
				incoming.trace[0].emit(LogEvent{ level: .warning, connection: incoming.id, message_id: message.envelope.id, responding_to: responding_to + u32(0), message: 'incoming response: unknown request' })
				_ = runtime.build_typed_envelope(incoming.id.to_peer_id(), message.received_at, message.envelope)
			}
			continue
		}
		incoming.trace[0].emit(LogEvent{ connection: incoming.id, message_id: message.envelope.id, message: 'incoming message: received' })
		if typed := runtime.build_typed_envelope(incoming.id.to_peer_id(), message.received_at, message.envelope) {
			return IncomingPoll{ state: .ready, envelopes: [typed] }
		}
	}
	return IncomingPoll{}
}

@[markused]
fn (mut future StreamFuture) drop() {
	release_handles(mut future.receivers)
	for future.tables.len > 0 {
		mut owner := future.tables.pop()
		owner.drop()
	}
	unsafe {
		future.receivers.free()
		future.tables.free()
		future.request_type.free()
		future.response_type.free()
		future.send_error.free()
	}
}

@[markused]
fn (mut incoming IncomingStream) drop() {
	incoming.receiver.drop()
	incoming.responses.drop()
	incoming.streams.drop()
	release_handles(mut incoming.barriers)
	for incoming.trace.len > 0 { drop_owned(incoming.trace.pop()) }
	unsafe { incoming.trace.free() }
	unsafe { incoming.barriers.free() }
}
