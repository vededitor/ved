module lspinlayhints

// Original Rust production comments, with exact source-line attribution.
// Rust line 52
/// A logic to apply when querying for new inlay hints and deciding what to do with the old entries in the cache in case of conflicts.
// Rust line 55
/// Language servers reset hints via <a href="https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#workspace_inlayHint_refresh">request</a>.
// Rust line 56
/// Demands to re-query all inlay hints needed and invalidate all cached entries, but does not require instant update with invalidation.
// Rust line 57
///
// Rust line 58
/// Despite nothing forbids language server from sending this request on every edit, it is expected to be sent only when certain internal server state update, invisible for the editor otherwise.
// Rust line 60
/// Multibuffer excerpt(s) and/or singleton buffer(s) were edited at least on one place.
// Rust line 61
/// Neither editor nor LSP is able to tell which open file hints' are not affected, so all of them have to be invalidated, re-queried and do that fast enough to avoid being slow, but also debounce to avoid loading hints on every fast keystroke sequence.
// Rust line 63
/// A new file got opened/new excerpt was added to a multibuffer/a [multi]buffer was scrolled to a new position.
// Rust line 64
/// No invalidation should be done at all, all new hints are added to the cache.
// Rust line 65
///
// Rust line 66
/// A special case is the editor toggles and settings change:
// Rust line 67
/// in addition to LSP capabilities, Zed allows omitting certain hint kinds (defined by the corresponding LSP part: type/parameter/other) and toggling hints.
// Rust line 68
/// This does not lead to cache invalidation, but would require cache usage for determining which hints are not displayed and issuing an update to inlays on the screen.
// Rust line 185
/// A server finishing a long-running operation may have produced new hints without
// Rust line 186
/// requesting an explicit refresh, but servers like rust-analyzer report work (e.g.
// Rust line 187
/// flycheck) after every save: refresh at most once per server until the buffer
// Rust line 188
/// changes. Explicit refresh requests also count against this limit, as they make a
// Rust line 189
/// subsequent work-end refresh redundant.
// Rust line 217
// A response always covers the entire chunk, so it supersedes the server's previously
// Rust line 218
// cached hints for this chunk: a concurrent fetch for the same chunk and server
// Rust line 219
// (e.g. a server refresh arriving mid-fetch) would otherwise append the same hints
// Rust line 220
// again under fresh ids, duplicating them.
// Rust line 252
/// Consumes a pending refresh for the given server, if any, invalidating its cached
// Rust line 253
/// hints: only the first query after [`LspStore::refresh_inlay_hints`] invalidates,
// Rust line 254
/// while concurrent queriers share the re-fetch it has started.
// Rust line 369
/// Marks the server's inlay hints as refresh-pending in every buffer, to be
// Rust line 370
/// invalidated by the next query, and notifies the observers.
// Rust line 400
/// Same as [`Self::mark_inlay_hints_refresh_pending`], but rate-limited per server
// Rust line 401
/// via [`BufferInlayHints::mark_refresh_pending_on_work_end`].
