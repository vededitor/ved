// SPDX-License-Identifier: GPL-3.0-or-later
module protocore

pub fn decode_from_slice(buffer &[]u8, codec &EnvelopeCodec) !Envelope {
	return codec.decode(buffer)!
}

pub fn (envelope &Envelope) encode_to_buffer(mut buffer []u8, codec &EnvelopeCodec) ! {
	codec.encode(envelope, mut buffer)!
}

pub fn (envelope &Envelope) encoded_size(codec &EnvelopeCodec) uint {
	return codec.encoded_len(envelope)
}

pub fn (payload Payload) into_envelope(id u32, responding_to ?u32, original_sender_id ?PeerId) Envelope {
	return Envelope{ id: id, responding_to: responding_to, original_sender_id: original_sender_id, payloads: [payload] }
}

fn own_envelope(envelope Envelope) Envelope { return envelope }

pub fn from_envelope(expected MessageKind, envelope Envelope) ?Payload {
	mut owned := own_envelope(envelope)
	defer { drop_owned(owned) }
	if owned.payloads.len == 0 || owned.payloads[0].kind != expected { return none }
	return owned.payloads.pop()
}

pub fn (envelope &Envelope) payload_kind() ?MessageKind {
	if envelope.payloads.len == 0 { return none }
	return envelope.payloads[0].kind
}

pub fn (envelope &Envelope) payload() ?Payload {
	if envelope.payloads.len == 0 { return none }
	return envelope.payloads[0].clone()
}

pub fn build_typed_envelope(sender_id PeerId, received_at_nanos u64, envelope Envelope) ?TypedEnvelope {
	mut owned := own_envelope(envelope)
	defer { drop_owned(owned) }
	if owned.payloads.len == 0 { return none }
	_ := message_descriptor(owned.payloads[0].kind) or { return none }
	payload := owned.payloads.pop()
	return TypedEnvelope{ sender_id: sender_id, original_sender_id: owned.original_sender_id, message_id: owned.id, payload: payload, received_at_nanos: received_at_nanos }
}

pub fn (envelope &TypedEnvelope) is_background() bool {
	descriptor := message_descriptor(envelope.payload.kind) or { return false }
	return descriptor.priority == .background
}

pub fn (envelope &TypedEnvelope) payload_type_name() string {
	descriptor := message_descriptor(envelope.payload.kind) or { return '<unknown>' }
	return descriptor.name
}

pub fn (payload &Payload) remote_entity_id() ?u64 {
	descriptor := message_descriptor(payload.kind) or { return none }
	return match descriptor.entity {
		.project { payload.body.get().project_id }
		.channel { payload.body.get().channel_id }
		.none { return none }
	}
}

pub fn (payload &Payload) buffer_id() ?u64 {
	descriptor := message_descriptor(payload.kind) or { return none }
	if !descriptor.lsp_request { return none }
	return payload.body.get().buffer_id
}

pub fn (payload &Payload) buffer_version() ?BufferVersionView {
	descriptor := message_descriptor(payload.kind) or { return none }
	if !descriptor.lsp_request { return none }
	return BufferVersionView{ owner: payload.body.clone() }
}

pub fn to_proto_query(payload Payload, project_id u64, request_id u64, server_id ?u64) !LspQuery {
	descriptor := message_descriptor(payload.kind) or { return error('unknown LSP request') }
	if !descriptor.lsp_request { return error('message is not an LSP request') }
	return LspQuery{ project_id: project_id, lsp_request_id: request_id, server_id: server_id, requests: [payload] }
}

pub fn response_to_proto_query(request MessageKind, response Payload, server_id u64) !LspResponse {
	descriptor := message_descriptor(request) or { return error('unknown LSP request') }
	expected := descriptor.lsp_response or { return error('message is not an LSP request') }
	if response.kind != expected { return error('incorrect LSP response type') }
	return LspResponse{ server_id: server_id, payload: response }
}

pub fn (query &LspQuery) query_name_and_write_permissions() (string, bool) {
	if query.requests.len == 0 { return '<unknown>', true }
	descriptor := message_descriptor(query.requests[0].kind) or { return '<unknown>', true }
	if !descriptor.lsp_request { return '<unknown>', true }
	return descriptor.name, descriptor.requires_write
}
