# Frame overlay translation

The complete production overlay logic is translated: the three-mode cycle, 1,000-duration rolling window, frame counting while hidden, reset behavior, nearest-index 99th/90th percentiles, f32 millisecond formatting, the exact 5×7 glyph table, panel placement, clipping mask, and horizontal lit-cell run merging.

`DebugFrameOverlay` owns its sample array and cannot be implicitly copied. Rust's Copy mode and duration values remain Copy in V. Frame durations retain separate seconds and nanoseconds rather than narrowing Rust `Duration` to a signed nanosecond integer. Scene insertion consumes each `Quad`; reads borrow the overlay.

The missing GPUI scene and renderer are represented by typed `Scene`, `Quad`, `Bounds`, `ContentMask`, and `Hsla` command records. `paint` emits the same commands without requesting layout or invalidation. The application renderer consumes these records at integration time; this module does not claim to submit native GPU work. Color constants preserve the source RGBA-to-HSLA conversion. All production source comments are retained in `source_comments.v`.
