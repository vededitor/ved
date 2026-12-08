# LSP folding ranges

This is the production port of `crates/project/src/lsp_store/folding_ranges.rs`.
It implements per-buffer/per-server caches, vector-version comparisons,
missing-server queries, concurrent request deduplication, the 30 ms debounce,
refresh propagation and fetch-ID guards against stale completion.

The returned task owns a shared future state containing the pending job and a
strong buffer handle. The cache retains the same shared state for deduplication.
The executor receives a weak registration and invokes `execute_fetch`; dropping
the last task/cache owner cancels its native scheduler token and destroys its
pending job. `await_task` retains the owner across the host's wait and returns an
independent result. Failure yields an empty public result as the Rust
`unwrap_or_default` does. Shared state mutation belongs to the serialized GPUI
context executor, rather than arbitrary concurrent callers.

Missing GPUI scheduling, context updates, buffer snapshots, RPC transport and
LSP response codecs are typed host operations. The V code starts all remote
response decoders before awaiting their results, logs failed responses, keeps
partial successes, and rejects an all-error batch. A snapshot supplies the exact
anchor ordering from the text subsystem. A remote query narrows its server filter
only for a singleton set; local requests retain the full optional set.

Behavior checks include cache hits, shared in-flight work, new/removed/unknown
servers, version changes, stale completion, replacement of older cached data,
vector-clock partial order, pending cancellation and buffer destruction,
downstream errors, RPC capability/availability failures and partial/all-error
remote batches. Source comments and function mappings are in the matching
comment archive and translation map.
