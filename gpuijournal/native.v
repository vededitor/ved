// SPDX-License-Identifier: Apache-2.0
module gpuijournal

import sync.arc
import time
import math.bits

pub enum ClockPlatform {
	linux_android
	macos
	windows
	unsupported
}

pub enum ClockKind {
	monotonic
	boottime
}

pub struct ClockReading implements Copy {
pub:
	success     bool
	seconds     i64
	nanoseconds i64
}

pub struct Timebase implements Copy {
pub:
	success     bool
	numerator   u32
	denominator u32
}

// Only operating-system and App services are adapters. Clock subtraction,
// conversion, failure checks, suspend detection and wake-refresh iteration
// remain executable V logic. Unsupported native services fail explicitly.
pub struct NativeApi {
pub:
	platform             ClockPlatform                    = current_platform()
	now                  fn (u64) u64                     = default_now
	clock                fn (u64, ClockKind) ClockReading = native_clock
	mach_absolute        fn (u64) u64                     = native_mach_absolute
	mach_continuous      fn (u64) u64                     = native_mach_continuous
	mach_timebase        fn (u64) Timebase                = native_mach_timebase
	unbiased_interrupt   fn (u64) Timestamp               = native_unbiased_interrupt
	interrupt            fn (u64) u64                     = native_interrupt
	has_suspend_override bool
	suspended_override   fn (u64) Timestamp = unavailable_time
	observe_sleep        fn (u64) !u64      = missing_subscription
	observe_wake         fn (u64) !u64      = missing_subscription
	release_subscription fn (u64, u64)      = ignore_subscription
	spawn_update         fn (u64) !u64      = missing_update
	windows              fn (u64) ![]u64    = missing_windows
	refresh_visibility   fn (u64, u64) !    = missing_visibility
	log_error            fn (u64, &string)  = ignore_error
	release              fn (u64)           = ignore_host
}

struct TimebaseCache {
mut:
	initialized bool
	value       Timebase
}

struct NativeCore implements Owned, Drop {
	id       u64
	api      NativeApi
	timebase shared TimebaseCache
}

pub struct NativeHost implements Owned, IClone, Drop {
	core arc.Arc[NativeCore]
}

pub fn new_native_host(id u64, api NativeApi) NativeHost {
	shared cache := TimebaseCache{}
	return NativeHost{ core: arc.new(NativeCore{ id: id, api: api, timebase: cache }) }
}

pub fn (host &NativeHost) clone() NativeHost { return NativeHost{ core: host.core.clone() } }

@[markused]
fn (mut core NativeCore) drop() {
	core.api.release(core.id)
	mut allocation := voidptr(0)
	lock core.timebase {
		allocation = voidptr(&core.timebase)
	}
	// The last Arc owns this cache exclusively; no callback can still hold it.
	unsafe { C.zed_journal_release_timebase(allocation) }
}

pub fn (host &NativeHost) now() u64 {
	core := host.core.get()
	return core.api.now(core.id)
}

pub fn (host &NativeHost) suspended_time() Timestamp {
	core := host.core.get()
	if core.api.has_suspend_override { return core.api.suspended_override(core.id) }
	if duration := system_suspended_time(host) { return some_timestamp(duration) }
	return Timestamp{}
}

