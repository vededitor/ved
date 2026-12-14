module tabularpreviewview

// Source-comment reference for rank 1372.
// Upstream: crates/tabular_data_preview/src/renderer/preview_view.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L13: Font size (rem size, buffer font override, ...) changed since the list was last
// L14: measured: existing rows and unmeasured-item height hints are now the wrong size.
// L15: Unlike `reset_with_uniform_height`, this preserves scroll position and keeps each
// L16: item's prior size as a hint rather than dropping straight to a fresh guess.
// L34: Settings stay reachable even before the table (and its own
// L35: header-embedded settings trigger) has anything to render.
