// SPDX-License-Identifier: Apache-2.0
module gpuianimation

import math

// An owning callable replaces Rust's closure environment. Sharing the enclosing
// Easing through Arc shares these captures and releases them with its last owner.
pub interface EasingFunction {
	apply(f32) f32
}

pub struct Easing {
pub:
	callback EasingFunction = LinearEasing{}
}

pub fn (easing &Easing) apply(value f32) f32 {
	return easing.callback.apply(value)
}

pub struct LinearEasing {}

pub fn (_ LinearEasing) apply(value f32) f32 {
	return linear(value)
}

pub struct QuadraticEasing {}

pub fn (_ QuadraticEasing) apply(value f32) f32 {
	return quadratic(value)
}

pub fn linear(delta f32) f32 {
	return delta
}

pub fn quadratic(delta f32) f32 {
	return delta * delta
}

pub fn ease_in_out(delta f32) f32 {
	if delta < 0.5 {
		return 2 * delta * delta
	}
	x := -2 * delta + 2
	return 1 - x * x / 2
}

pub fn ease_out_quint() EasingFunction {
	return QuintEasing{}
}

struct QuintEasing {}

fn (_ QuintEasing) apply(delta f32) f32 {
	x := f32(1) - delta
	return 1 - x * x * x * x * x
}

pub fn heartbeat(delta f32) f32 {
	first := (delta - f32(0.2)) / f32(0.06)
	second := (delta - f32(0.4)) / f32(0.05)
	return f32(math.exp(f64(-first * first))) + f32(0.58) * f32(math.exp(f64(-second * second)))
}

pub fn bounce(easing EasingFunction) EasingFunction {
	return BouncingEasing{ easing: easing }
}

struct BouncingEasing {
	easing EasingFunction
}

fn (bounced &BouncingEasing) apply(delta f32) f32 {
	if delta < 0.5 {
		return bounced.easing.apply(delta * 2)
	}
	return bounced.easing.apply((1 - delta) * 2)
}

pub fn pulsating_between(min f32, max f32) EasingFunction {
	return PulsatingEasing{ min: min, range: max - min }
}

struct PulsatingEasing {
	min f32
	range f32
}

fn (pulse &PulsatingEasing) apply(delta f32) f32 {
	// Sine plus cubic produces the source's natural breathing rhythm.
	t := f32(math.sin(f64(delta * 2 * f32(math.pi))))
	breath := (t * t * t + t) / 2
	// Map the breath to the configured alpha range.
	normalized := (breath + 1) / 2
	return pulse.min + normalized * pulse.range
}
