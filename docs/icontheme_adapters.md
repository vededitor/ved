# Icon theme ownership translation

Source: `crates/theme/src/icon_theme.rs`, rank 800, pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

All association and icon tables are preserved. Repeated associations overwrite earlier associations, matching HashMap insertion. Lookup does not normalize case or strip suffix components.

Rust `String` and maps are V owning values. `SharedString` and the default theme use actual `sync.arc.Arc` allocations; directory cloning retains those shared string owners. The pure, infallible `LazyLock` initializer is evaluated as a process-lifetime V constant, and every `default_icon_theme()` clones the same Arc. Icon data remains borrowed through `Arc.get()` and cannot outlive its owner.

`Appearance` is the local typed placeholder for the sibling theme enum. Native asset loading is not part of this source: this module returns the exact source asset paths, and the eventual renderer must load them.
