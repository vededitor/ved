// SPDX-License-Identifier: GPL-3.0-or-later
module predictionanthropic

import modules.llm.providers.anthropicclient as wire

// SipHash rounds retained from the sibling predictionopenaiclient port.
// Rust DefaultHasher uses SipHash-1-3 with zero keys. Hash(str) appends 0xff;
// u64 and the 64-bit target's usize are written in native little-endian order.
// Message roles intentionally do not participate, matching the source cache.
struct Sip13 {
mut:
	v0 u64 = 0x736f6d6570736575
	v1 u64 = 0x646f72616e646f6d
	v2 u64 = 0x6c7967656e657261
	v3 u64 = 0x7465646279746573
}

fn rotl(value u64, bits u32) u64 { return (value << bits) | (value >> (64 - bits)) }

fn (mut state Sip13) round() {
	state.v0 += state.v1
	state.v1 = rotl(state.v1, 13)
	state.v1 ^= state.v0
	state.v0 = rotl(state.v0, 32)
	state.v2 += state.v3
	state.v3 = rotl(state.v3, 16)
	state.v3 ^= state.v2
	state.v0 += state.v3
	state.v3 = rotl(state.v3, 21)
	state.v3 ^= state.v0
	state.v2 += state.v1
	state.v1 = rotl(state.v1, 17)
	state.v1 ^= state.v2
	state.v2 = rotl(state.v2, 32)
}

pub fn siphash13(bytes &[]u8) u64 {
	mut state := Sip13{}
	mut offset := 0
	for offset + 8 <= bytes.len {
		mut word := u64(0)
		for i in 0 .. 8 { word |= u64((*bytes)[offset + i]) << u32(8 * i) }
		state.v3 ^= word
		state.round()
		state.v0 ^= word
		offset += 8
	}
	mut tail := u64(bytes.len & 255) << 56
	for i in offset .. bytes.len { tail |= u64((*bytes)[i]) << u32(8 * (i - offset)) }
	state.v3 ^= tail
	state.round()
	state.v0 ^= tail
	state.v2 ^= 0xff
	for _ in 0 .. 3 { state.round() }
	return state.v0 ^ state.v1 ^ state.v2 ^ state.v3
}

fn hash_string(text &string, mut bytes []u8) {
	bytes << text.bytes()
	bytes << u8(255)
}

fn hash_u64(value u64, mut bytes []u8) {
	for i in 0 .. 8 { bytes << u8(value >> u32(8 * i)) }
}

pub fn request_hash(model &string, max_tokens u64, messages &[]wire.Message, seed ?u64) string {
	mut bytes := []u8{}
	hash_string(model, mut bytes)
	hash_u64(max_tokens, mut bytes)
	for message in *messages {
		content := message_content_to_string(&message.content)
		hash_string(&content, mut bytes)
	}
	if value := seed { hash_u64(value, mut bytes) }
	return '${siphash13(&bytes):016x}'
}
