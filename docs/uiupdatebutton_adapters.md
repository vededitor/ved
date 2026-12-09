# uiupdatebutton translation adapters

## Source and scope

`crates/ui/src/components/collab/update_button.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (rank 862). All production functions and comments are mapped in the adjacent translation JSON. Inline Rust tests are replaced by focused V behavior tests.

## External integration

All presets, progress clamping and geometry, border/icon decisions, stable button IDs, tooltip replacement, repeated tooltip building, disabled click handling, independent dismiss events and preview states are implemented. GPUI elements and host callbacks use typed render descriptors plus owned callback payloads. A native adapter must draw ButtonView and invoke click/dismiss/render_tooltip. It receives no live Window/App pointer. Display formatting is represented by a borrowed string version argument; callers format non-string versions before calling.

The enabled border and circular-progress background preserve GPUI `Hsla.opacity` semantics: their opacity factors multiply the theme color's existing alpha. Disabled borders and progress foregrounds retain the original theme alpha.

## Ownership

UpdateButton and ButtonView are explicit Owned values. Builder methods consume their receivers. Message and handler payloads move into the rendered value. Callback invocations borrow their owned payloads for the duration of the call. Tooltip strings are copied on each request; callback state is not borrowed from a construction stack frame.

## Validation

Unmodified V 0.5.3 `cd4d5e103842111e1f0c6f21e4f653c71c4e7b2d`: production shared build with `-ownership -gc none -no-skip-unused -W`; three behavior groups compiled directly from `behavior_test.v` with ownership and ran successfully; imported positive fixture ran successfully; moved-owner fixture was rejected as expected. These checks validate the module and adapter behavior, not a native desktop attachment.
