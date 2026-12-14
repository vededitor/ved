// SPDX-License-Identifier: Apache-2.0
// Copyright Zed contributors. Android spline model transcribed from AOSP (Apache-2.0).
module gpuigestures

import math

// Momentum below this speed, in pixels per second, is imperceptible. The
// exponential model, which never mathematically stops, treats reaching this
// speed as the end of the fling. (The friction spline has a finite duration
// of its own.)
pub const momentum_stop_velocity = f32(10)
// Ceiling on recognized fling velocity, in pixels per second (matches
// Flutter's `kMaxFlingVelocity`).
pub const max_fling_velocity = f32(8000)

pub enum ScrollPhysicsKind {
	exponential
	friction_spline
}

// Deceleration only. Bouncing, edge glow and clamping belong to the container,
// which knows its own extents.
// How free scrolling decelerates after a fling.
// 
// This models deceleration only. Boundary behavior — bouncing, edge glow,
// clamping — is the scroll container's policy: the container is the one that
// knows its extents.
// Exponential velocity decay, the `UIScrollView` model:
// `velocity(t) = v₀ · decay_per_msᵐˢ`.
// Per-millisecond velocity decay factor. `UIScrollView`'s normal
// deceleration rate is `0.998`.
// The friction spline of Android's `OverScroller`: fling duration and
// distance follow a logarithmic deceleration law, and progress along
// the fling follows a cubic-Bezier ease-out curve. Transcribed from
// AOSP's `SplineOverScroller` (Apache-2.0).
// The scroll friction coefficient;
// `ViewConfiguration.getScrollFriction()` is `0.015` on Android.
// Pixels per physical inch of the display, in the coordinate space
// the fling runs in. Android folds display density into its
// deceleration coefficient, so the same finger speed flings
// further in pixels on a denser screen.
pub struct ScrollPhysics {
pub:
	kind            ScrollPhysicsKind
	decay_per_ms    f32 = 0.998
	friction        f32 = 0.015
	pixels_per_inch f32 = 160
}

// UIScrollView's normal deceleration rate.
// iOS scroll feel: `UIScrollView`'s normal deceleration rate.
pub fn ios_scroll_physics() ScrollPhysics {
	return ScrollPhysics{ kind: .exponential, decay_per_ms: 0.998 }
}

// OverScroller stock friction at 160 logical pixels per inch.
// Android scroll feel: `OverScroller` with stock friction, at Android's
// nominal density of 160 density-independent pixels per inch — the
// right pairing when fling distances are in logical pixels. Platforms
// that fling in physical pixels, or know the display's true density in
// their logical space, should construct
// `ScrollPhysics with kind .friction_spline` directly.
pub fn android_scroll_physics() ScrollPhysics {
	return ScrollPhysics{ kind: .friction_spline, friction: 0.015, pixels_per_inch: 160 }
}

// Nanoseconds of free coasting from the supplied pixels-per-second speed.
// How long a fling released at `speed` pixels per second coasts before
// it stops.
pub fn (physics ScrollPhysics) fling_duration(speed f32) i64 {
	match physics.kind {
		.exponential {
			if speed <= momentum_stop_velocity { return 0 }
			milliseconds := f32(math.log(f64(momentum_stop_velocity / speed))) /
				f32(math.log(f64(physics.decay_per_ms)))
			return duration_from_seconds(f64(milliseconds / f32(1000)))
		}
		.friction_spline {
			if speed <= 0 { return 0 }
			deceleration := spline_deceleration(speed, physics.friction, physics.pixels_per_inch)
			seconds := math.exp(deceleration / (spline_deceleration_rate() - 1))
			return duration_from_seconds(seconds)
		}
	}
}

fn duration_from_seconds(seconds f64) i64 {
	// Rust Duration::from_secs_* rejects invalid or overflowing durations.
	assert !math.is_nan(seconds) && !math.is_inf(seconds, 0) && seconds >= 0
	assert seconds <= f64(9223372036)
	return i64(math.round(seconds * 1_000_000_000))
}

