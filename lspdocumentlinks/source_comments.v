module lspdocumentlinks

// Original production documentation retained with the translated APIs.

// Rust source line 75.
/// Mirror of [`crate::lsp_store::ResolvedHint`] for document links: callers

// Rust source line 76.
/// either get the resolved entry directly, an in-flight `Shared` task to await

// Rust source line 77.
/// (deduplicated across editors), or `None` when the cache no longer contains

// Rust source line 78.
/// a matching link.

// Rust source line 122.
/// `Some(..)` means the underlying state was actually refreshed; `None`

// Rust source line 123.
/// means the fetch was skipped or failed, and the caller should keep its

// Rust source line 124.
/// previous data.

// Rust source line 281.
// No `for_servers` filter is forwarded: unlike its siblings, `GetDocumentLinks`

// Rust source line 282.
// is answered from the host's own `fetch_document_links` cache with the full

// Rust source line 283.
// per-server map, to spare the LSP request (see collab's

// Rust source line 284.
// `test_lsp_document_links`), so filtering could not reduce the work anyway.

// Rust source line 355.
/// Returns the resolved state for a cached document link, deduplicating

// Rust source line 356.
/// in-flight `documentLink/resolve` requests across editors via a `Shared`

// Rust source line 357.
/// task stored on `DocumentLinksData`.

// Rust source line 358.
///

// Rust source line 359.
/// `link_id` is the [`DocumentLinkId`] stamped on the cached link by

// Rust source line 360.
/// [`Self::fetch_document_links`]; sibling links sharing the same buffer

// Rust source line 361.
/// range are disambiguated by it. `None` is returned when the cache no

// Rust source line 362.
/// longer holds a matching link (likely a version bump in between).

// Rust source line 426.
/// Builds the LSP/proto request task for a single unresolved link. Returns

// Rust source line 427.
/// a task that yields `None` when the resolve request cannot be issued

// Rust source line 428.
/// (no upstream capability, no local server, or no `resolveProvider`).
