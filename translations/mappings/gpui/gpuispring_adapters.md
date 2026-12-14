# GPUI spring translation

Source: `crates/gpui/src/spring.rs`, rank 493, pinned revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The three analytic oscillator regimes, moving-target first-order hold, settling
envelopes and binary search, phase interpolation, playback builder, and sampled
easing are implemented in V. The source comment archive retains every production
comment, including documentation about velocity preservation and overshoot.

Scalar spring configurations, states, durations and geometry/color values are
copyable, matching Rust's `Copy`. Spring builders and animations explicitly
implement `Owned`: builder calls consume their receiver, and a generic target
moves into the resulting animation. Borrowing the scalar configuration leaves it
available for subsequent calls. Easing closures capture copyable configuration
and timing values, so they remain valid after the producing function returns.

`Pixels`, `Rems`, `Rgba` and `Hsla` are typed scalar placeholders for the GPUI
geometry/color types. `Duration` preserves Rust's full `u64` seconds plus
nanoseconds range and maximum sentinel. `target_value` specializes built-in
targets and also accepts custom targets with a `target` method. Custom
interpolation targets supply an `interpolate(to, phase)` method; the built-in
numeric, length and color cases are implemented directly. The Rust associated
output trait is represented by typed `resolve` methods and scalar/bool resolver
functions, without erasing output types.

Validation covers all damping regimes, frame-step composition, moving targets,
settling envelopes, duration boundaries, interpolation and hue wraparound,
builder transfers, easing lifetimes, and ownership rejection/positive controls.