// Closed-form distance makes every trajectory independent of frame timing.
// Distance traveled `elapsed` into a fling released at `speed` pixels
// per second, in pixels along the fling direction. Evaluated in closed
// form so the trajectory is independent of tick timing.
// ∫₀ᵗ v₀·kᵐˢ dms, with speed converted to pixels per
// millisecond.
pub fn (physics ScrollPhysics) fling_distance(speed f32, elapsed_ns i64) f32 {
	duration := physics.fling_duration(speed)
	if duration == 0 { return 0 }
	elapsed := if elapsed_ns < duration { elapsed_ns } else { duration }
	match physics.kind {
		.exponential {
			// Integral of v0*k^ms, after converting speed to pixels per millisecond.
			milliseconds := f32(f64(elapsed) / 1_000_000_000) * f32(1000)
			return (speed / f32(1000)) * (f32(math.pow(f64(physics.decay_per_ms),
				f64(milliseconds))) - f32(1)) / f32(math.log(f64(physics.decay_per_ms)))
		}
		.friction_spline {
			deceleration := spline_deceleration(speed, physics.friction, physics.pixels_per_inch)
			rate := spline_deceleration_rate()
			total_distance := f64(physics.friction) * spline_physical_coefficient(physics.pixels_per_inch) *
				math.exp(rate / (rate - 1) * deceleration)
			progress := f64(elapsed) / f64(duration)
			return f32(total_distance) * spline_distance_coefficient(f32(progress))
		}
	}
}

// Android's `DECELERATION_RATE`: `ln(0.78) / ln(0.9)`.
pub fn spline_deceleration_rate() f64 {
	return math.log(0.78) / math.log(0.9)
}

// `SensorManager.GRAVITY_EARTH · 39.37 in/m · ppi · 0.84`, AOSP's
// `mPhysicalCoeff`: gravity expressed in pixels, times an empirical
// "look and feel" tuning factor.
pub fn spline_physical_coefficient(pixels_per_inch f32) f64 {
	return 9.80665 * 39.37 * f64(pixels_per_inch) * 0.84
}

// AOSP's `getSplineDeceleration`.
pub fn spline_deceleration(speed f32, friction f32, pixels_per_inch f32) f64 {
	return math.log(f64(f32(0.35)) * f64(speed) /
		(f64(friction) * spline_physical_coefficient(pixels_per_inch)))
}

// SplineOverScroller's 101 position samples. V initializes this immutable
// scalar array once; it replaces Rust's LazyLock without shared mutable state.
// AOSP's SPLINE_TIME is intentionally omitted: it serves animations, not flings.
// The fling model of Android's `OverScroller.SplineOverScroller`,
// transcribed from AOSP (Apache-2.0). `SPLINE_TIME`, which AOSP uses for
// programmatic scroll animations rather than flings, is intentionally not
// transcribed.
const spline_position = build_spline_position()

// `spline_position` from AOSP's static initializer: fractional fling
// distance sampled at 100 evenly spaced fractions of the fling
// duration, from a cubic Bezier with control points shaped by
// `INFLEXION` and the start/end tensions.
fn build_spline_position() [101]f32 {
	mut result := [101]f32{}
	mut x_min := f32(0)
	p1 := f32(0.5) * f32(0.35)
	p2 := f32(1) - f32(1) * (f32(1) - f32(0.35))
	for i in 0 .. 100 {
		alpha := f32(i) / f32(100)
		mut x_max := f32(1)
		mut x := f32(0)
		mut coefficient := f32(0)
		for {
			x = x_min + (x_max - x_min) / f32(2)
			coefficient = f32(3) * x * (f32(1) - x)
			t := coefficient * ((f32(1) - x) * p1 + x * p2) + x * x * x
			if math.abs(t - alpha) < f32(1e-5) { break }
			if t > alpha { x_max = x } else { x_min = x }
		}
		result[i] = coefficient * ((f32(1) - x) * f32(0.5) + x) + x * x * x
	}
	result[100] = 1
	return result
}

// Table lookup and linear interpolation, as in SplineOverScroller.update.
// Fraction of the total fling distance covered at fraction `time` of
// the fling duration: table lookup plus linear interpolation, as in
// `SplineOverScroller.update`.
pub fn spline_distance_coefficient(t f32) f32 {
	if t >= 1 { return 1 }
	// Rust's float-to-usize cast saturates negative inputs to zero.
	mut index := if t > 0 { int(f32(100) * t) } else { 0 }
	if index > 99 { index = 99 }
	time_lower := f32(index) / f32(100)
	time_upper := f32(index + 1) / f32(100)
	distance_lower := spline_position[index]
	distance_upper := spline_position[index + 1]
	velocity_coefficient := (distance_upper - distance_lower) / (time_upper - time_lower)
	return distance_lower + (t - time_lower) * velocity_coefficient
}
