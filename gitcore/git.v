// SPDX-License-Identifier: GPL-3.0-or-later
// crates/git/src/git.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gitcore

import encoding.binary

pub const short_sha_length = 7
pub const sha1_byte_length = 20
pub const sha256_byte_length = 32
pub const sha1_hex_length = 40
pub const sha256_hex_length = 64
const hex_digits = '0123456789abcdef'

// Trim. Then replace ` `  with `-`.
pub fn normalize_branch_name(query &string) string {
	return query.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000').replace(' ', '-')
}

pub enum OidFormat { sha1 sha256 }
pub fn (format OidFormat) byte_len() int { return if format == .sha1 { sha1_byte_length } else { sha256_byte_length } }
pub fn (format OidFormat) hex_len() int { return format.byte_len() * 2 }

// Rust Oid is Copy: its fixed array and format contain no owned allocations.
pub struct Oid implements Copy {
	bytes [32]u8
pub:
	format OidFormat
}

pub fn oid_from_bytes(bytes &[]u8) !Oid {
	format := match bytes.len {
		sha1_byte_length { OidFormat.sha1 }
		sha256_byte_length { OidFormat.sha256 }
		else { return error('invalid git oid byte length: expected 20 for SHA-1 or 32 for SHA-256, got ${bytes.len}') }
	}
	mut storage := [32]u8{}
	for i, byte in bytes { storage[i] = byte }
	return Oid{bytes: storage, format: format}
}

// The current compiler accepts escaped references to local fixed-array ranges.
// Return an independently owned snapshot so no local backing storage can escape.
pub fn (oid &Oid) as_bytes() []u8 {
	return oid.bytes[..oid.format.byte_len()].clone()
}

pub fn (oid &Oid) is_zero() bool {
	for i in 0 .. oid.format.byte_len() { if oid.bytes[i] != 0 { return false } }
	return true
}

// Returns this [`Oid`] as a short SHA.
pub fn (oid &Oid) display_short() string { return oid.hex_string(short_sha_length) }

pub fn (oid &Oid) hex_string(length int) string {
	assert length >= 0 && length <= oid.format.hex_len()
	mut result := []u8{cap: length}
	for i in 0 .. length { result << oid.hex_digit(i) }
	return result.bytestr()
}

pub fn (oid &Oid) write_hex() string { return oid.hex_string(oid.format.hex_len()) }

pub fn (oid &Oid) hex_digit(index int) u8 {
	assert index >= 0 && index < oid.format.hex_len()
	byte := oid.bytes[index / 2]
	nibble := if index & 1 == 0 { byte >> 4 } else { byte & 0x0f }
	return hex_digits[int(nibble)]
}

pub fn oid_try_from(value &string) !Oid { return oid_from_str(value) }

pub fn oid_from_str(value &string) !Oid {
	format := if value.len >= 1 && value.len <= sha1_hex_length {
		OidFormat.sha1
	} else if value.len == sha256_hex_length {
		OidFormat.sha256
	} else {
		return error('invalid git oid hex length: expected 1..=40 for SHA-1 or 64 for SHA-256, got ${value.len}')
	}
	mut bytes := [32]u8{}
	for index, byte in value.bytes() {
		digit := decode_hex_digit(byte) or { return error('invalid hex digit at byte ${index} for git oid') }
		if index % 2 == 0 { bytes[index / 2] = digit << 4 } else { bytes[index / 2] |= digit }
	}
	return Oid{bytes: bytes, format: format}
}

pub fn decode_hex_digit(byte u8) ?u8 {
	return match byte {
		`0` ... `9` { byte - `0` }
		`a` ... `f` { byte - `a` + 10 }
		`A` ... `F` { byte - `A` + 10 }
		else { none }
	}
}

pub fn (oid &Oid) str() string { return oid.write_hex() }
pub fn (oid &Oid) debug_string() string { return oid.str() }
pub fn (oid &Oid) serialize() string { return '"' + oid.write_hex() + '"' }

// The source's serde wrapper accepts a JSON string. Decoding the JSON token is
// a sibling serializer concern; this API accepts that decoded borrowed text.
pub fn deserialize(decoded &string) !Oid { return oid_from_str(decoded) }

pub fn (oid &Oid) to_u32() u32 {
	$if little_endian { return binary.little_endian_u32(oid.bytes[..4]) }
	$else { return binary.big_endian_u32(oid.bytes[..4]) }
}

pub fn (oid &Oid) to_usize() uint {
	$if little_endian { return uint(binary.little_endian_u64(oid.bytes[..8])) }
	$else { return uint(binary.big_endian_u64(oid.bytes[..8])) }
}

pub enum RunHook { pre_commit }
pub fn (hook RunHook) as_str() string { return 'pre-commit' }
pub fn (hook RunHook) to_proto() int { return int(hook) }
pub fn run_hook_from_proto(value int) ?RunHook {
	if value == 0 { return .pre_commit }
	return none
}
