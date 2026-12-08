# SVG ownership translation

The SVG source at rank 533 is translated in `gpuisvg/svg.v`. Transformation
composition, all easing curves, phase locking, alternate playback, frame caps,
reduced motion, source priority, opacity, and deterministic byte caching are
implemented. Original production comments are preserved in `source_comments.v`.

Rust byte-buffer `Arc`s become `sync.arc.Arc[[]u8]`. Data constructors copy a
borrowed input once; paint requests retain a shared owner. Consuming builder
methods move `Svg`. Borrowed accessors leave the owner live. Scalar transforms
remain copyable. Asset loading returns an owning shared byte buffer.

`WindowAdapter`, `Style`, `Interactivity`, `Hitbox`, and `PaintRequest` are typed
placeholders for the missing native GPUI integration. Paint requests carry the
full geometry, animation, color alpha, source path and retained bytes. A native
adapter must execute layout, hit testing and drawing. File reads are synchronous
at this boundary; the original asset scheduler may execute `load` on its worker.
The cache hash reproduces Rust's 64-bit `DefaultHasher` (SipHash-1-3) slice input.
