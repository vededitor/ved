module gitjobdebugqueue

// Source-comment reference for rank 1108.
// Upstream: crates/project/src/git_store/job_debug_queue.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L71: Safe to unwrap: `index` was just found by `position()`, so it's in bounds.
