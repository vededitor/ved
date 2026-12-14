// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed crates/gpui/src/util.rs.
module gpuicoreutil

import math
import sync.arc

/// A helper trait for building complex objects with imperative conditionals in a fluent style.
/// Imperatively modify self with the given closure.
pub fn fluent_map[T, U](value T, transform fn (T) U) U {
	return transform(value)
}

/// Conditionally modify self with the given closure.
pub fn when[T](value T, condition bool, then fn (T) T) T {
	if condition { return then(value) }
	return value
}

/// Conditionally modify self with the given closure.
pub fn when_else[T](value T, condition bool, then fn (T) T, otherwise fn (T) T) T {
	if condition { return then(value) }
	return otherwise(value)
}

/// Conditionally unwrap and modify self with the given closure, if the given option is Some.
pub fn when_some[T, U](value T, option ?U, then fn (T, U) T) T {
	if item := option { return then(value, item) }
	return value
}

/// Conditionally unwrap and modify self with the given closure, if the given option is None.
pub fn when_none[T, U](value T, option &?U, then fn (T) T) T {
	if *option == none { return then(value) }
	return value
}

/// Extensions for Future types that provide additional combinators and utilities.
pub struct WithTimeout[F, T] implements Owned {
mut:
	future F
	timer  T
}

/// Requires a Future to complete before the specified duration has elapsed.
/// Similar to tokio::timeout.
pub fn with_timeout[F, T, E](future F, duration i64, executor &E) WithTimeout[F, T] {
	return WithTimeout[F, T]{future, executor.timer(duration)}
}

/// Error returned by with_timeout when the timeout duration elapsed before the future resolved
pub struct Timeout {
	Error
}

pub fn (_ Timeout) msg() string {
	return 'Timed out before future resolved'
}

pub struct Poll[U] {
pub:
	output ?U
}

// The caller drives polling. A ready future wins even if its timer is also ready.
pub fn (mut pending WithTimeout[F, T]) poll[U]() !Poll[U] {
	if output := pending.future.poll() {
		return Poll[U]{output: output}
	}
	if pending.timer.poll() { return Timeout{} }
	return Poll[U]{}
}

/// Increment the given atomic counter if it is not zero.
/// Return the new value of the counter.
pub fn atomic_incr_if_not_zero(counter &arc.Atomic[u64]) u64 {
	for {
		loaded := counter.load()
		if loaded == 0 { return 0 }
		if counter.compare_and_swap(loaded, loaded + 1) { return loaded + 1 }
	}
}

/// Rounds to the nearest integer with 0.5 ties toward zero.
pub fn round_half_toward_zero(value f32) f32 {
	return f32(math.copysign(math.ceil(f64(math.abs(value) - f32(0.5))), f64(value)))
}

pub fn round_half_toward_zero_f64(value f64) f64 {
	return math.copysign(math.ceil(math.abs(value) - 0.5), value)
}

pub fn round_to_device_pixel(logical f32, scale_factor f32) f32 {
	return round_half_toward_zero(logical * scale_factor)
}

pub fn round_stroke_to_device_pixel(logical f32, scale_factor f32) f32 {
	if logical == 0 { return 0 }
	snapped := round_to_device_pixel(if logical > 0 { logical } else { 0 }, scale_factor)
	return if snapped > 1 { snapped } else { 1 }
}

pub fn floor_to_device_pixel(logical f32, scale_factor f32) f32 {
	return math.floorf(logical * scale_factor)
}

pub fn ceil_to_device_pixel(logical f32, scale_factor f32) f32 {
	return f32(math.ceil(f64(logical * scale_factor)))
}
