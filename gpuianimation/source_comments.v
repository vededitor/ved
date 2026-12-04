// SPDX-License-Identifier: Apache-2.0
// Exact comments from the pinned production Rust source.
module gpuianimation

// Upstream line 13
/// An animation that can be applied to an element.

// Upstream line 16
/// The amount of time for which this animation should run

// Upstream line 18
/// Whether to repeat this animation when it finishes

// Upstream line 20
/// Whether to derive the phase from a shared clock. See [`Animation::repeat_synced`].

// Upstream line 22
/// A function that maps normalized time to an animated value.

// Upstream line 23
/// The result may exceed 0..1 for easing functions that overshoot.

// Upstream line 25
/// The maximum number of times per second this animation re-renders.

// Upstream line 26
/// When `None`, the animation re-renders on every frame.

// Upstream line 28
/// The number of equal steps this animation advances in. See [`Animation::with_steps`].

// Upstream line 29
/// When `None`, the animation advances continuously.

// Upstream line 34
/// Create a new animation with the given duration.

// Upstream line 35
/// By default the animation will only run once and will use a linear easing function.

// Upstream line 47
/// Set the animation to loop when it finishes.

// Upstream line 53
/// Set the animation to loop when it finishes, phase-locked to a clock shared by the whole [`App`].

// Upstream line 60
/// Sets the easing function used to map normalized time to an animated value.

// Upstream line 61
///

// Upstream line 62
/// The output is not clamped, allowing physical easing functions such as

// Upstream line 63
/// springs to overshoot.

// Upstream line 69
/// Limit how often this animation re-renders. Instead of re-rendering on

// Upstream line 70
/// every frame, the animation schedules its next render `1 / max_fps`

// Upstream line 71
/// seconds after the current one. Values that are not finite and positive

// Upstream line 72
/// are ignored.

// Upstream line 78
/// Advance time in `steps` equal steps instead of continuously, like CSS

// Upstream line 79
/// `steps()`. Normalized time is `0`, then `1 / steps`, and so on, and the

// Upstream line 80
/// animator receives the eased value of each step. The animation re-renders

// Upstream line 81
/// only when it steps, so [`Self::with_max_fps`] has no effect. A `steps` of

// Upstream line 82
/// zero is ignored.

// Upstream line 89
/// An extension trait for adding the animation wrapper to both Elements and Components

// Upstream line 90
///

// Upstream line 91
/// Animations rendered through this trait automatically respect

// Upstream line 92
/// [`App::reduce_motion`](crate::App::reduce_motion): when it is set,

// Upstream line 93
/// the element is rendered in a static state (the end state for oneshot

// Upstream line 94
/// animations, the start state for repeating ones) and no animation frames are

// Upstream line 95
/// scheduled.

// Upstream line 97
/// Render this component or element with an animation

// Upstream line 115
/// Render this component or element with a chain of animations

// Upstream line 133
/// Renders this component or element at the value produced by a spring.

// Upstream line 134
///

// Upstream line 135
/// The element ID preserves position and velocity across target changes.

// Upstream line 136
/// A newly mounted spring starts at its target unless configured with

// Upstream line 137
/// [`SpringAnimation::from`].

// Upstream line 174
/// A GPUI element that applies an animation to another element

// Upstream line 182
/// A GPUI element driven by a stateful spring.

// Upstream line 205
/// Returns a new [`SpringAnimationElement<E>`] after applying the given function

// Upstream line 206
/// to the element being animated.

// Upstream line 224
/// Returns a new [`AnimationElement<E>`] after applying the given function

// Upstream line 225
/// to the element being animated.

// Upstream line 235
/// The re-render scheduled for the next step (see [`Animation::with_steps`])

// Upstream line 236
/// or capped frame (see [`Animation::with_max_fps`]), and when it is due.

// Upstream line 241
/// Re-renders the current view at `instant`, unless a re-render is already due by then.

// Upstream line 252
// A timer can fire early, and a render before `instant` would repeat the last one.

// Upstream line 262
// Replacing a wake that was due later drops it, which cancels its timer.

// Upstream line 442
// The chain can be shorter than on the render that handed off to this index.

// Upstream line 449
// Reduce modulo the duration before f32 conversion, which loses sub-second precision at scale.

// Upstream line 460
// Steps rarely start on a whole nanosecond, so count them in integers.

// Upstream line 499
// A hand-off requests the next frame, so the next animation's cap counts from its

// Upstream line 500
// first render, as it does after mounting. A stepped animation has no cap.

// Upstream line 544
/// The linear easing function, or delta itself

// Upstream line 549
/// The quadratic easing function, delta * delta

// Upstream line 554
/// The quadratic ease-in-out function, which starts and ends slowly but speeds up in the middle

// Upstream line 564
/// The Quint ease-out function, which starts quickly and decelerates to a stop

// Upstream line 569
/// A heartbeat: a strong beat, a weaker one, then a rest. Starts and ends at 0 and peaks at 1.

// Upstream line 578
/// Apply the given easing function, first in the forward direction and then in the reverse direction

// Upstream line 589
/// A custom easing function for pulsating alpha that slows down as it approaches 0.1

// Upstream line 594
// Use a combination of sine and cubic functions for a more natural breathing rhythm

// Upstream line 598
// Map the breath to our desired alpha range

