// SPDX-License-Identifier: Apache-2.0
module gpuispring

import math

const critical_damping_tolerance = f32(1e-4)
const default_spring_epsilon = f32(0.001)

// The physical parameters of a damped harmonic oscillator.
// `stiffness` and `mass` must be finite and positive. `damping` must be finite
// and non-negative.
pub struct SpringConfig implements Copy {
pub:
	stiffness f32
	damping   f32
	mass      f32
}

pub fn new_config(stiffness f32, damping f32, mass f32) SpringConfig {
	return SpringConfig{stiffness, damping, mass}
}

// canonical returns the natural angular frequency and damping ratio.
pub fn (config &SpringConfig) canonical() (f32, f32) {
	return f32(math.sqrt(config.stiffness / config.mass)), config.damping / (2 * f32(math.sqrt(config.stiffness * config.mass)))
}

pub struct SpringState implements Copy {
pub:
	position f32
	velocity f32
}

// step preserves velocity so an interrupted spring can be retargeted.
pub fn (config &SpringConfig) step(state SpringState, target f32, delta_time f32) SpringState {
	p := config.propagator(delta_time)
	displacement := state.position - target
	return SpringState{target + p[0][0] * displacement + p[0][1] * state.velocity, p[1][0] * displacement + p[1][1] * state.velocity}
}

// step_ramp uses a first-order hold for a target moving at a constant velocity.
pub fn (config &SpringConfig) step_ramp(state SpringState, target f32, target_velocity f32,
	delta_time f32) SpringState {
	frequency, ratio := config.canonical()
	lag := -2 * ratio * target_velocity / frequency
	displacement := state.position - target - lag
	velocity := state.velocity - target_velocity
	p := config.propagator(delta_time)
	return SpringState{target + target_velocity * delta_time + lag + p[0][0] * displacement +
		p[0][1] * velocity, target_velocity + p[1][0] * displacement + p[1][1] * velocity}
}

pub fn (config &SpringConfig) propagator(delta_time f32) [2][2]f32 {
	w, z := config.canonical()
	if z < 1 - critical_damping_tolerance {
		decay := z * w
		damped := w * f32(math.sqrt(1 - z * z))
		exponential := f32(math.exp(-decay * delta_time))
		sine := f32(math.sin(damped * delta_time))
		cosine := f32(math.cos(damped * delta_time))
		sine_over_frequency := sine / damped
		return [[exponential * (cosine + decay * sine_over_frequency),
			exponential * sine_over_frequency]!, [-exponential * w * w * sine_over_frequency,
			exponential * (cosine - decay * sine_over_frequency)]!]!
	} else if z > 1 + critical_damping_tolerance {
		root_sum := z + f32(math.sqrt(z * z - 1))
		slow := -w / root_sum
		fast := -w * root_sum
		denominator := slow - fast
		slow_exp := f32(math.exp(slow * delta_time))
		fast_exp := f32(math.exp(fast * delta_time))
		return [[(-fast * slow_exp + slow * fast_exp) / denominator,
			(slow_exp - fast_exp) / denominator]!, [slow * fast * (fast_exp - slow_exp) / denominator,
			(slow * slow_exp - fast * fast_exp) / denominator]!]!
	}
	exponential := f32(math.exp(-w * delta_time))
	return [[exponential * (1 + w * delta_time), exponential * delta_time]!,
		[-exponential * w * w * delta_time, exponential * (1 - w * delta_time)]!]!
}

fn finite(value f32) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

pub fn (config &SpringConfig) is_settled(state SpringState, target f32, epsilon f32) bool {
	w, _ := config.canonical()
	return finite(epsilon) && epsilon >= 0 && math.abs(state.position - target) <= epsilon
		&& math.abs(state.velocity) <= epsilon * w
}

// Duration is a lossless adapter for std::time::Duration, including Duration::MAX.
pub struct Duration implements Copy {
pub:
	seconds     u64
	nanoseconds u32
}

pub fn max_duration() Duration {
	return Duration{~u64(0), 999999999}
}

pub fn (duration Duration) as_secs_f32() f32 {
	return f32(duration.seconds) + f32(duration.nanoseconds) / 1e9
}

