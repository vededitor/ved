module windowa11y

// HashKey is the typed boundary for Rust's generic Hash trait. Bytes encode the
// same writes as Rust Hash; strings include its 0xff terminator, integers use
// native little-endian bytes. DefaultHasher is SipHash-1-3 with zero initial keys.
pub struct HashKey implements IClone {
pub:
	bytes []u8
}

pub fn string_key(value &string) HashKey {
	mut bytes := value.bytes()
	bytes << u8(255)
	return HashKey{ bytes: bytes }
}

pub fn integer_key(value u64) HashKey {
	mut bytes := []u8{cap: 8}
	for shift in 0 .. 8 { bytes << u8(value >> u64(shift * 8)) }
	return HashKey{ bytes: bytes }
}

struct SipState {
mut:
	v0 u64
	v1 u64
	v2 u64
	v3 u64
}

fn rotate(value u64, bits u32) u64 { return (value << bits) | (value >> (64 - bits)) }

fn (mut state SipState) round() {
	state.v0 += state.v1
	state.v1 = rotate(state.v1, 13)
	state.v1 ^= state.v0
	state.v0 = rotate(state.v0, 32)
	state.v2 += state.v3
	state.v3 = rotate(state.v3, 16)
	state.v3 ^= state.v2
	state.v0 += state.v3
	state.v3 = rotate(state.v3, 21)
	state.v3 ^= state.v0
	state.v2 += state.v1
	state.v1 = rotate(state.v1, 17)
	state.v1 ^= state.v2
	state.v2 = rotate(state.v2, 32)
}

fn (mut state SipState) block(value u64) {
	state.v3 ^= value
	state.round()
	state.v0 ^= value
}

pub fn hash_synthetic_node_id(parent_id u64, key &HashKey) u64 {
	mut state := SipState{ v0: 0x736f6d6570736575, v1: 0x646f72616e646f6d, v2: 0x6c7967656e657261, v3: 0x7465646279746573 }
	state.block(parent_id)
	mut offset := 0
	for offset + 8 <= key.bytes.len {
		mut value := u64(0)
		for index in 0 .. 8 { value |= u64(key.bytes[offset + index]) << u64(index * 8) }
		state.block(value)
		offset += 8
	}
	mut tail := u64((key.bytes.len + 8) & 255) << 56
	for index in 0 .. key.bytes.len - offset {
		tail |= u64(key.bytes[offset + index]) << u64(index * 8)
	}
	state.block(tail)
	state.v2 ^= 0xff
	state.round()
	state.round()
	state.round()
	return state.v0 ^ state.v1 ^ state.v2 ^ state.v3
}
