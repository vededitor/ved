module lspcodelens

// Original production documentation retained with the translated APIs.

// Rust source line 28.
/// Opaque per-action identifier issued by [`LspStore`] at fetch time.

// Rust source line 29.
///

// Rust source line 30.
/// LSP `CodeLens.data` is the server's private payload for resolve

// Rust source line 31.
/// round-trips, so we can't use it (or anything derived from it) to

// Rust source line 32.
/// disambiguate sibling lenses that share the same buffer `range`

// Rust source line 33.
/// (TypeScript's references + implementations is the canonical case).

// Rust source line 34.
/// We tag every cached action with this id and require it back on resolve

// Rust source line 35.
/// so each lens routes to its own request and slot.

// Rust source line 36.
///

// Rust source line 37.
/// Ids are issued in fetch order; sorting by id reproduces server-emit

// Rust source line 38.
/// order, which is how callers recover a stable render order without

// Rust source line 39.
/// paying for an ordered map.

// Rust source line 117.
/// Fetches all code lenses for the buffer, each tagged with the

// Rust source line 118.
/// [`CodeLensActionId`] that callers must pass back to

// Rust source line 119.
/// [`Self::resolve_code_lens`]. Resolution is the caller's job.

// Rust source line 350.
/// Resolves a single code lens via `codeLens/resolve`, identified by

// Rust source line 351.
/// the [`CodeLensActionId`] returned from [`Self::code_lens_actions`].

// Rust source line 352.
/// The returned task is shared and cached on [`CodeLensData::resolving`]

// Rust source line 353.
/// keyed by `(server, lens_id)`, so concurrent callers awaiting the

// Rust source line 354.
/// same lens only drive a single LSP request.

// Rust source line 355.
///

// Rust source line 356.
/// `None` is yielded when the lens cannot be resolved (id no longer

// Rust source line 357.
/// cached, server gone, no `resolveProvider`, request failure, etc.).

// Rust source line 358.
/// On success, the cached entry is updated in place before the

// Rust source line 359.
/// `(id, resolved_action)` pair is returned.

// Rust source line 360.
///

// Rust source line 361.
/// All visibility / batching policy lives in the caller. Remote (proto)

// Rust source line 362.
/// resolves are forwarded to the host via [`Self::resolve_code_action`].
