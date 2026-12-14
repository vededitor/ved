# Reqwest client translation boundaries

This Apache-2.0 module translates all 14 production functions and all production comments in `crates/reqwest_client/src/reqwest_client.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`.

`ClientBuilder` preserves Rustls, connection/TCP/pool/HTTP2 keepalive settings, optional nanosecond-precision read timeout, User-Agent defaults, preconfigured TLS, proxy validation/fallback and NO_PROXY. Header validation precedes client creation. The User-Agent-only constructor leaves its exposed User-Agent absent, matching the source From conversion; the proxy constructor stores it. Returned proxy/header values are owned snapshots.

`Services` owns factory callback contexts and a shared, mutex-protected `RuntimeRegistry`. The host keeps one registry for its application lifetime. Clones share the source OnceLock behavior: prefer a current runtime, otherwise initialize one worker with all facilities enabled once. Final host teardown releases the cached runtime. Factory APIs supply missing reqwest/Tokio/proxy/TLS integration. Missing setup returns an adapter error; `new` retains its initialization panic. Callback contexts own Arc leases.

`StreamReader` takes its reader before polling, restores it on Pending, releases it once on EOF/error, reserves 4096 bytes and preserves spare capacity after a split. It zero-initializes spare bytes, uses the reader's reported count and rejects overreported counts before access. Invalid adapter counts return an error instead of Rust's advance_mut panic. Chunks own copied bytes instead of sharing BytesMut storage.

`send` consumes its request and retains client/runtime owners. It preserves method, URI, timeout, all headers and all three body kinds, mapping redirects to zero, the requested limit or 100. Transport headers use owned name/raw-byte pairs, retaining duplicates, multiple Set-Cookie values and non-UTF-8 HeaderValue bytes. Only builder defaults use a single-valued User-Agent map.

`SendTask.poll` is the executor boundary for the boxed future. Before polling it owns the unsent body. After spawn it owns a native pending request and abort-on-drop guard. Success, join/transport error and abandonment abort once and release the pending/request/client/runtime owners. Dropping an unpolled task releases its reader without spawning or aborting. The response owns its native status, version, complete headers and independent body reader. `Body.poll_read` implements the typed AsyncBody boundary.

`redact_error` preserves the exact unanchored, case-sensitive `key=[^&]+` rule on the raw query, including matches within `monkey=...`, unchanged empty values/encoded keys, and untouched fragments. Its returned URL/message own independent storage.

Every native response batch has a deferred deep drain/free, including allocated empty Pending batches, malformed batches with multiple responses and the emptied batch after a successful transfer. Both start-stage and poll-stage HttpError results pass through the same redaction path. Regressions verify every reader in a malformed batch is released and a failed start releases its consumed request reader without creating an abort guard.

Behavior tests cover configuration, proxy/header failures, shared/current runtimes, initialization cleanup, reader Pending/data/EOF/error transitions, initialized bytes and invalid counts, lazy spawn, duplicate/binary headers, redirect/timeout mapping, response ownership, cancellation and abort cleanup, and redaction boundaries. Native counters check exact releases for factory contexts, clients, runtimes, readers and pending requests. Imported fixtures verify reader moves, owned data, stream closure, configuration and redaction. Live network I/O requires host adapters; validation makes no network request.
