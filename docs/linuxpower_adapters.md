# Linux power profile monitor (rank 987)

Pinned source: `crates/gpui_linux/src/linux/power.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (Apache-2.0).

The two production functions map profile names and run the monitor. Both modern UPower and legacy hadess proxies are created in source order, with property caching disabled. Their property and owner streams are all subscribed before the first read. A successful modern query wins even when its profile is unknown; a failed query permits the legacy fallback. Equal modes are suppressed. Ending every stream reports Unknown even if it was already the current mode, then returns the source error. Callback errors stop the loop.

`Connection` is the native D-Bus boundary. Constructors return unique resource identifiers, `next_change` must wait on the actual merged streams, and each successful resource is released exactly once in reverse creation order on every exit. `Observer` borrows the callback state exclusively. `MissingConnection` returns explicit errors before acquiring resources. This module does not fabricate native notifications or implement D-Bus itself.

The V monitor owns its proxy/stream identifier arrays and service strings. Read-only parameters use references; connection and callback updates use mutable borrows. The original six production comment tokens are retained in `source_comments.v` and mapped in the translation JSON. Rust's inline integration tests are outside production scope.

Focused tests cover service preference, restarts, unknown names, duplicate suppression, subscription ordering, closed streams, callback failures and release order. Imported positive and rejected move controls use the same ownership compiler. Validation is recorded in `docs/top1000_tail20_linuxpower_validation.json`.
