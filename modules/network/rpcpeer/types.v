// SPDX-License-Identifier: GPL-3.0-or-later
// Zed rpc/src/peer.rs, revision 1ee5d079e0c70319134f3579db345be210b808bb.
module rpcpeer

import modules.network.protoerror
import sync
import sync.arc

pub const keepalive_interval_ms = u64(1000)
pub const write_timeout_ms = u64(2000)
pub const receive_timeout_ms = u64(10000)
pub const incoming_buffer_size = 256

pub struct ConnectionId {
pub:
	owner_id u32
	id       u32
}

pub struct PeerId {
pub:
	owner_id u32
	id       u32
}

pub fn (id ConnectionId) to_peer_id() PeerId { return PeerId{id.owner_id, id.id} }

pub fn from_peer_id(id PeerId) ConnectionId { return ConnectionId{id.owner_id, id.id} }

pub fn (id ConnectionId) str() string { return '${id.owner_id}/${id.id}' }

fn (id ConnectionId) key() u64 { return u64(id.owner_id) << 32 | u64(id.id) }

pub enum PayloadKind {
	data
	rpc_error
	end_stream
}

pub struct Payload implements IClone {
pub:
	kind          PayloadKind
	type_name     string
	data          []u8
	error_code    int
	error_message string
	error_tags    []string
}

// Imported proto::RpcError projection preserves structured error metadata.
pub struct RpcError {
pub:
	request     string
	raw_message string
	error_code  int
	tags        []string
}

pub fn (failure &RpcError) structured() protoerror.AnyError {
	return protoerror.from_response(failure.error_code, &failure.raw_message, &failure.tags,
		&failure.request)
}

pub fn (failure &RpcError) msg() string {
	return failure.structured().msg()
}

pub fn (failure &RpcError) code() int { return failure.error_code }

fn response_error(payload &Payload, request &string) IError {
	return RpcError{
		request:     request.clone()
		raw_message: payload.error_message.clone()
		error_code:  payload.error_code
		tags:        payload.error_tags.clone()
	}
}

pub struct Envelope implements IClone {
pub mut:
	id                 u32
	responding_to      ?u32
	original_sender_id ?PeerId
	payload            Payload
}

pub struct Request {
pub:
	payload       Payload
	response_type string
}

pub struct Receipt {
pub:
	sender_id  PeerId
	message_id u32
}

pub struct TypedEnvelope {
pub:
	message_id         u32
	sender_id          PeerId
	original_sender_id ?PeerId
	payload            Payload
	received_at        u64
}

pub enum MessageKind {
	envelope
	ping
	pong
}

pub struct Message {
pub:
	kind        MessageKind
	envelope    Envelope
	received_at u64
}

pub interface NativeRelease {
mut:
	release(id u64)
}

@[noinit]
pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	leases []NativeRelease
}

pub fn native_handle(id u64, lease NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, leases: [lease] })
}

@[markused]
fn (mut handle NativeHandle) drop() {
	for handle.leases.len > 0 {
		mut lease := handle.leases.pop()
		lease.release(handle.id)
	}
	unsafe { handle.leases.free() }
}

pub struct ChannelPair implements Drop {
pub:
	sender   arc.Arc[NativeHandle]
	receiver arc.Arc[NativeHandle]
}

@[markused]
fn (mut pair ChannelPair) drop() {
	pair.sender.drop()
	pair.receiver.drop()
}

pub enum ChannelKind {
	unbounded
	bounded
	oneshot
}

pub enum Poll {
	pending
	ready
	closed
}

pub enum LogLevel {
	trace
	debug
	warning
	error
}

pub struct LogEvent {
pub:
	level         LogLevel
	connection    ConnectionId
	message_id    u32
	responding_to ?u32
	message       string
}

pub interface TraceSink {
	emit(event LogEvent)
}

pub struct Delivery {
pub:
	envelope    Envelope
	received_at u64
	failure     string
pub mut:
	// Native oneshot sender whose destruction resumes incoming dispatch.
	barriers []arc.Arc[NativeHandle]
}

pub struct DeliveryPoll {
pub:
	state  Poll
	values []Delivery
}

pub struct MessagePoll {
pub:
	state  Poll
	values []Message
}

// Missing futures channels, websocket message stream, and protobuf dispatch.
// Poll calls register the caller's wake with the native executor. Channel send
// consumes the payload even when closed. Channel receive transfers one payload.
pub interface Runtime {
mut:
	trace_sink() TraceSink
	channel(kind ChannelKind, capacity int) ChannelPair
	send_delivery(sender &arc.Arc[NativeHandle], delivery Delivery) bool
	poll_delivery(receiver &arc.Arc[NativeHandle]) DeliveryPoll
	send_message(sender &arc.Arc[NativeHandle], message Message) bool
	poll_message(receiver &arc.Arc[NativeHandle]) MessagePoll
	poll_barrier(receiver &arc.Arc[NativeHandle]) Poll
	begin_write(transport &arc.Arc[NativeHandle], message Message) !
	poll_write(transport &arc.Arc[NativeHandle]) !Poll
	poll_read(transport &arc.Arc[NativeHandle]) !MessagePoll
	poll_incoming_send(sender &arc.Arc[NativeHandle], message &Message) !Poll
	build_typed_envelope(sender PeerId, received_at u64, envelope Envelope) ?TypedEnvelope
}

