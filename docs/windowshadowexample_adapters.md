# Window shadow example

Translates rank 906, `crates/gpui/examples/window_shadow.rs`, at revision `1ee5d079e0c70319134f3579db345be210b808bb`. All five production functions and five original comment tokens are mapped and preserved.

## Rendering and input

The translation implements all server/client decoration branches, independent edge tiling, asymmetric top-corner rounding, padding and border widths, untiled outer shadow, inner demonstration boxes and shadows, titlebar content, unconditional client inset, canvas hitbox creation, cursor selection, mouse handlers, and strict resize-edge comparisons in source precedence order. Resize hit testing intentionally ignores tiling because the Rust helper does. The cursor callback reads current mouse position and window size when painted, rather than retaining render-time geometry. Right clicks only show a window menu on the custom client titlebar.

`Node` is an owned typed rendering descriptor. A native renderer must apply its scalar styles, shadow list, and `large` GPUI shadow preset and attach the described callbacks. Callback methods dispatch a named element's handler; native GPUI event bubbling remains the host's responsibility. Content mouse movement stops propagation, while the client backdrop requests refresh. The `WindowHost` methods are required fallible native operations; no native window success is fabricated.

## Startup and lifetime

`run_example` supplies an owned/copyable `StartupTask` to `ApplicationHost.run_application`, whose native implementation executes it in GPUI's application callback. The task applies the font gate and requests a centered opaque 600-by-600 window with client decorations. `LaunchContext.open_window` must invoke the supplied `WindowFactory` during view construction. The factory registers the detached appearance observer; that observer refreshes the window. The web entrypoint performs `web_init` before starting the application. Library entrypoints propagate native errors so missing services remain explicit, instead of the example's executable-level unwrap panic.

All render trees own their text and children. Event work is pointer-free and obtains mutable native access only for each invocation. The model keeps no borrowed App or Window beyond a call. `OptionalId` represents optional successful native identifiers inside a fallible result because V cannot nest Option directly inside Result in this signature.

Tests exercise all eight resize edges and equality boundaries, overlapping-edge precedence, all 16 tiling combinations, server rendering, canvas geometry/cursors, move/resize/menu handlers, propagation, detached appearance refresh, native/web startup order, and failed font loading. Imported fixtures validate a normal owned render and reject reuse after moving the resulting view. The batch gate records exact compiler and sanitizer evidence.