pub fn (config &SpringConfig) settle_time(state SpringState, target f32, epsilon f32) Duration {
	displacement := state.position - target
	if displacement == 0 && state.velocity == 0 {
		return Duration{}
	}
	w, z := config.canonical()
	if !finite(w) || w <= 0 || !finite(z) || z <= 0 || !finite(epsilon) || epsilon <= 0 {
		return max_duration()
	}
	velocity_threshold := epsilon * w
	if z < 1 - critical_damping_tolerance {
		decay := z * w
		damped := w * f32(math.sqrt(1 - z * z))
		sine := (state.velocity + decay * displacement) / damped
		position_envelope := f32(math.hypot(displacement, sine))
		velocity_cosine := damped * sine - decay * displacement
		velocity_sine := -damped * displacement - decay * sine
		velocity_envelope := f32(math.hypot(velocity_cosine, velocity_sine))
		return find_settle_time(epsilon, velocity_threshold, 0, w,
			fn [decay, position_envelope, velocity_envelope] (time f32) (f32, f32) {
				exponential := f32(math.exp(-decay * time))
				return position_envelope * exponential, velocity_envelope * exponential
			})
	} else if z > 1 + critical_damping_tolerance {
		root_sum := z + f32(math.sqrt(z * z - 1))
		slow := -w / root_sum
		fast := -w * root_sum
		denominator := slow - fast
		slow_coefficient := (state.velocity - fast * displacement) / denominator
		fast_coefficient := (slow * displacement - state.velocity) / denominator
		return find_settle_time(epsilon, velocity_threshold, 0, w,
			fn [slow, fast, slow_coefficient, fast_coefficient] (time f32) (f32, f32) {
				slow_term := math.abs(slow_coefficient) * f32(math.exp(slow * time))
				fast_term := math.abs(fast_coefficient) * f32(math.exp(fast * time))
				return slow_term + fast_term, math.abs(slow) * slow_term + math.abs(fast) * fast_term
			})
	}
	linear := state.velocity + w * displacement
	position_constant := math.abs(displacement)
	position_linear := math.abs(linear)
	velocity_constant := math.abs(linear - w * displacement)
	velocity_linear := w * math.abs(linear)
	decay_start := f32(math.max(envelope_decay_start(position_constant, position_linear, w),
		envelope_decay_start(velocity_constant, velocity_linear, w)))
	return find_settle_time(epsilon, velocity_threshold, decay_start, w,
		fn [w, position_constant, position_linear, velocity_constant, velocity_linear] (time f32) (f32, f32) {
			exponential := f32(math.exp(-w * time))
			return (position_constant + position_linear * time) * exponential, (velocity_constant + velocity_linear * time) * exponential
		})
}

fn envelope_decay_start(constant f32, linear f32, decay f32) f32 {
	return if linear == 0 { f32(0) } else { f32(math.max(1 / decay - constant / linear, 0)) }
}

fn find_settle_time(position_threshold f32, velocity_threshold f32, decay_start f32,
	natural_frequency f32, envelope fn (f32) (f32, f32)) Duration {
	p, v := envelope(decay_start)
	if p <= position_threshold && v <= velocity_threshold {
		return duration_from_secs(decay_start)
	}
	mut lower := decay_start
	mut upper := f32(math.max(decay_start, 1 / natural_frequency))
	for {
		position, velocity := envelope(upper)
		if position <= position_threshold && velocity <= velocity_threshold { break }
		lower = upper
		upper *= 2
		if !finite(upper) { return max_duration() }
	}
	for _ in 0 .. 32 {
		middle := (lower + upper) / 2
		position, velocity := envelope(middle)
		if position <= position_threshold && velocity <= velocity_threshold {
			upper = middle
		} else {
			lower = middle
		}
	}
	return duration_from_secs(upper)
}

fn duration_from_secs(seconds f32) Duration {
	if !finite(seconds) || seconds >= max_duration().as_secs_f32() { return max_duration() }
	if seconds <= 0 { return Duration{} }
	whole := u64(seconds)
	nanos := u64(math.round_to_even((f64(seconds) - f64(whole)) * 1e9))
	return Duration{whole + nanos / 1000000000, u32(nanos % 1000000000)}
}

// These scalar wrappers are typed placeholders for GPUI geometry/color modules.
pub struct Pixels implements Copy {
pub:
	value f32
}

pub struct Rems implements Copy {
pub:
	value f32
}

pub struct Rgba implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct AnimationPhase implements Copy {
pub:
	value f32
}

pub struct PhaseRange implements Copy {
pub:
	start f32
	end   f32
}

pub fn target_value[T](value &T) f32 {
	$if T is f32 {
		return *value
	} $else $if T is bool {
		return if *value { f32(1) } else { f32(0) }
	} $else $if T is Pixels || T is Rems || T is AnimationPhase {
		return value.value
	} $else {
		return value.target()
	}
}

pub fn resolve_scalar(_ &f32, value f32) f32 { return value }

pub fn (_ &Pixels) resolve(value f32) Pixels { return Pixels{value} }

pub fn (_ &Rems) resolve(value f32) Rems { return Rems{value} }

pub fn resolve_bool(_ &bool, value f32) AnimationPhase { return AnimationPhase{value} }

pub fn (_ &AnimationPhase) resolve(value f32) AnimationPhase { return AnimationPhase{value} }