@[heap]
struct TableStorage {
mut:
	mutex    &sync.Mutex = sync.new_mutex()
	open     bool        = true
	channels map[u32]arc.Arc[NativeHandle]
}

pub struct ResponseTable implements Drop {
	storage &TableStorage
}

fn new_table() arc.Arc[ResponseTable] { return arc.new(ResponseTable{ storage: &TableStorage{} }) }

// Interior mutation is restricted to these mutex-protected methods. The Arc
// borrow retains the table allocation through every call; no raw reference is
// returned and the last strong owner destroys the mutex and storage.
fn (table &ResponseTable) insert(id u32, sender arc.Arc[NativeHandle]) ! {
	mut data := unsafe { table.storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	if !data.open { return error('connection was closed') }
	data.channels[id] = sender
}

fn (table &ResponseTable) remove(id u32) {
	mut data := unsafe { table.storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	data.channels.delete(id)
}

fn (table &ResponseTable) find(id u32, remove bool) ![]arc.Arc[NativeHandle] {
	mut data := unsafe { table.storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	if !data.open { return error('connection closed') }
	if id in data.channels {
		owner := data.channels[id].clone()
		if remove { data.channels.delete(id) }
		return [owner]
	}
	return []arc.Arc[NativeHandle]{}
}

fn (table &ResponseTable) is_open() bool {
	mut data := unsafe { table.storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	return data.open
}

fn (table &ResponseTable) close() {
	mut data := unsafe { table.storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	if !data.open { return }
	data.open = false
	data.channels.clear()
}

pub fn (table &ResponseTable) len() int {
	mut data := unsafe { table.storage }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	return data.channels.len
}

@[markused]
fn (mut table ResponseTable) drop() {
	unsafe {
		table.storage.channels.free()
		table.storage.mutex.destroy()
		free(table.storage.mutex)
		free(table.storage)
	}
}

pub struct ConnectionState implements Drop {
pub:
	outgoing         arc.Arc[NativeHandle]
	next_message_id  arc.Atomic[u32]
	responses        arc.Arc[ResponseTable]
	stream_responses arc.Arc[ResponseTable]
}

pub fn (state &ConnectionState) clone() ConnectionState {
	return ConnectionState{
		outgoing:         state.outgoing.clone()
		next_message_id:  state.next_message_id.clone()
		responses:        state.responses.clone()
		stream_responses: state.stream_responses.clone()
	}
}

@[heap]
struct PeerStorage {
mut:
	mutex       &sync.Mutex = sync.new_mutex()
	connections map[u64]ConnectionState
}

pub struct PeerData implements Drop {
	epoch_number       arc.Atomic[u32]
	next_connection_id arc.Atomic[u32]
	storage            &PeerStorage
}

@[markused]
fn (mut peer PeerData) drop() {
	peer.epoch_number.drop()
	peer.next_connection_id.drop()
	unsafe {
		peer.storage.connections.free()
		peer.storage.mutex.destroy()
		free(peer.storage.mutex)
		free(peer.storage)
	}
}

pub struct Peer implements Drop {
pub:
	owner arc.Arc[PeerData]
}

pub fn (peer &Peer) clone() Peer { return Peer{ owner: peer.owner.clone() } }

pub struct ConnectionSnapshot {
pub:
	id              ConnectionId
	next_message_id u32
}

pub interface Serializer {
mut:
	serialize_peer(type_name &string, declared_fields int, field_name &string, connections []ConnectionSnapshot) !string
}

pub struct RequestPoll {
pub:
	ready     bool
	envelopes []TypedEnvelope
}

pub struct IncomingPoll {
pub:
	state     Poll
	envelopes []TypedEnvelope
}

pub struct StreamPoll {
pub:
	state     Poll
	envelopes []Envelope
}

fn release_handles(mut handles []arc.Arc[NativeHandle]) {
	for handles.len > 0 {
		mut handle := handles.pop()
		handle.drop()
	}
}

@[markused]
fn (mut state ConnectionState) drop() {
	state.outgoing.drop()
	state.next_message_id.drop()
	state.responses.drop()
	state.stream_responses.drop()
}

@[markused]
fn (mut peer Peer) drop() { peer.owner.drop() }
