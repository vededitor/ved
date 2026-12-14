module fuzzystrings

// Source-comment reference for rank 1190.
// Upstream: crates/fuzzy/src/strings.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L85: Gets the byte length of the utf-8 character at a byte offset. If the index is out of range
// L86: or not on a utf-8 boundary then None is returned.
