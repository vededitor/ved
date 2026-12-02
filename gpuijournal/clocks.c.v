// SPDX-License-Identifier: Apache-2.0
module gpuijournal

$if linux || android {
	#include <time.h>
	struct C.timespec {
		tv_sec  i64
		tv_nsec i64
	}
	fn C.clock_gettime(int, &C.timespec) int
}
$if macos {
	#include <mach/mach_time.h>
	struct C.mach_timebase_info_data_t {
		numer u32
		denom u32
	}
	fn C.mach_absolute_time() u64
	fn C.mach_continuous_time() u64
	fn C.mach_timebase_info(&C.mach_timebase_info_data_t) int
}
$if windows {
	#include <windows.h>
	fn C.QueryUnbiasedInterruptTime(&u64) int
	fn C.QueryInterruptTime(&u64)
}

fn native_clock(_ u64, kind ClockKind) ClockReading {
	$if linux || android {
		mut reading := C.timespec{}
		id := if kind == .monotonic { C.CLOCK_MONOTONIC } else { C.CLOCK_BOOTTIME }
		success := C.clock_gettime(id, &reading) == 0
		return ClockReading{ success: success, seconds: reading.tv_sec, nanoseconds: reading.tv_nsec }
	}
	return ClockReading{}
}

// journal.rs:L891
fn native_mach_absolute(_ u64) u64 {
	$if macos {
		return C.mach_absolute_time()
	}
	return 0
}

// journal.rs:L892
fn native_mach_continuous(_ u64) u64 {
	$if macos {
		return C.mach_continuous_time()
	}
	return 0
}

// journal.rs:L893
fn native_mach_timebase(_ u64) Timebase {
	$if macos {
		mut info := C.mach_timebase_info_data_t{}
		result := C.mach_timebase_info(&info)
		return Timebase{ success: result == 0 && info.denom != 0, numerator: info.numer, denominator: info.denom }
	}
	return Timebase{}
}

fn native_unbiased_interrupt(_ u64) Timestamp {
	$if windows {
		mut awake := u64(0)
		if C.QueryUnbiasedInterruptTime(&awake) == 0 { return Timestamp{} }
		return some_timestamp(awake)
	}
	return Timestamp{}
}

fn native_interrupt(_ u64) u64 {
	$if windows {
		mut total := u64(0)
		C.QueryInterruptTime(&total)
		return total
	}
	return 0
}
