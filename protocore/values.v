// SPDX-License-Identifier: GPL-3.0-or-later
module protocore

pub fn timestamp_to_system_time(value Timestamp, adapter &SystemTimeAdapter) SystemTime {
	carry := u64(value.nanos / 1000000000)
	if value.seconds > ~u64(0) - carry { panic('overflow when creating duration') }
	return adapter.checked_add_epoch(value.seconds + carry, value.nanos % 1000000000) or { panic('overflow when adding duration to system time') }
}

pub fn system_time_to_timestamp(value SystemTime) Timestamp {
	if value.before_epoch { return Timestamp{} }
	return Timestamp{ seconds: value.seconds, nanos: value.nanos }
}

pub fn nonce_from_u128(value Uint128) Nonce {
	return Nonce{ upper_half: value.high, lower_half: value.low }
}

pub fn nonce_to_u128(value Nonce) Uint128 {
	return Uint128{ high: value.upper_half, low: value.lower_half }
}

// Imported typed_envelope helpers needed by the generated message bindings.
pub fn peer_id_from_u64(value u64) PeerId {
	return PeerId{ owner_id: u32(value >> 32), id: u32(value) }
}

pub fn (value PeerId) as_u64() u64 { return (u64(value.owner_id) << 32) | u64(value.id) }

pub fn (value PeerId) compare(other PeerId) int {
	if value.owner_id < other.owner_id { return -1 }
	if value.owner_id > other.owner_id { return 1 }
	if value.id < other.id { return -1 }
	if value.id > other.id { return 1 }
	return 0
}

pub fn (value PeerId) str() string { return '${value.owner_id}/${value.id}' }
