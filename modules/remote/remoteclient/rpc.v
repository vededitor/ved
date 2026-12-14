// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

import sync.arc

struct StreamRegistry implements Owned, Drop {
mut:
	senders map[u32]Sender
}

@[markused]
fn (mut value StreamRegistry) drop() {
	for key in value.senders.keys() { value.senders[key].drop() }
	value.senders = map[u32]Sender{}
}

struct ChannelData implements Owned, Drop {
mut:
	host                    Host
	name                    string
	wsl_interop             bool
	next_message_id         u32
	max_received_message_id u32
	outgoing                []Sender
	incoming                []Receiver
	buffer                  []Envelope
	responses               map[u32]Sender
	streams                 arc.Arc[StreamRegistry]
	remote_started          []Signal[bool]
	barriers                []BarrierWait
	handshake_id            u32
	ready                   []Signal[bool]
	reader_closed           bool
	reader_failure          string
}

@[markused]
fn (mut value ChannelData) drop() {
	for i in 0 .. value.outgoing.len { value.outgoing[i].drop() }
	value.outgoing = []Sender{}
	for i in 0 .. value.incoming.len { value.incoming[i].drop() }
	value.incoming = []Receiver{}
	for i in 0 .. value.buffer.len { value.buffer[i].drop() }
	value.buffer = []Envelope{}
	for id in value.responses.keys() { value.responses[id].drop() }
	value.responses = map[u32]Sender{}
	value.streams.drop()
	for i in 0 .. value.remote_started.len { value.remote_started[i].drop() }
	value.remote_started = []Signal[bool]{}
	for i in 0 .. value.ready.len { value.ready[i].drop() }
	value.ready = []Signal[bool]{}
	for i in 0 .. value.barriers.len { value.barriers[i].drop() }
	value.barriers = []BarrierWait{}
	value.host.drop()
	value.name = ''
	value.reader_failure = ''
}

pub struct ChannelClient implements Owned, IClone, Drop {
	owner arc.Arc[ChannelData]
}

pub fn (value &ChannelClient) clone() ChannelClient {
	return ChannelClient{ owner: value.owner.clone() }
}

@[markused]
pub fn (mut value ChannelClient) drop() { value.owner.drop() }

pub fn channel_client(incoming Receiver, outgoing Sender, host Host, name string, has_wsl_interop bool) ChannelClient {
	mut retained_host := host
	defer { retained_host.drop() }
	value := ChannelClient{ owner: arc.new(ChannelData{ host: retained_host.for_channel(), name: name, wsl_interop: has_wsl_interop, incoming: [incoming], outgoing: [outgoing], streams: arc.new(StreamRegistry{}), remote_started: [signal[bool]()] }) }
	value.start_handling_messages()
	return value
}

pub fn proto_client_from_channels(incoming Receiver, outgoing Sender, host Host, name string, has_wsl_interop bool) ChannelClient {
	return channel_client(incoming, outgoing, host, name, has_wsl_interop)
}

pub fn (value &ChannelClient) wait_for_remote_started() SignalWait[bool] {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	return value.owner.get().remote_started[0].wait()
}

pub fn (value &ChannelClient) send_handshake() !u32 {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	id := data.next_message_id
	data.next_message_id++
	data.outgoing[0].send(Envelope{ id: id, kind: .remote_started, type_name: 'RemoteStarted' })!
	return id
}

pub fn (value &ChannelClient) start_handling_messages() {
	id := value.send_handshake() or {
		C.zrc_lock()
		mut data := unsafe { value.owner.get() }
		data.reader_failure = err.msg()
		data.reader_closed = true
		C.zrc_unlock()
		return
	}
	C.zrc_lock()
	mut data := unsafe { value.owner.get() }
	data.handshake_id = id
	C.zrc_unlock()
}

// One call drains immediately ready messages up to the first response-consumer barrier.
// The embedding executor calls this again when a channel or barrier wakes.
pub fn (value &ChannelClient) read_messages() ! {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.reader_failure.len > 0 { return error(data.reader_failure.clone()) }
	if data.reader_closed { return }
	for {
		if data.barriers.len > 0 {
			if !data.barriers[0].done() { return }
			data.barriers[0].drop()
			data.barriers = []BarrierWait{}
		}
		mut next := data.incoming[0].poll()
		defer { next.drop() }
		if next.status == .pending { return }
		if next.status == .closed {
			data.reader_closed = true
			for i in 0 .. data.ready.len { data.ready[i].drop() }
			data.ready = []Signal[bool]{}
			return
		}
		mut message := next.items[0].message.clone()
		defer { message.drop() }
		if response := message.responding_to {
			if response == data.handshake_id && message.kind == .ack {
				if data.ready.len > 0 {
					data.ready[0].set(true)
					data.ready[0].drop()
					data.ready = []Signal[bool]{}
				}
				// Handshake replies do not acknowledge buffered messages that still need replay.
				continue
			}
		}
		value.handle_message(message.clone())!
	}
}

