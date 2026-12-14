# UI animation styles (rank 932)

This module translates all ten production functions and the original comment in
`crates/ui/src/styles/animation.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

`AnimationDuration` preserves the 50/150/300 millisecond values. A consuming
`Element.animate_in` builder selects the source animation name, composes it with
an optional element identity, sets the 150 ms quintic easing, and moves the
element into `AnimationElement`. The directional wrappers are also consuming.
The element identity is an option, preserving the distinction between no
identity and an explicitly empty string identity.
`frame` borrows the animation and makes an independent frame; the four position
branches, 0 to 40 pixel interpolation and optional 0.4 to 1 opacity interpolation
execute locally. Its delta is the already-eased closure argument, so it does not
clamp or ease twice. `ease_out_quint` exposes the external GPUI easing formula.

`preview` constructs both groups and all eight cases with their original sizes,
offsets, IDs, colors, borders and rounded styles. The reused `gpuicolor` module
provides the pinned GPUI color operations, including its dark-green constant.

The Rust `Styled + Element` trait is represented by an owned erased `Element`
description. `native_child` identifies content retained by a native host's
registry; it is not an owning raw pointer. A host attaches the description to its
existing GPUI element and provides the timeline and painter. `MissingPainter`
returns an explicit error. This batch does not attach these preview widgets to
the desktop application. Tests exercise interpolation, identity, duration,
every directional branch and preview geometry. Imported ownership fixtures
exercise repeated borrowed rendering and reject reuse of a consumed element.
