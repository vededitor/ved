# UI2 gradient example

Rank 952 translates the complete view tree, all gradient stops and angles, the
color-space toggle, canvas path geometry, and native/web startup order. The pinned
GPUI ColorSpace dependency defaults to sRGB; toggling switches to Oklab and back.
`render` borrows the viewer and returns an independently owned declarative tree.
The native host consumes it. No Rust GPUI runtime is used.

`Ui2Host` is the placeholder for UI2 font loading, focused window creation,
activation, web initialization and action dispatch. It interprets the explicit
style names, calls `toggle_color_space` plus redraw for the method button, and
calls `paint_gradient_path` with the canvas bounds. All layout declarations and
path math live in V. `MissingUi2Host` reports unavailable font loading and rejects
window creation. Tests cover tree data, stops, default/toggled spaces, coordinate
behavior and web startup ordering; they do not open a graphical window.
