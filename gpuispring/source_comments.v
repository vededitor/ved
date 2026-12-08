// SPDX-License-Identifier: Apache-2.0
module gpuispring

// Complete original production comment archive. Implementation comments use V names.
// Rust source line 8
// /// The physical parameters of a damped harmonic oscillator.
// Rust source line 9
// ///
// Rust source line 10
// /// `stiffness` and `mass` must be finite and positive. `damping` must be finite
// Rust source line 11
// /// and non-negative.
// Rust source line 14
// /// The spring stiffness, conventionally written as $k$.
// Rust source line 16
// /// The viscous damping coefficient, conventionally written as $c$.
// Rust source line 18
// /// The moving mass, conventionally written as $m$.
// Rust source line 23
// /// Creates a spring from its physical parameters.
// Rust source line 32
// /// Returns the natural angular frequency and damping ratio $(\omega_0, \zeta)$.
// Rust source line 39
// /// Advances a spring toward a target that remains fixed for `delta_time`.
// Rust source line 40
// ///
// Rust source line 41
// /// This analytic step is independent of frame rate and preserves velocity,
// Rust source line 42
// /// allowing an interrupted spring to be retargeted without restarting it.
// Rust source line 53
// /// Advances a spring toward a target moving at a constant velocity.
// Rust source line 54
// ///
// Rust source line 55
// /// A first-order hold avoids the frame-rate-dependent lag introduced by
// Rust source line 56
// /// treating a dragged target as stationary between frames.
// Rust source line 82
// /// Returns the exact state-transition matrix for a constant target.
// Rust source line 83
// ///
// Rust source line 84
// /// Materializing this matrix is useful when many springs share the same
// Rust source line 85
// /// configuration and frame delta. A matrix must not be reused when the
// Rust source line 86
// /// frame delta changes.
// Rust source line 142
// /// Tests both displacement and velocity against a positional tolerance.
// Rust source line 143
// ///
// Rust source line 144
// /// Velocity is compared with `epsilon * natural_frequency`, giving it the
// Rust source line 145
// /// corresponding animated-units-per-second scale.
// Rust source line 154
// /// Returns a conservative time after which the spring remains settled.
// Rust source line 155
// ///
// Rust source line 156
// /// An undamped spring has no finite settling time and returns
// Rust source line 157
// /// [`Duration::MAX`].
// Rust source line 250
// /// The instantaneous position and velocity of a spring.
// Rust source line 253
// /// The current value in the animated unit.
// Rust source line 255
// /// The current value's change per second.
// Rust source line 259
// /// A value that can be targeted by a one-dimensional spring.
// Rust source line 260
// ///
// Rust source line 261
// /// Implementations may project the spring coordinate into a richer output,
// Rust source line 262
// /// allowing a discrete state or a path through a multidimensional value to be
// Rust source line 263
// /// driven by one spring.
// Rust source line 265
// /// The value supplied to the spring animator.
// Rust source line 268
// /// Returns the target in the spring's coordinate space.
// Rust source line 271
// /// Projects a spring coordinate into the animated output.
// Rust source line 323
// /// A potentially overshooting coordinate within an animation.
// Rust source line 324
// ///
// Rust source line 325
// /// Phases are not restricted to 0..1. Multi-stage animations can assign each
// Rust source line 326
// /// stage its own coordinate and interpolate over ranges such as 1..=2.
// Rust source line 329
// /// The unbounded phase coordinate.
// Rust source line 334
// /// Restricts this phase to the bounds of a range.
// Rust source line 340
// /// Interpolates between values using 0 and 1 as their phase coordinates.
// Rust source line 345
// /// Interpolates between values without extrapolating beyond 0 and 1.
// Rust source line 350
// /// Interpolates between values assigned to arbitrary phase coordinates.
// Rust source line 366
// /// Interpolates over arbitrary phase coordinates without extrapolating.
// Rust source line 407
// /// A value that supports linear interpolation and extrapolation.
// Rust source line 409
// /// Resolves the value at `phase`, where 0 is `from` and 1 is `to`.
// Rust source line 454
// /// Controls how a spring advances and resolves its presentation value.
// Rust source line 457
// /// Advances toward the latest target, preserving velocity across retargets.
// Rust source line 460
// /// Holds the current position and velocity until playback resumes.
// Rust source line 462
// /// Holds the current position and discards velocity.
// Rust source line 464
// /// Snaps to the latest target and discards velocity.
// Rust source line 466
// /// Returns to the initial value and discards velocity.
// Rust source line 470
// /// A stateful spring animation targeting a value or projected path.
// Rust source line 481
// /// Creates a spring animation builder.
// Rust source line 492
// /// Sets the value or path targeted by this spring.
// Rust source line 512
// /// Sets the settling tolerance in the target's scalar coordinate space.
// Rust source line 518
// /// Sets how the spring advances or resolves its current value.
// Rust source line 526
// /// Sets the coordinate used when this element has no prior spring state.
// Rust source line 533
// /// Adapts a spring starting at zero with no velocity to GPUI's duration-based easing API.
// Rust source line 534
// ///
// Rust source line 535
// /// The returned easing can overshoot the normalized 0..1 output range. Retargeting
// Rust source line 536
// /// this duration-based form restarts the spring; use [`SpringConfig::step`] when
// Rust source line 537
// /// preserving velocity matters.
