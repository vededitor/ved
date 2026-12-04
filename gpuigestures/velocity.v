// SPDX-License-Identifier: Apache-2.0
// Copyright Zed contributors. Modified V translation.
module gpuigestures

import math

// How far back the release-velocity estimate looks. Samples older than this
// reflect an earlier part of the gesture, not the speed at release.
pub const velocity_window = i64(100_000_000)
// A pause between samples longer than this means the finger stopped:
// anything before the pause describes an earlier motion, not the release
// (Flutter's `kAssumePointerMoveStoppedMilliseconds`). Touch hardware
// reports movement every 8–16ms while the finger is in motion.
pub const velocity_assume_stopped_gap = i64(40_000_000)
pub const velocity_max_samples = 20

struct VelocitySample {
	time     i64
	position Point
}

// Owns its sample queue. Read operations borrow; push mutably borrows. Replacing
// a gesture state destroys its old queue under V's -ownership mode.
// Estimates the velocity a touch had at its newest sample.
pub struct VelocityTracker {
mut:
	samples []VelocitySample
}

pub fn (mut tracker VelocityTracker) push(at i64, position Point) {
	tracker.samples << VelocitySample{ time: at, position: position }
	for tracker.samples.len > velocity_max_samples {
		tracker.samples.delete(0)
	}
}

pub fn (tracker &VelocityTracker) latest_sample_time() ?i64 {
	if tracker.samples.len == 0 { return none }
	return tracker.samples[tracker.samples.len - 1].time
}

// Fit a quadratic over the recent motion and differentiate at the newest
// sample, preserving acceleration instead of averaging a flick's speed.
// The velocity at the newest sample, in pixels per second.
// 
// Fits a second-degree polynomial by least squares over the trailing
// `velocity_window` and takes its derivative at the newest sample,
// like Flutter's `VelocityTracker` and Android's `lsq2` strategy. An
// endpoint difference over the same window would report the window's
// *average* speed, which for a flick — still accelerating at lift-off —
// is roughly half the speed the finger actually had at release.
pub fn (tracker &VelocityTracker) velocity() Point {
	newest_time := tracker.latest_sample_time() or { return Point{} }
	mut times_seconds := []f64{cap: velocity_max_samples}
	mut horizontal := []f64{cap: velocity_max_samples}
	mut vertical := []f64{cap: velocity_max_samples}
	mut previous_time := newest_time
	for i := tracker.samples.len - 1; i >= 0; i-- {
		sample := tracker.samples[i]
		age := elapsed_since(newest_time, sample.time)
		if age > velocity_window
			|| elapsed_since(previous_time, sample.time) > velocity_assume_stopped_gap {
			break
		}
		previous_time = sample.time
		times_seconds << -(f64(age) / 1_000_000_000)
		horizontal << f64(sample.position.x)
		vertical << f64(sample.position.y)
	}
	if times_seconds.len < 3 {
		return point(endpoint_estimate(&times_seconds, &horizontal),
			endpoint_estimate(&times_seconds, &vertical))
	}
	x := quadratic_velocity_at_newest(&times_seconds, &horizontal) or {
		f64(endpoint_estimate(&times_seconds, &horizontal))
	}
	y := quadratic_velocity_at_newest(&times_seconds, &vertical) or {
		f64(endpoint_estimate(&times_seconds, &vertical))
	}
	return point(f32(x), f32(y))
}

fn endpoint_estimate(times &[]f64, values &[]f64) f32 {
	if times.len == 0 || values.len == 0 { return 0 }
	elapsed := -times[times.len - 1]
	if elapsed <= 2.220446049250313e-16 { return 0 }
	return f32((values[0] - values[values.len - 1]) / elapsed)
}

// Least-squares fit value=a0+a1*t+a2*t². Return a1, or none for a degenerate fit.
// Least-squares fit of `value = a0 + a1·t + a2·t²` returning `a1`: the
// fitted curve's velocity at `t = 0`, which callers place at the newest
// sample. `none` when the samples are too degenerate to fit (all
// simultaneous, for example).
// Cramer's rule on the 3×3 normal equations, solved for the linear
// coefficient only.
pub fn quadratic_velocity_at_newest(times &[]f64, values &[]f64) ?f64 {
	count := f64(times.len)
	mut sum_t1 := f64(0)
	mut sum_t2 := f64(0)
	mut sum_t3 := f64(0)
	mut sum_t4 := f64(0)
	mut sum_v := f64(0)
	mut sum_vt := f64(0)
	mut sum_vt2 := f64(0)
	length := if times.len < values.len { times.len } else { values.len }
	for i in 0 .. length {
		t := times[i]
		value := values[i]
		time_squared := t * t
		sum_t1 += t
		sum_t2 += time_squared
		sum_t3 += time_squared * t
		sum_t4 += time_squared * time_squared
		sum_v += value
		sum_vt += value * t
		sum_vt2 += value * time_squared
	}
	// Cramer's rule on the 3×3 normal equations, linear coefficient only.
	determinant := count * (sum_t2 * sum_t4 - sum_t3 * sum_t3) -
		sum_t1 * (sum_t1 * sum_t4 - sum_t3 * sum_t2) +
		sum_t2 * (sum_t1 * sum_t3 - sum_t2 * sum_t2)
	if math.abs(determinant) < 1e-12 { return none }
	linear_determinant := count * (sum_vt * sum_t4 - sum_t3 * sum_vt2) -
		sum_v * (sum_t1 * sum_t4 - sum_t3 * sum_t2) +
		sum_t2 * (sum_t1 * sum_vt2 - sum_vt * sum_t2)
	return linear_determinant / determinant
}
