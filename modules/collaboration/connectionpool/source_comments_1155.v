module connectionpool

// Source-comment reference for rank 1155.
// Upstream: crates/collab/src/rpc/connection_pool.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L33: v0.204.1 was the first version after the auto-update bug.
// L34: We reject any clients older than that to hope we can persuade them to upgrade.