pub fn (value &ChannelClient) handle_message(envelope Envelope) ! {
	mut message := envelope
	defer { message.drop() }
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if ack := message.ack_id {
		for data.buffer.len > 0 && data.buffer[0].id <= ack {
			data.buffer[0].drop()
			data.buffer.delete(0)
		}
	}
	if message.kind == .flush_buffered_messages {
		data.host.info('${data.name}:remote message received. name:FlushBufferedMessages')
		for i in 0 .. data.buffer.len { data.outgoing[0].send(data.buffer[i].clone()) or {} }
		id := data.next_message_id
		data.next_message_id++
		data.outgoing[0].send(Envelope{ id: id, responding_to: message.id, kind: .ack, type_name: 'Ack' }) or {}
		return
	}
	if message.kind == .remote_started {
		data.remote_started[0].set(true)
		id := data.next_message_id
		data.next_message_id++
		data.outgoing[0].send(Envelope{ id: id, responding_to: message.id, kind: .ack, type_name: 'Ack' }) or {}
		return
	}
	// Rust stores the received ID; it deliberately does not take max(old, incoming).
	data.max_received_message_id = message.id
	if response := message.responding_to {
		if message.kind == .absent { return }
		if response in data.responses {
			mut sender := data.responses[response].clone()
			defer { sender.drop() }
			data.responses[response].drop()
			data.responses.delete(response + u32(0))
			guard, wait := barrier()
			sender.deliver(Delivery{ message: message.clone(), barriers: [guard] }) or {}
			data.barriers << wait
		} else {
			mut registry := unsafe { data.streams.get() }
			if response in registry.senders {
				mut sender := registry.senders[response].clone()
				defer { sender.drop() }
				if message.kind == .rpc_error || message.kind == .end_stream {
					registry.senders[response].drop()
					registry.senders.delete(response + u32(0))
				}
				guard, wait := barrier()
				sender.deliver(Delivery{ message: message.clone(), barriers: [guard] }) or {
					if response in registry.senders {
						registry.senders[response].drop()
						registry.senders.delete(response + u32(0))
					}
					return
				}
				data.barriers << wait
			}
		}
		return
	}
	// Protobuf decoding/handler lookup belongs to rpc::ProtoMessageHandlerSet.
	// A zero code denotes a payload that build_typed_envelope cannot decode.
	mut lookup := data.host.backend.call(data.host.backend.resource.resource(), NativeRequest{ kind: .lookup_message_handler, message: message.clone() })!
	defer { lookup.drop() }
	if lookup.failure.len > 0 { return error(lookup.failure.clone()) }
	if lookup.code == 0 { return }
	type_name := if lookup.texts.len > 0 {
		lookup.texts[0].clone()
	} else {
		message.type_name.clone()
	}
	if lookup.found {
		data.host.info('${data.name}:remote message received. name:${type_name}')
		operation := data.host.backend.start(NativeRequest{ kind: .handle_message, message: message.clone(), resources: lookup.resources.clone() })!
		data.host.detach_handler(operation, type_name, message.id, value.clone())!
	} else {
		data.host.info('${data.name}:unhandled remote message name:${type_name}')
		value.send_response(Envelope{ responding_to: message.id, kind: .rpc_error, type_name: 'Error', error_message: 'no handler registered for ${type_name}' }) or { data.host.info(err.msg()) }
	}
}

pub fn (value &ChannelClient) reconnect(incoming Receiver, outgoing Sender) SignalWait[bool] {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	for i in 0 .. data.outgoing.len { data.outgoing[i].drop() }
	data.outgoing = [outgoing]
	mut ready := signal[bool]()
	wait := ready.wait()
	id := value.send_handshake() or {
		data.reader_failure = err.msg()
		data.reader_closed = true
		for i in 0 .. data.incoming.len { data.incoming[i].drop() }
		data.incoming = [incoming]
		return wait
	}
	for i in 0 .. data.incoming.len { data.incoming[i].drop() }
	data.incoming = [incoming]
	for i in 0 .. data.ready.len { data.ready[i].drop() }
	data.ready = [ready]
	for i in 0 .. data.barriers.len { data.barriers[i].drop() }
	data.barriers = []BarrierWait{}
	data.handshake_id = id
	data.reader_closed = false
	data.reader_failure = ''
	return wait
}