// BEGIN journal adapted comments
// journal translated L862
// Total time the system has spent suspended since boot, or `None` where no
// journal translated L863
// clock provides it: the difference between a clock that counts suspended
// journal translated L864
// time and one that doesn't. The suspend-excluding clock is read first so
// journal translated L865
// read latency can't make the difference negative. Every read is served from
// journal translated L866
// memory the kernel maps into the process, without a syscall.
// journal translated L869
// CLOCK_BOOTTIME is CLOCK_MONOTONIC plus time spent suspended:
// journal translated L870
// https://man7.org/linux/man-pages/man2/clock_gettime.2.html
// journal translated L880
// Declared here because libc deprecates its mach bindings, and these
// journal translated L881
// three functions don't justify a `mach2` dependency. `<mach/mach_time.h>`
// journal translated L882
// documents `mach_continuous_time` as "like mach_absolute_time, but
// journal translated L883
// advances during sleep", so both count the same ticks:
// journal translated L884
// https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/mach/mach_time.h
// journal translated L899
// SAFETY: `info` is a valid, writable mach_timebase_info.
// journal translated L903
// SAFETY: neither function has preconditions.
// journal translated L905
// SAFETY: as above.
// journal translated L933
// SAFETY: `awake` is a valid, writable u64.
// journal translated L937
// SAFETY: no preconditions.
// journal translated L939
// Both count 100 ns units; unbiased interrupt time excludes sleep and
// journal translated L940
// hibernation:
// journal translated L941
// https://learn.microsoft.com/en-us/windows/win32/sysinfo/interrupt-time
// END journal adapted comments
// journal.rs:L868, L877, L928, L953
pub fn system_suspended_time(host &NativeHost) ?u64 {
	core := host.core.get()
	match core.api.platform {
		.linux_android {
			// Read the sleep-excluding clock first to keep read latency nonnegative.
			awake := read_clock(host, .monotonic)?
			total := read_clock(host, .boottime)?
			return elapsed(total, awake)
		}
		.macos {
			mut ratio := Timebase{}
			lock core.timebase {
				if !core.timebase.initialized {
					core.timebase.value = core.api.mach_timebase(core.id)
					core.timebase.initialized = true
				}
				ratio = core.timebase.value
			}
			if !ratio.success || ratio.denominator == 0 { return none }
			awake := core.api.mach_absolute(core.id)
			total := core.api.mach_continuous(core.id)
			// Full-width multiplication and division preserve Rust's u128 conversion.
			hi, lo := bits.mul_64(elapsed(total, awake), u64(ratio.numerator))
			if hi >= u64(ratio.denominator) { return none }
			nanos, _ := bits.div_64(hi, lo, u64(ratio.denominator))
			return nanos
		}
		.windows {
			awake := core.api.unbiased_interrupt(core.id)
			if !awake.present { return none }
			ticks := elapsed(core.api.interrupt(core.id), awake.nanos)
			if ticks > ~u64(0) / 100 { return ~u64(0) }
			return ticks * 100
		}
		.unsupported { return none }
	}
}

// BEGIN journal adapted comments
// journal translated L917
// SAFETY: `time` is a valid, writable timespec.
// END journal adapted comments
// journal.rs:L912
pub fn read_clock(host &NativeHost, clock ClockKind) ?u64 {
	core := host.core.get()
	reading := core.api.clock(core.id, clock)
	if !reading.success || reading.seconds < 0 || reading.nanoseconds < 0 || u64(reading.nanoseconds) > u64(~u32(0)) {
		return none
	}
	seconds := u64(reading.seconds)
	nanos := u64(reading.nanoseconds)
	if seconds > (~u64(0) - nanos) / 1_000_000_000 { return none }
	return seconds * 1_000_000_000 + nanos
}

fn current_platform() ClockPlatform {
	$if linux || android {
		return .linux_android
	}
	$if macos {
		return .macos
	}
	$if windows {
		return .windows
	}
	return .unsupported
}

fn default_now(_ u64) u64 { return u64(time.sys_mono_now()) }

fn unavailable_time(_ u64) Timestamp { return Timestamp{} }

fn ignore_subscription(_ u64, _ u64) {}

fn ignore_error(_ u64, _ &string) {}

fn ignore_host(_ u64) {}

fn missing_subscription(_ u64) !u64 { return error('missing App power subscription adapter') }

fn missing_update(_ u64) !u64 { return error('missing App::spawn foreground update adapter') }

fn missing_windows(_ u64) ![]u64 { return error('missing App::windows adapter') }

fn missing_visibility(_ u64, _ u64) ! { return error('missing Window::refresh_visibility adapter') }