pub fn phase_from_float(value f32) AnimationPhase { return AnimationPhase{value} }

pub fn phase_from_bool(value bool) AnimationPhase {
	return AnimationPhase{if value { f32(1) } else { f32(0) }}
}

pub fn (phase AnimationPhase) clamp(range PhaseRange) AnimationPhase {
	return AnimationPhase{f32(math.clamp(phase.value, math.min(range.start, range.end), math.max(range.start, range.end)))}
}

fn euclidean_fraction(value f32) f32 {
	return value - f32(math.floor(value))
}

pub fn interpolate[T](from T, to T, phase f32) T {
	$if T is f32 {
		return from + (to - from) * phase
	} $else $if T is Pixels {
		return Pixels{from.value + (to.value - from.value) * phase}
	} $else $if T is Rems {
		return Rems{from.value + (to.value - from.value) * phase}
	} $else $if T is Rgba {
		return Rgba{
			r: interpolate(from.r, to.r, phase)
			g: interpolate(from.g, to.g, phase)
			b: interpolate(from.b, to.b, phase)
			a: interpolate(from.a, to.a, phase)
		}
	} $else $if T is Hsla {
		hue_delta := euclidean_fraction(to.h - from.h + 0.5) - 0.5
		return Hsla{
			h: euclidean_fraction(from.h + hue_delta * phase)
			s: interpolate(from.s, to.s, phase)
			l: interpolate(from.l, to.l, phase)
			a: interpolate(from.a, to.a, phase)
		}
	} $else {
		return from.interpolate(to, phase)
	}
}

pub fn (phase AnimationPhase) interpolate[T](from T, to T) T {
	return interpolate(from, to, phase.value)
}

pub fn (phase AnimationPhase) interpolate_clamped[T](from T, to T) T {
	return interpolate(from, to, f32(math.clamp(phase.value, 0, 1)))
}

fn phase_between(phase f32, range PhaseRange) f32 {
	if range.start == range.end { return if phase < range.start { f32(0) } else { f32(1) } }
	return (phase - range.start) / (range.end - range.start)
}

pub fn (phase AnimationPhase) interpolate_between[T](range PhaseRange, from T, to T) T {
	return interpolate(from, to, phase_between(phase.value, range))
}

pub fn (phase AnimationPhase) interpolate_between_clamped[T](range PhaseRange, from T, to T) T {
	return interpolate(from, to, f32(math.clamp(phase_between(phase.value, range), 0, 1)))
}

pub enum SpringPlayback {
	running
	paused
	stopped
	completed
	cancelled
}

// SpringAnimation has Rust's Clone-but-not-Copy transfer semantics, including scalar targets.
pub struct SpringAnimation[T] implements Owned, IClone {
pub:
	config         SpringConfig
	target         T
	epsilon        f32 = default_spring_epsilon
	initial        ?f32
	playback_state SpringPlayback
}

pub struct SpringBuilder implements Owned, IClone {
	config         SpringConfig
	epsilon        f32 = default_spring_epsilon
	playback_state SpringPlayback
}

pub fn new_animation(config SpringConfig) SpringBuilder { return SpringBuilder{ config: config } }

pub fn (builder SpringBuilder) with_epsilon(epsilon f32) SpringBuilder {
	return SpringBuilder{ ...builder, epsilon: epsilon }
}

pub fn (builder SpringBuilder) playback(playback SpringPlayback) SpringBuilder {
	return SpringBuilder{ ...builder, playback_state: playback }
}

pub fn (builder SpringBuilder) to[T](target T) SpringAnimation[T] {
	return SpringAnimation[T]{
		config:         builder.config
		target:         target
		epsilon:        builder.epsilon
		playback_state: builder.playback_state
	}
}

pub fn (animation SpringAnimation[T]) with_epsilon(epsilon f32) SpringAnimation[T] {
	return SpringAnimation[T]{ ...animation, epsilon: epsilon }
}

pub fn (animation SpringAnimation[T]) playback(playback SpringPlayback) SpringAnimation[T] {
	return SpringAnimation[T]{ ...animation, playback_state: playback }
}

pub fn (animation SpringAnimation[T]) from(initial T) SpringAnimation[T] {
	return SpringAnimation[T]{ ...animation, initial: target_value(&initial) }
}

pub fn sampled_easing(config SpringConfig, epsilon f32) (Duration, fn (f32) f32) {
	initial := SpringState{}
	duration := config.settle_time(initial, 1, epsilon)
	duration_seconds := duration.as_secs_f32()
	return duration, fn [config, initial, duration_seconds] (progress f32) f32 {
		if progress <= 0 { return 0 }
		if progress >= 1 { return 1 }
		return config.step(initial, 1, progress * duration_seconds).position
	}
}
