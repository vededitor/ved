# GPUI animation example

This port preserves the damping slider, phase cycling, spring targets, phase-dependent
size/color interpolation, rotation callback, and complete element hierarchy from the pinned
Rust example. Mouse listeners are explicit event values dispatched with a mutable borrow of
the view and event context. Rendering borrows the view and returns an independently owned
element tree; copying that tree requires `clone()`.

`ApplicationHost` is the typed placeholder for platform application/window creation and font
installation. Startup installs the owned `Assets` provider before loading fonts, and passes
a `WindowContentFactory` into the window operation. The host builds that content using a
mutable `WindowContext`; the factory activates the application before constructing the
view, preserving the source callback order. `Element` and `AnimationDescription` describe the GPUI rendering and scheduling
boundary; a future native adapter must draw these elements and evaluate the spring/easing
timeline. Source-local listener and animation callback logic is implemented here. Assets use
real filesystem reads and return owned bytes or paths. Native and WebAssembly startup are
exposed as `main_example` and `start`.

The upstream SVG path is relative to the example asset root; the renderer is responsible for
resolving that root. Tests cover callbacks, clamping, render targets, interpolation endpoints
and extrapolation, startup ordering and failures, use of the registered asset provider,
real asset reads, and ownership acceptance/rejection.
