module gpuiqueue

$if !windows {
	#flag -lpthread
}

#include "@VMODROOT/modules/gpui/gpuiqueue/native_sync.h"

struct C.gpui_queue_native {}

fn C.gpq_native_count() u64
fn C.gpq_new() &C.gpui_queue_native
fn C.gpq_free(&C.gpui_queue_native)
fn C.gpq_lock(&C.gpui_queue_native)
fn C.gpq_try_lock(&C.gpui_queue_native) int
fn C.gpq_unlock(&C.gpui_queue_native)
fn C.gpq_waiters(&C.gpui_queue_native) uint
fn C.gpq_wait(&C.gpui_queue_native)
fn C.gpq_notify_one(&C.gpui_queue_native)
fn C.gpq_notify_all(&C.gpui_queue_native)
fn C.gpq_spin_hint()
fn C.gpq_receivers(&C.gpui_queue_native) uint
fn C.gpq_senders(&C.gpui_queue_native, int) uint
fn C.gpq_drop_sender(&C.gpui_queue_native) uint
fn C.gpq_add_receiver(&C.gpui_queue_native)
fn C.gpq_drop_receiver(&C.gpui_queue_native)

// This concrete native owner is shared through the queue state's Arc. It is
// destroyed only after all endpoints and temporary queue locks are gone.
struct NativeQueue implements Owned, Drop {
	ptr &C.gpui_queue_native
}

@[markused]
fn (mut native NativeQueue) drop() { C.gpq_free(native.ptr) }

// Native mutexes do not poison in V: panic aborts instead of unwinding. Thus
// obtaining the native lock has the same effect as Rust's recovered guard.
struct NativeLock implements Owned, Drop {
	ptr &C.gpui_queue_native
mut:
	held bool = true
}

@[markused]
fn (mut native_lock NativeLock) drop() {
	if native_lock.held {
		native_lock.held = false
		C.gpq_unlock(native_lock.ptr)
	}
}

fn acquire_lock(native &NativeQueue, spin bool) NativeLock {
	if spin {
		for C.gpq_try_lock(native.ptr) == 0 { C.gpq_spin_hint() }
	} else {
		C.gpq_lock(native.ptr)
	}
	return NativeLock{ ptr: native.ptr }
}

// The scheduler's Priority is a Copy enum with the upstream 60:30:10 weights.
pub enum Priority {
	realtime_audio
	high
	medium
	low
}

pub fn (priority Priority) weight() u32 {
	return match priority {
		.high { 60 }
		.medium { 30 }
		.low { 10 }
		.realtime_audio { 0 }
	}
}

// rand::SmallRng uses xoshiro256++ on 64-bit and xoshiro128++ on 32-bit
// targets. Both streams are initialized with the upstream SplitMix64 expansion.
struct SmallRng implements Owned {
mut:
	s0    u64
	s1    u64
	s2    u64
	s3    u64
	r0    u32
	r1    u32
	r2    u32
	r3    u32
	use32 bool
}

fn splitmix64(seed u64) u64 {
	mut z := seed
	z = (z ^ (z >> 30)) * u64(0xbf58476d1ce4e5b9)
	z = (z ^ (z >> 27)) * u64(0x94d049bb133111eb)
	return z ^ (z >> 31)
}

fn small_rng(seed u64) SmallRng { return small_rng_for_arch(seed, sizeof(voidptr) == 4) }

fn small_rng_for_arch(seed u64, use32 bool) SmallRng {
	mut value := seed
	value += u64(0x9e3779b97f4a7c15)
	a := splitmix64(value)
	value += u64(0x9e3779b97f4a7c15)
	b := splitmix64(value)
	value += u64(0x9e3779b97f4a7c15)
	c := splitmix64(value)
	value += u64(0x9e3779b97f4a7c15)
	d := splitmix64(value)
	return SmallRng{ s0: a, s1: b, s2: c, s3: d, r0: u32(a), r1: u32(a >> 32), r2: u32(b), r3: u32(b >> 32), use32: use32 }
}

fn rotate_left(value u64, count u32) u64 { return (value << count) | (value >> (64 - count)) }

fn (mut rng SmallRng) next_u64() u64 {
	if rng.use32 {
		low := rng.next_u32()
		high := rng.next_u32()
		return u64(low) | (u64(high) << 32)
	}
	result := rotate_left(rng.s0 + rng.s3, 23) + rng.s0
	t := rng.s1 << 17
	rng.s2 ^= rng.s0
	rng.s3 ^= rng.s1
	rng.s1 ^= rng.s2
	rng.s0 ^= rng.s3
	rng.s2 ^= t
	rng.s3 = rotate_left(rng.s3, 45)
	return result
}

fn (mut rng SmallRng) random_ratio(numerator u32, denominator u32) bool {
	assert denominator > 0 && numerator <= denominator
	if numerator == denominator { return true }
	threshold := u64((f64(numerator) / f64(denominator)) * 18446744073709551616.0)
	return rng.next_u64() < threshold
}

fn rotate_left32(value u32, count u32) u32 { return (value << count) | (value >> (32 - count)) }

fn (mut rng SmallRng) next_u32() u32 {
	result := rotate_left32(rng.r0 + rng.r3, 7) + rng.r0
	t := rng.r1 << 9
	rng.r2 ^= rng.r0
	rng.r3 ^= rng.r1
	rng.r1 ^= rng.r2
	rng.r0 ^= rng.r3
	rng.r2 ^= t
	rng.r3 = rotate_left32(rng.r3, 11)
	return result
}
