# LSP document-link cache ownership translation

Rank 570 is translated from the pinned Rust `lsp_store/document_links.rs`.
All eleven production functions have primary mappings; test-only cache access is
outside the Rust production inventory.

Vector-clock versions, per-server caches, fetched-server sets, link IDs monotonic
within one buffer version,
shared fetch identities and shared resolve identities preserve the source state
machine. A newer buffer version applies the pinned latest_lsp_data reset, dropping
old caches and resolves and restarting per-link IDs at zero. New fetches clear prior resolution tickets; concurrent or stale versions
cannot overwrite a newer cache. The public fetch operation converts internal
request failures to None after discarding the failed shared task, retaining the
Rust caller-facing Option behavior. A failed or unsupported resolution marks the
existing entry resolved, avoiding repeated hover requests. Resolved targets and
private data replace earlier values; an absent tooltip preserves the old tooltip.
The original range remains attached to the cached link.

`Host` is the typed boundary for GPUI scheduling, native/proto LSP requests,
capability checks, serialization and anchor-to-UTF16 conversion. Remote fetches
always request the host's whole document-link cache and do not forward a server
filter. Deferred tickets retain immutable buffer snapshots through actual Arc
owners. The host owns active native I/O while driving a request; this module
provides the request and completion stages without creating a GPUI runtime.
The explicit `Maybe[T]` wrapper preserves `Result<Option<T>>` since V rejects
stacked `!?T` return syntax.

Tests cover repeated fetch and resolve reads, optional-field update rules, failed
resolve finalization, stale and concurrent versions, selective refresh, remote
filter policy and serialization failure context. Imported ownership controls
check moves and rejection of escaped borrows from a local Arc. Fetch and resolve
deduplication checks assert exact shared-owner counts; scoped request destruction
must release the buffer owner retained by the pending cache.
