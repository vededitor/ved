// SPDX-License-Identifier: Apache-2.0
module macosdisplaylink

import math

// Convert the exact binary value to seconds and nanoseconds, rounding ties to
// even as Duration::try_from_secs_f64 does. Two product limbs avoid overflow
// and a second floating-point rounding before the nanosecond decision.
pub fn duration_from_seconds(value f64) ?Duration {
	bits := math.f64_bits(value)
	if (bits >> 63 != 0 && value != 0) || ((bits >> 52) & 0x7ff) == 0x7ff { return none }
	raw_exponent := int((bits >> 52) & 0x7ff)
	if raw_exponent == 0 { return Duration{} }
	exponent := raw_exponent - 1023
	if exponent >= 64 { return none }
	mantissa := (bits & u64(0x000fffffffffffff)) | (u64(1) << 52)
	shift := 52 - exponent
	if shift <= 0 { return Duration{seconds: mantissa << (-shift)} }
	mut seconds := if shift < 64 { mantissa >> shift } else { u64(0) }
	remainder := if shift < 64 { mantissa & ((u64(1) << shift) - 1) } else { mantissa }
	low_product := (remainder & u64(0xffffffff)) * u64(1000000000)
	high_product := (remainder >> 32) * u64(1000000000)
	low := low_product + (high_product << 32)
	high := (high_product >> 32) + if low < low_product { u64(1) } else { u64(0) }
	mut nanos := u64(0)
	mut round_bit := false
	mut sticky := false
	if shift < 64 {
		nanos = (low >> shift) | (high << (64 - shift))
		round_bit = ((low >> (shift - 1)) & 1) != 0
		sticky = (low & ((u64(1) << (shift - 1)) - 1)) != 0
	} else if shift == 64 {
		nanos = high
		round_bit = (low >> 63) != 0
		sticky = (low & u64(0x7fffffffffffffff)) != 0
	} else if shift < 128 {
		nanos = high >> (shift - 64)
		round_bit = ((high >> (shift - 65)) & 1) != 0
		sticky = low != 0 || (high & ((u64(1) << (shift - 65)) - 1)) != 0
	}
	if round_bit && (sticky || nanos & 1 != 0) { nanos++ }
	if nanos == 1000000000 {
		if seconds == u64(0xffffffffffffffff) { return none }
		seconds++; nanos = 0
	}
	return Duration{seconds: seconds, nanoseconds: u32(nanos)}
}
pub fn checked_sub_instant(received_at i64, elapsed Duration) ?i64 {
	if elapsed.seconds > (u64(0xffffffffffffffff) - u64(elapsed.nanoseconds)) / 1000000000 { return none }
	nanoseconds := elapsed.seconds * 1000000000 + u64(elapsed.nanoseconds)
	available := u64(received_at) - u64(0x8000000000000000)
	if nanoseconds > available { return none }
	return i64(u64(received_at) - nanoseconds)
}
pub fn frame_request_instant(timestamp ?&CVTimeStamp, current_host_time u64, host_clock_frequency f64, received_at i64) i64 {
	stamp := timestamp or { return received_at }
	if stamp.version != 0 || stamp.flags & timestamp_host_time_valid == 0 { return received_at }
	if !math.is_finite(host_clock_frequency) || host_clock_frequency <= 0 { return received_at }
	if current_host_time < stamp.host_time { return received_at }
	elapsed := duration_from_seconds(f64(current_host_time - stamp.host_time) / host_clock_frequency) or { return received_at }
	return checked_sub_instant(received_at, elapsed) or { received_at }
}
