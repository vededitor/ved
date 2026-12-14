// Zed crates/proto/src/typed_envelope.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module typedprotoenvelope

import time

pub enum MessagePriority { foreground background }
pub struct PeerId {
pub:
	owner_id u32
	id u32
}
pub fn peer_id_from_u64(value u64) PeerId { return PeerId{owner_id: u32(value >> 32), id: u32(value)} }
pub fn (id PeerId) as_u64() u64 { return (u64(id.owner_id) << 32) | u64(id.id) }
pub fn (id PeerId) cmp(other PeerId) int {
	a := id.as_u64()
	b := other.as_u64()
	return if a < b { -1 } else if a > b { 1 } else { 0 }
}
pub fn (id PeerId) str() string { return '${id.owner_id}/${id.id}' }

// Missing protobuf codec; wire payloads are owned bytes, not borrowed data.
pub struct Envelope {
pub:
	id u32
	responding_to ?u32
	original_sender_id ?PeerId
	payload []u8
}
pub interface EnvelopedMessage {
	name() string
	priority() MessagePriority
	into_envelope(id u32, responding_to ?u32, original_sender_id ?PeerId) Envelope
}
pub interface EntityMessage {
	remote_entity_id() u64
}
// Response associations and from_envelope are supplied by the generic codec.
pub interface MessageCodec[T] {
	from_envelope(envelope Envelope) ?T
}
pub interface RequestMessage {
	response_type_name() string
}
pub struct VectorClockEntry {
pub:
	replica_id u32
	timestamp u64
}
// A trait to bind LSP request and responses for the proto layer.
// Should be used for every LSP request that has to traverse through the proto layer.
//
// lsp_messages macro in the same crate provides a convenient way to implement this.
pub interface LspRequestMessage {
	name() string
	response_type_name() string
	to_proto_query() []u8
	buffer_id() u64
	buffer_version() []VectorClockEntry
	// Whether to deduplicate the requests, or keep the previous ones running when another
	// request of the same kind is processed.
	stop_previous_requests() bool
}
pub interface LspResponseCodec[R] {
	response_to_proto_query(response R) []u8
}
pub struct LspRequestId {
pub:
	value u64
}
// A response from a single language server.
// There could be multiple responses for a single LSP request,
// from different servers.
pub struct ProtoLspResponse[R] {
pub:
	server_id u64
	response R
}
pub struct AnyTypedEnvelope {
pub:
	type_id u64
	type_name string
	priority MessagePriority
	original_sender_id ?PeerId
	sender_id PeerId
	message_id u32
	// Runtime type erasure uses owned wire data; codec handles its recovery.
	payload []u8
}
pub fn (e &AnyTypedEnvelope) payload_type_id() u64 { return e.type_id }
pub fn (e &AnyTypedEnvelope) payload_type_name() string { return e.type_name.clone() }
pub fn (e &AnyTypedEnvelope) is_background() bool { return e.priority == .background }
pub fn into_response[R](response ProtoLspResponse[AnyTypedEnvelope], expected_type u64, expected_name &string, request_name &string, decode fn ([]u8) !R) !ProtoLspResponse[R] {
	if response.response.type_id != expected_type {
		return error('cannot downcast LspResponse to ${*expected_name} for message ${*request_name}')
	}
	payload := decode(response.response.payload.clone())!
	return ProtoLspResponse[R]{server_id: response.server_id, response: payload}
}
pub struct Receipt[T] {
pub:
	sender_id PeerId
	message_id u32
}
pub struct TypedEnvelope[T] {
pub:
	sender_id PeerId
	original_sender ?PeerId
	message_id u32
	payload T
	received_at time.Time
}
pub fn (e &TypedEnvelope[T]) original_sender_id() !PeerId {
	return e.original_sender or { return error('missing original_sender_id') }
}
pub fn (e &TypedEnvelope[T]) receipt() Receipt[T] {
	return Receipt[T]{sender_id: e.sender_id, message_id: e.message_id}
}
