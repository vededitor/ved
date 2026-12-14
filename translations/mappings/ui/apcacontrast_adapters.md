# APCA contrast translation

The primary source is rank 786, `crates/ui/src/utils/apca_contrast.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`. All six production functions and
their original comments are translated. Inline Rust tests are excluded from
the production inventory and replaced with focused V tests.

## Ownership

The GPUI `Hsla` and `Rgba` types derive Rust `Copy`; their V counterparts use
`implements Copy` and contain only four `f32` fields. Passing these colors by
value preserves their source semantics. The private Rust `APCAConstants`
struct does not derive `Copy`; V `ApcaConstants implements Owned` preserves
its move behavior even though its fields are scalar. Luminance calculations
take `&ApcaConstants`, and repeated borrows leave the owner available.
Module-context negative fixtures check moves and moves during an active
borrow; an imported positive control checks the public colors remain copyable.

## GPUI boundary

`color.v` supplies the missing GPUI color types and executes the exact
`Hsla::to_rgb` / `From<Hsla> for Rgba` conversion from the same pinned
`crates/gpui/src/color.rs` (blob `3bd893f99357051e1936f52e22c4c40d6dd24887`).
It includes the RGB clamp that prevents fractional powers of negative
rounding artifacts. There are no unimplemented functions in this module.
Consumers will need to bridge these scalar types to their GPUI color type
when the full editor modules are linked.

## Numerical behavior

Arithmetic uses `f32` and V's `math.powf`, matching Rust's `f32::powf`.
The port keeps the source's 20-iteration binary search, one-point tolerance,
six saturation attempts, alpha preservation and final black/white fallback.
An unattainable requested contrast returns the better of black and white,
as in the source; it does not promise that every threshold can be reached.
The tests cover signed contrast endpoints, polarity, near-black clamping,
low-contrast clipping, all RGB sectors, the dark-red NaN regression, borrowed
constants, copyable colors, adjustment branches and impossible thresholds.

The original Rust tests include assertions expecting a black or white
result for an achievable threshold, although the production algorithm now
searches intermediate lightness. The V tests preserve the production
behavior and check achieved contrast and retained color channels instead.
