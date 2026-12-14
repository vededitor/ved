// SPDX-License-Identifier: Apache-2.0
// Reused rustc-hash 2.1.3 sibling implementation from gpuiplatform/hashes.v.
module highlightcache

import math.bits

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
