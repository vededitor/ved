// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

// Rust DefaultHasher::new uses SipHash-1-3 with zero keys. Each Hash::hash(str)
// writes its UTF-8 bytes followed by 0xff, keeping consecutive labels separated.
// This is an implementation compatibility choice, not a Rust stability promise.
fn hash_rotate(value u64, bits int) u64 { return (value << bits) | (value >> (64 - bits)) }

fn sip_round(mut state []u64) {
	state[0] += state[1]
	state[1] = hash_rotate(state[1], 13)
	state[1] ^= state[0]
	state[0] = hash_rotate(state[0], 32)
	state[2] += state[3]
	state[3] = hash_rotate(state[3], 16)
	state[3] ^= state[2]
	state[0] += state[3]
	state[3] = hash_rotate(state[3], 21)
	state[3] ^= state[0]
	state[2] += state[1]
	state[1] = hash_rotate(state[1], 17)
	state[1] ^= state[2]
	state[2] = hash_rotate(state[2], 32)
}

pub fn rust_hash_strings(values []string) u64 {
	mut bytes := []u8{}
	for value in values {
		bytes << value.bytes()
		bytes << u8(255)
	}
	mut state := [u64(0x736f6d6570736575), u64(0x646f72616e646f6d), u64(0x6c7967656e657261),
		u64(0x7465646279746573)]
	mut offset := 0
	for offset + 8 <= bytes.len {
		mut word := u64(0)
		for index in 0 .. 8 { word |= u64(bytes[offset + index]) << (8 * index) }
		state[3] ^= word
		sip_round(mut state)
		state[0] ^= word
		offset += 8
	}
	mut tail := u64(bytes.len & 255) << 56
	for index in offset .. bytes.len { tail |= u64(bytes[index]) << ((index - offset) * 8) }
	state[3] ^= tail
	sip_round(mut state)
	state[0] ^= tail
	state[2] ^= u64(255)
	for _ in 0 .. 3 { sip_round(mut state) }
	return state[0] ^ state[1] ^ state[2] ^ state[3]
}
