// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

import math

// Convert the binary value itself, without first rounding value * 1e9 as a
// floating-point number. Rust Duration::from_secs_f64 rounds the exact scaled
// binary significand to the nearest integer nanosecond, with ties to even.
// The two limbs below hold the at-most-83-bit product of a 53-bit significand
// and 1,000,000,000. No pointer reinterpretation or ownership bypass is needed.
pub fn duration_from_seconds_f64(seconds f64) Duration {
	if seconds < 0.0 { panic('cannot convert float seconds to Duration: value is negative') }
	bits := math.f64_bits(seconds)
	exponent := int((bits >> 52) & 0x7ff) - 1023
	if exponent < -31 { return Duration{} }
	if exponent >= 64 {
		panic('cannot convert float seconds to Duration: value is either too big or NaN')
	}
	mantissa := (bits & ((u64(1) << 52) - 1)) | (u64(1) << 52)
	if exponent >= 52 {
		return Duration{ seconds: mantissa << u32(exponent - 52) }
	}
	shift := 52 - exponent
	mut whole_seconds := u64(0)
	mut fractional_mantissa := mantissa
	if exponent >= 0 {
		whole_seconds = mantissa >> u32(shift)
		fractional_mantissa = mantissa & ((u64(1) << u32(shift)) - 1)
	}
	high, low := duration_scaled_mantissa(fractional_mantissa)
	mut nanos := u64(0)
	mut greater_than_half := false
	mut exactly_half := false
	if shift < 64 {
		nanos = (high << u32(64 - shift)) | (low >> u32(shift))
		remainder := low & ((u64(1) << u32(shift)) - 1)
		half := u64(1) << u32(shift - 1)
		greater_than_half = remainder > half
		exactly_half = remainder == half
	} else if shift == 64 {
		nanos = high
		half := u64(1) << 63
		greater_than_half = low > half
		exactly_half = low == half
	} else {
		high_shift := shift - 64
		nanos = high >> u32(high_shift)
		remainder_high := high & ((u64(1) << u32(high_shift)) - 1)
		half_high := u64(1) << u32(high_shift - 1)
		greater_than_half = remainder_high > half_high || (remainder_high == half_high && low != 0)
		exactly_half = remainder_high == half_high && low == 0
	}
	if greater_than_half || (exactly_half && (nanos & 1) != 0) { nanos++ }
	if nanos == 1000000000 {
		whole_seconds++
		nanos = 0
	}
	return Duration{ seconds: whole_seconds, nanoseconds: u32(nanos) }
}

fn duration_scaled_mantissa(mantissa u64) (u64, u64) {
	low_product := (mantissa & 0xffffffff) * u64(1000000000)
	high_product := (mantissa >> 32) * u64(1000000000)
	addend := (high_product & 0xffffffff) << 32
	// Spell out the carry so even the intermediate arithmetic stays in range.
	maximum := ~u64(0)
	if low_product > maximum - addend {
		low := low_product - (maximum - addend) - 1
		return (high_product >> 32) + 1, low
	}
	return high_product >> 32, low_product + addend
}
