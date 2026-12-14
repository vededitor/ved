# Shadow example

The complete production source is `crates/gpui/examples/shadow.rs`, rank 486,
at Rust revision `1ee5d079e0c70319134f3579db345be210b808bb`. All ten functions,
15 comment tokens, 12 rows and 50 examples are translated. The declaration map
includes both the native and WebAssembly entry points. Every shadow's color,
offset, blur, spread, inset flag and order is retained, including the source's
"Rounded 16" label whose helper actually uses a twelve-pixel radius.

The port emits an owned, typed render tree. It retains flex directions,
alignment, relative/rem dimensions, borders, padding, text size and scrolling.
`Div` consumes its label, child trees and shadow vector as GPUI's IntoElement
builders do. Style records and individual shadows remain Copy values. Inspection
borrows the tree; moving a shape into a cell makes that shape unavailable.

Named shadow presets are obtained from the existing `gpuistylemacros` port.
Native GPU painting, fonts, application dispatch, window creation, activation
and web initialization are typed external adapters. Default application/window
adapters return an explicit missing-adapter error. `run_example` preserves the
font-load early return, centered 1000-by-800 window, window failure propagation,
and activation order. `start` initializes the web backend before running the
same application path. `main_entry` exposes the native source entry point without
introducing a second executable main into an importable module.

Behavior tests inspect all 50 examples and the significant geometry/shadow
cases, exercise successful/native/web/failed-font/failed-window paths, and check
that a consuming builder retains nested child ownership. Native pixels are not
rendered by these tests; that requires a configured GPUI host.

## Attribution

This modified V translation retains the GPUI crate's Apache-2.0 license.
The pinned `crates/gpui/Cargo.toml` declares that license; source comments and
all fifty example descriptions and shadow values are preserved.
