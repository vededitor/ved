# Image cache elements and retain-all cache (rank 944)

The port retains dynamic cache dispatch, child extension/style refinement,
layout/paint cache scopes, prepaint ordering, pending-versus-result distinctions,
subscription-aware image use, hash-only cache keys, removal, clearing, counts
and final-release unloading. Despite the original documentation's LRU wording,
the original implementation retains all entries; the port does the same.

`CachedLoad` is the typed sibling asynchronous asset-cache boundary. Its callbacks
return an owned optional success/error result, preserve shared image ownership,
subscribe the supplied current view, and cancel/release the task on destruction.
`AppApi` supplies actual loading, source hashing and removal from windows. It
owns a native context until the last app/cache/window clone is released. Unload
callbacks run before cache entries are discarded: remove/clear specify the
current window and final cache destruction specifies all windows.

`AnyImageCache` consumes a concrete cache implementing `load` and idempotent
`drop`, and stores it in
an Arc-owned typed allocation. Its erased load/release functions are paired at
construction. The retain-all implementation uses an ordered entry array keyed
by the injected source hash; it preserves the original hash-key collision
semantics while avoiding copies of unique load handles. Entity updates are
confined to GPUI's UI thread, and no pointer or mutable cache borrow escapes.

`Window` is the typed cache-scope and element-state adapter. `retain_all` reuses
the same entry for an element id. `entity_provider` returns another shared owner
of a supplied cache. `ElementBackend` implements missing layout/drawing calls;
all scope setup/restoration and child iteration execute locally. Native code
must call the documented idempotent `drop` methods when storing values in
foreign containers. Tests verify cancellation, image release, unload ordering,
hash reuse, scope restoration and an independently implemented dynamic cache.
