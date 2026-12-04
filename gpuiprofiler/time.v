// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import math.unsigned

// Rust Duration's u64 seconds plus fractional nanoseconds fit exactly in u128.
// Host monotonic instants are measured in nanoseconds from an arbitrary epoch.
pub struct Duration implements Copy {
pub:
	nanos unsigned.Uint128
}

pub struct Instant implements Copy {
pub:
	ticks unsigned.Uint128
}

pub fn duration_from_nanos(value u64) Duration {
	return Duration{ nanos: unsigned.uint128_from_64(value) }
}

pub fn duration_from_nanoseconds(value unsigned.Uint128) Duration {
	limit := unsigned.uint128_from_64(~u64(0)).mul_64(1000000000).add_64(999999999)
	assert value.cmp(limit) <= 0
	return Duration{ nanos: value }
}

pub fn duration_from_micros(value u64) Duration {
	return duration_from_nanoseconds(unsigned.uint128_from_64(value).mul_64(1000))
}

pub fn duration_from_millis(value u64) Duration {
	return duration_from_nanoseconds(unsigned.uint128_from_64(value).mul_64(1000000))
}

pub fn duration_from_secs(value u64) Duration {
	return duration_from_nanoseconds(unsigned.uint128_from_64(value).mul_64(1000000000))
}

pub fn instant_from_nanos(value u64) Instant {
	return Instant{ ticks: unsigned.uint128_from_64(value) }
}

pub fn (duration Duration) as_nanos() unsigned.Uint128 { return duration.nanos }

pub fn (duration Duration) as_nanos_u64_saturating() u64 {
	return if duration.nanos.hi > 0 { ~u64(0) } else { duration.nanos.lo }
}

pub fn (duration Duration) as_nanos_u64_wrapping() u64 { return duration.nanos.lo }

pub fn (duration Duration) is_zero() bool { return duration.nanos.is_zero() }

pub fn (left Duration) cmp(right Duration) int { return left.nanos.cmp(right.nanos) }

pub fn (left Duration) add(right Duration) Duration {
	return duration_from_nanoseconds(left.nanos.add(right.nanos))
}

pub fn (left Duration) saturating_sub(right Duration) Duration {
	return if left.cmp(right) < 0 {
		Duration{}
	} else {
		Duration{ nanos: left.nanos.sub(right.nanos) }
	}
}

pub fn (left Duration) < (right Duration) bool {
	return left.cmp(right) < 0
}

pub fn (left Duration) + (right Duration) Duration {
	return left.add(right)
}

pub fn (left Duration) - (right Duration) Duration {
	return left.saturating_sub(right)
}

pub fn (instant Instant) duration_since(earlier Instant) Duration {
	return if instant.ticks.cmp(earlier.ticks) < 0 {
		Duration{}
	} else {
		duration_from_nanoseconds(instant.ticks.sub(earlier.ticks))
	}
}

pub fn (instant Instant) saturating_duration_since(earlier Instant) Duration {
	return instant.duration_since(earlier)
}

pub fn (instant Instant) add(duration Duration) Instant {
	return Instant{ ticks: instant.ticks.add(duration.nanos) }
}

pub fn (left Instant) cmp(right Instant) int { return left.ticks.cmp(right.ticks) }

pub fn (left Instant) < (right Instant) bool {
	return left.cmp(right) < 0
}

pub fn (duration Duration) str() string {
	value := duration.nanos
	if value.is_zero() { return '0ns' }
	if value.cmp_64(1000) < 0 { return '${value.lo}ns' }
	divisor := if value.cmp_64(1000000) < 0 {
		u64(1000)
	} else if value.cmp_64(1000000000) < 0 {
		u64(1000000)
	} else {
		u64(1000000000)
	}
	suffix := if divisor == 1000 {
		'µs'
	} else if divisor == 1000000 {
		'ms'
	} else {
		's'
	}
	whole, remainder := value.quo_rem_64(divisor)
	if remainder == 0 { return '${whole}${suffix}' }
	digits := if divisor == 1000 {
		3
	} else if divisor == 1000000 {
		6
	} else {
		9
	}
	mut fraction := remainder.str()
	fraction = '0'.repeat(digits - fraction.len) + fraction
	fraction = fraction.trim_right('0')
	return '${whole}.${fraction}${suffix}'
}
