# LSP code-lens cache ownership translation

Rank 567 is translated from the pinned Rust `lsp_store/code_lens.rs`.
All ten production functions have primary mappings. Test-only helpers are excluded.

Within one buffer version the cache keeps monotonic per-action identifiers, server-specific entries and
fetched-server sets. Vector-clock `changed_since` comparisons retain the source's
partial ordering. Fetch tickets retain buffer owners with `sync.arc.Arc`, share
one request identity among repeated callers, record the 30 ms debounce, and reject
out-of-order completion. A refresh removes matching cache and resolve entries.
The pinned latest_lsp_data boundary resets cache contents, fetched-server and
resolve state, and per-action IDs on a newer buffer version. Complete owning
LspActionPayload values preserve commands, arguments and extension fields across
fetch and resolution; resolution replaces that whole payload while keeping the
wrapper range and server ID.

Successful partial remote responses survive other servers' conversion errors;
an all-error response fails. Resolves are keyed by server and opaque action ID,
so equal ranges and identical private data remain distinct. Project aggregation
uses containment, resolves outstanding actions and restores server emission order.

`Host` declares missing GPUI scheduling, buffer/server capability queries,
local/proto request dispatch, downstream notifications and native timeout handling.
`fetch_code_lenses` creates a shared, owning deferred request; `finish_fetch`
commits its completion. `code_lens_actions` drives these stages through a host.
The embedding scheduler owns any active native I/O while executing that host call.
Ranges are snapshot-normalized anchor positions supplied by the buffer adapter.
The module does not manufacture a native GPUI executor or LSP server.

Cache readers return independent action snapshots. Immutable helper receivers
clone optional shared owners before a mutable cache operation, preventing a read
from consuming the cached task. Tests include repeated reads, vector-clock
concurrency, stale completion, per-server eviction, same-range resolve routing,
native/proto control flow and positive/negative ownership controls. Fetch and
resolve deduplication checks assert exact Arc counts before and after cache
removal, and a scoped fetch verifies that all retained buffer owners are released.
