module pickerpersistence

// Source-comment reference for rank 1292.
// Upstream: crates/picker/src/persistence.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L28: Must be written after the shape or loading can break
// L29: if this future is ever cancelled.
// L39: Persist the last-used preview layout without touching the stored shape.
// L40:
// L41: Changing the preview position (e.g. right/below/hidden) without resizing
// L42: must still be remembered, so this is called whenever the layout changes.
// L125: A resized picker for persisting its size. All values are stored as fractions
// L126: of the viewport so they remain meaningful across window sizes.
// L129: relative fraction of viewport
// L130: relative fraction of viewport
// L131: relative fraction of viewport
