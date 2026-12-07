# Painting example adapters

All source-local path generation, benchmark generation, pointer callbacks, dashed line toggling, rendering order, and application startup conditions are translated. `RenderSnapshot` owns the cloned geometry captured by Rust's rendering closure. Immutable rendering borrows the viewer; mutations use V `mut`; consuming a viewer moves its path collections.

GPUI drawing and widget composition are typed data adapters: the renderer receives background quads before paths, styles, button actions, and pointer-event methods. `PathCommand.external_rust_logo` requests lyon_extra's externally implemented Rust-logo geometry with the original translation and scaling. Native path tessellation is intentionally delegated to that missing external module. `Application` records the native font loader/window lifecycle boundary, including early font failure, web initialization, focus, activation, and quit-on-close registration.