pub struct ResponsePoll implements Owned, Drop {
pub mut:
	status       PollStatus
	failure      string
	request_type string
	messages     []Envelope
}

@[markused]
pub fn (mut value ResponsePoll) drop() {
	value.failure = ''
	value.request_type = ''
	for i in 0 .. value.messages.len { value.messages[i].drop() }
	value.messages = []Envelope{}
}

pub struct RequestFuture implements Owned, Drop {
mut:
	receiver       []Receiver
	client         arc.Weak[ChannelData]
	type_name      string
	expected       PayloadKind
	expected_type  string
	check_expected bool
	deadline       u64
	timeout_ms     u64
	started        bool
	timeout_error  string
	resync         bool
	done           bool
}

@[markused]
pub fn (mut value RequestFuture) drop() {
	for i in 0 .. value.receiver.len { value.receiver[i].drop() }
	value.receiver = []Receiver{}
	value.client.drop()
	value.type_name = ''
	value.expected_type = ''
	value.timeout_error = ''
}

pub fn (mut value RequestFuture) poll(now_ms u64) ResponsePoll {
	if value.done { return ResponsePoll{ status: .closed } }
	if !value.started {
		value.started = true
		if value.timeout_ms > 0 { value.deadline = now_ms + value.timeout_ms }
	}
	mut result := value.receiver[0].poll()
	defer { result.drop() }
	if result.status == .pending {
		if value.deadline == 0 || now_ms < value.deadline {
			return ResponsePoll{ status: .pending }
		}
		value.done = true
		value.receiver[0].drop()
		value.receiver = []Receiver{}
		return ResponsePoll{ status: .ready, failure: value.timeout_error.clone() }
	}
	value.done = true
	value.receiver[0].drop()
	value.receiver = []Receiver{}
	if result.status == .closed {
		return ResponsePoll{ status: .ready, failure: 'connection lost' }
	}
	mut message := result.items[0].message.clone()
	defer { message.drop() }
	if result.items[0].failure.len > 0 {
		return ResponsePoll{ status: .ready, failure: result.items[0].failure.clone() }
	}
	if message.kind == .rpc_error {
		return ResponsePoll{ status: .ready, failure: message.error_message.clone(), request_type: value.type_name.clone(), messages: [message.clone()] }
	}
	if value.check_expected && (message.kind != value.expected || (value.expected_type.len > 0 && message.type_name != value.expected_type)) {
		return ResponsePoll{ status: .ready, failure: 'received a response of the wrong type' }
	}
	if owner := value.client.upgrade() {
		mut client := ChannelClient{ owner: owner }
		defer { client.drop() }
		if value.resync { client.replay_buffer() }
		client.owner.get().host.info('remote request finish. name:${value.type_name}')
	}
	return ResponsePoll{ status: .ready, messages: [message.clone()] }
}

pub fn (value &ChannelClient) request(message Envelope, expected PayloadKind) RequestFuture {
	return value.request_internal(message, true, expected)
}

pub fn (value &ChannelClient) request_internal(message Envelope, buffered bool, expected PayloadKind) RequestFuture {
	value.owner.get().host.info('remote request start. name:${message.type_name}')
	mut future := value.request_dynamic(message, buffered)
	future.expected = expected
	future.check_expected = true
	return future
}

pub fn (value &ChannelClient) resync(timeout_ms u64, _ u64) RequestFuture {
	// Queue the flush now, before the caller waits for the new handshake.
	mut future := value.request_internal(envelope(.flush_buffered_messages, 'FlushBufferedMessages'), false, .ack)
	future.timeout_ms = timeout_ms
	future.timeout_error = 'Timed out resyncing remote client'
	future.resync = true
	return future
}

pub fn (value &ChannelClient) ping(timeout_ms u64, _ u64) RequestFuture {
	mut future := value.request_internal(envelope(.ping, 'Ping'), true, .ack)
	future.timeout_ms = timeout_ms
	future.timeout_error = 'Timed out pinging remote client'
	return future
}

pub fn (value &ChannelClient) send(message Envelope) ! {
	value.owner.get().host.info('remote send name:${message.type_name}')
	value.send_dynamic(message)!
}

