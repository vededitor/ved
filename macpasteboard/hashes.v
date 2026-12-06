// SPDX-License-Identifier: Apache-2.0
module macpasteboard

import math.bits

// Supplemental contract: gpui::asset_cache::hash uses rustc-hash 2.1.3.
// This is the 64-bit little-endian FxBuildHasher Hash<Vec<u8>> representation.
pub fn image_bytes_hash(bytes &[]u8) u64 {
	k := u64(0xf1357aea2e62a9c5)
	hash := ((u64(bytes.len) * k) + fx_hash_bytes(bytes)) * k
	return bits.rotate_left_64(hash, 26)
}

fn read_little(bytes &[]u8, offset int, count int) u64 {
	mut value := u64(0)
	for i in 0 .. count { value |= u64(bytes[offset + i]) << (i * 8) }
	return value
}

fn multiply_mix(x u64, y u64) u64 {
	high, low := bits.mul_64(x, y)
	return low ^ high
}

fn fx_hash_bytes(bytes &[]u8) u64 {
	length := bytes.len
	mut s0 := u64(0x243f6a8885a308d3)
	mut s1 := u64(0x13198a2e03707344)
	if length <= 16 {
		if length >= 8 {
			s0 ^= read_little(bytes, 0, 8)
			s1 ^= read_little(bytes, length - 8, 8)
		} else if length >= 4 {
			s0 ^= read_little(bytes, 0, 4)
			s1 ^= read_little(bytes, length - 4, 4)
		} else if length > 0 {
			s0 ^= u64(bytes[0])
			s1 ^= (u64(bytes[length - 1]) << 8) | u64(bytes[length / 2])
		}
	} else {
		mut offset := 0
		for offset + 16 <= length - 1 {
			x := read_little(bytes, offset, 8)
			y := read_little(bytes, offset + 8, 8)
			next := multiply_mix(s0 ^ x, u64(0xa4093822299f31d0) ^ y)
			s0 = s1
			s1 = next
			offset += 16
		}
		s0 ^= read_little(bytes, length - 16, 8)
		s1 ^= read_little(bytes, length - 8, 8)
	}
	return multiply_mix(s0, s1) ^ u64(length)
}

fn sea_diffuse(value u64) u64 {
	mut x := value * u64(0x6eed0e9da4d94a4f)
	x ^= (x >> 32) >> (x >> 60)
	return x * u64(0x6eed0e9da4d94a4f)
}

// Rust Hash<str> writes UTF-8 followed by 0xff to prevent prefix collisions.
pub fn clipboard_text_hash(text &string) u64 {
	mut data := text.bytes()
	data << u8(0xff)
	mut state := [u64(0x16f11fe89b0d677c), u64(0xb480a793d8e6c86c), u64(0x6fe2e5aaf078ebc9),
		u64(0x14f994a4c5259381)]!
	mut offset := 0
	for offset + 8 <= data.len {
		next := sea_diffuse(state[0] ^ read_little(&data, offset, 8))
		state = [state[1], state[2], state[3], next]!
		offset += 8
	}
	if offset < data.len {
		state[0] = sea_diffuse(state[0] ^ read_little(&data, offset, data.len - offset))
	}
	return sea_diffuse(state[0] ^ state[1] ^ state[2] ^ state[3] ^ u64(data.len))
}
