// SPDX-License-Identifier: Apache-2.0
module gpuicoreutil

import math
import sync.arc

fn increment(x int) int { return x + 1 }
fn unexpected(_ int) int { panic('unselected branch') }

fn test_fluent_builder() {
	assert fluent_map[int, string](42, fn (x int) string { return x.str() }) == '42'
	assert when(2, true, increment) == 3
	assert when(2, false, unexpected) == 2
	assert when_else(2, true, increment, unexpected) == 3
	assert when_else(2, false, unexpected, increment) == 3
	present := ?string('abc')
	absent := ?string(none)
	add_len := fn (x int, s string) int { return x + s.len }
	assert when_some[int, string](2, present, add_len) == 5
	assert when_some[int, string](2, absent, add_len) == 2
	assert when_none[int, string](2, present, unexpected) == 2
	assert when_none[int, string](2, absent, increment) == 3
}

struct Clock {
mut:
	now i64
}

struct Deadline {
	clock &Clock
	at i64
}

fn (clock &Clock) timer(duration i64) Deadline {
	return Deadline{clock, clock.now + duration}
}

fn (timer Deadline) poll() bool {
	return timer.clock.now >= timer.at
}

struct Job {
	ready_at Deadline
}

fn (job Job) poll() ?int {
	if job.ready_at.poll() { return 0 }
	return none
}

fn test_timeout() {
	mut clock := &Clock{now: 10}
	mut ready := with_timeout[Job, Deadline, Clock](Job{clock.timer(0)}, 1, clock)
	assert ready.poll[int]()!.output? == 0
	mut tied := with_timeout[Job, Deadline, Clock](Job{clock.timer(1)}, 1, clock)
	mut slow := with_timeout[Job, Deadline, Clock](Job{clock.timer(6000)}, 1, clock)
	mut delayed := with_timeout[Job, Deadline, Clock](Job{clock.timer(6000)}, 1, clock)
	assert slow.poll[int]()!.output == none
	clock.now++
	assert tied.poll[int]()!.output? == 0
	assert_timeout(mut slow)
	clock.now++
	assert_timeout(mut delayed)
}

fn assert_timeout(mut task WithTimeout[Job, Deadline]) {
	task.poll[int]() or {
		assert err is Timeout
		assert err.msg() == 'Timed out before future resolved'
		return
	}
	assert false
}

fn test_atomic() {
	counter := arc.new_atomic(u64(0))
	assert atomic_incr_if_not_zero(&counter) == 0
	assert counter.load() == 0
	counter.store(u64(1) << 33)
	assert atomic_incr_if_not_zero(&counter) == (u64(1) << 33) + 1
	assert counter.load() == (u64(1) << 33) + 1
}

fn test_rounding() {
	for sign in [f64(1), -1.0] {
		for i, input in [0.0, 0.5, 1.5, 2.5, 1.4999, 1.5001, 2.5001, 3.0] {
			expected := [0.0, 0.0, 1.0, 2.0, 1.0, 2.0, 3.0, 3.0][i] * sign
			assert math.f64_bits(round_half_toward_zero_f64(input * sign)) == math.f64_bits(expected)
			assert math.f32_bits(round_half_toward_zero(f32(input * sign))) == math.f32_bits(f32(expected))
		}
	}
}

fn test_device_pixels() {
	assert round_to_device_pixel(1, 1.5) == 1
	assert round_to_device_pixel(0.3, 2) == 1
	assert round_to_device_pixel(1.4, 1) == 1
	assert round_to_device_pixel(1.6, 1) == 2
	assert round_stroke_to_device_pixel(0, 1) == 0
	assert round_stroke_to_device_pixel(-2, 1) == 1
	assert round_stroke_to_device_pixel(0.4, 1) == 1
	assert round_stroke_to_device_pixel(0.5, 1) == 1
	assert round_stroke_to_device_pixel(1, 1.5) == 1
	assert round_stroke_to_device_pixel(1.6, 1) == 2
	assert floor_to_device_pixel(0.3, 2) == 0
	assert ceil_to_device_pixel(0.3, 2) == 1
	assert floor_to_device_pixel(2.1, 1) == 2
	assert ceil_to_device_pixel(2.1, 1) == 3
	assert floor_to_device_pixel(-0.3, 2) == -1
	assert ceil_to_device_pixel(-0.3, 2) == 0
	assert round_to_device_pixel(2, 2) == 4
	assert floor_to_device_pixel(2, 2) == 4
	assert ceil_to_device_pixel(2, 2) == 4
}
