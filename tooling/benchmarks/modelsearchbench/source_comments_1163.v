module modelsearchbench

// Source-comment reference for rank 1163.
// Upstream: crates/agent_ui_benchmarks/benches/model_search.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L8: Compile the production search without pulling in the rest of agent_ui.
// L150: bench_task drops its output after timing, so validation doesn't inflate latency.