pub fn (value &ChannelClient) request_dynamic(envelope Envelope, buffered bool) RequestFuture {
	mut message := envelope
	defer { message.drop() }
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	id := data.next_message_id
	data.next_message_id++
	message.id = id
	sender, receiver := channel(1)
	data.responses[id] = sender
	if buffered {
		value.send_buffered(message.clone())
	} else {
		value.send_unbuffered(message.clone())
	}
	return RequestFuture{ receiver: [receiver], client: value.owner.downgrade(), type_name: message.type_name.clone(), expected_type: message.expected_response_type.clone() }
}

pub struct ResponseStream implements Owned, Drop {
mut:
	receiver  []Receiver
	registry  arc.Arc[StreamRegistry]
	id        u32
	closed    bool
	type_name string
}

@[markused]
pub fn (mut value ResponseStream) drop() {
	if !value.closed {
		C.zrc_lock()
		mut registry := unsafe { value.registry.get() }
		if value.id in registry.senders {
			registry.senders[value.id].drop()
			registry.senders.delete(value.id)
		}
		C.zrc_unlock()
		value.closed = true
	}
	for i in 0 .. value.receiver.len { value.receiver[i].drop() }
	value.receiver = []Receiver{}
	value.registry.drop()
	value.type_name = ''
}

pub fn (mut value ResponseStream) poll() ResponsePoll {
	if value.closed { return ResponsePoll{ status: .closed } }
	mut result := value.receiver[0].poll()
	defer { result.drop() }
	if result.status != .ready { return ResponsePoll{ status: result.status } }
	mut message := result.items[0].message.clone()
	defer { message.drop() }
	if result.items[0].failure.len > 0 {
		return ResponsePoll{ status: .ready, failure: result.items[0].failure.clone() }
	}
	if message.kind == .end_stream { return value.poll() }
	if message.kind == .rpc_error {
		return ResponsePoll{ status: .ready, failure: message.error_message.clone(), request_type: value.type_name.clone(), messages: [message.clone()] }
	}
	return ResponsePoll{ status: .ready, messages: [message.clone()] }
}

pub fn (value &ChannelClient) request_stream_dynamic(envelope Envelope) ResponseStream {
	mut message := envelope
	defer { message.drop() }
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	id := data.next_message_id
	data.next_message_id++
	message.id = id
	sender, receiver := channel(0)
	mut registry := unsafe { data.streams.get() }
	registry.senders[id] = sender
	value.send_buffered(message.clone())
	return ResponseStream{ receiver: [receiver], registry: data.streams.clone(), id: id, type_name: message.type_name.clone() }
}

pub fn (value &ChannelClient) send_dynamic(envelope Envelope) ! {
	mut message := envelope
	defer { message.drop() }
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	message.id = data.next_message_id
	data.next_message_id++
	value.send_buffered(message.clone())
}

pub fn (value &ChannelClient) send_buffered(envelope Envelope) {
	mut message := envelope
	defer { message.drop() }
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	message.ack_id = data.max_received_message_id
	data.buffer << message.clone()
	// Disconnect errors are intentionally ignored: buffered messages are replayed.
	data.outgoing[0].send(message.clone()) or {}
}

pub fn (value &ChannelClient) send_unbuffered(envelope Envelope) {
	mut message := envelope
	defer { message.drop() }
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	message.ack_id = data.max_received_message_id
	data.outgoing[0].send(message.clone()) or {}
}

fn (value &ChannelClient) replay_buffer() {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.owner.get()
	for i in 0 .. data.buffer.len { data.outgoing[0].send(data.buffer[i].clone()) or {} }
}

pub fn (value &ChannelClient) request_stream(message Envelope) ResponseStream {
	return value.request_stream_dynamic(message)
}

pub fn (value &ChannelClient) send_response(message Envelope) ! { value.send_dynamic(message)! }

pub fn (value &'a ChannelClient) message_handler_set['a]() &'a Backend {
	return &value.owner.get().host.backend
}

pub fn (_ &ChannelClient) is_via_collab() bool { return false }

pub fn (value &ChannelClient) has_wsl_interop() bool { return value.owner.get().wsl_interop }

pub fn (value &ChannelClient) buffered_messages() []Envelope {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	return value.owner.get().buffer.clone()
}

pub fn (value &ChannelClient) pending_requests() int {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	return value.owner.get().responses.len
}

pub fn (value &ChannelClient) pending_streams() int {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	return value.owner.get().streams.get().senders.len
}
