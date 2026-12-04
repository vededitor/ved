// SPDX-License-Identifier: Apache-2.0
module gpuianimation

import math
import math.unsigned

// Exact nanoseconds retain Rust Duration's integer phase calculations.
pub struct Duration implements Copy {
pub:
	nanos unsigned.Uint128
}

pub struct Instant implements Copy {
pub:
	nanos unsigned.Uint128
}

pub fn duration_ns(value u64) Duration {
	return Duration{ nanos: unsigned.uint128_from_64(value) }
}

pub fn instant_ns(value u64) Instant {
	return Instant{ nanos: unsigned.uint128_from_64(value) }
}

fn (duration Duration) is_zero() bool {
	return duration.nanos.is_zero()
}

fn (duration Duration) seconds_f32() f32 {
	seconds, nanos := duration.nanos.quo_rem_64(1_000_000_000)
	assert seconds.hi == 0
	return f32(seconds.lo) + f32(nanos) / f32(1_000_000_000)
}

fn (now Instant) since(earlier Instant) Duration {
	assert now.nanos.cmp(earlier.nanos) >= 0
	return Duration{ nanos: now.nanos.sub(earlier.nanos) }
}

fn (now Instant) add(duration Duration) Instant {
	return Instant{ nanos: now.nanos.add(duration.nanos) }
}

fn finite(value f32) bool {
	return !math.is_nan(f64(value)) && !math.is_inf(f64(value), 0)
}

fn seconds_duration(value f32) Duration {
	assert finite(value) && value >= 0
	seconds := math.floor(f64(value))
	assert seconds < 18446744073709551616.0
	fraction := (f64(value) - seconds) * 1_000_000_000.0
	base := math.floor(fraction)
	mut nanos := u64(base)
	remainder := fraction - base
	if remainder > 0.5 || (remainder == 0.5 && nanos % 2 != 0) {
		nanos++
	}
	return Duration{ nanos: unsigned.uint128_from_64(u64(seconds)).mul_64(1_000_000_000).add_64(nanos) }
}

fn ceiling_div(numerator unsigned.Uint128, denominator u64) unsigned.Uint128 {
	quotient, remainder := numerator.quo_rem_64(denominator)
	return if remainder == 0 { quotient } else { quotient.add_64(1) }
}

fn (duration &Duration) copy_value() Duration {
	return Duration{ nanos: unsigned.uint128_new(duration.nanos.lo, duration.nanos.hi) }
}
