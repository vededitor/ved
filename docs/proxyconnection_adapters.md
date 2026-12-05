# Proxy connection translation and native adapters

`proxyconnection` translates all production declarations in `crates/http_proxy/src/proxy/connection.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (rank 352, blob `f2a428c60825243786c8fbcf188417c42ba3160e`). The test-only suffix is excluded from the ranking's production scope. The source map records every production function/trait declaration and every production comment; the comments also appear beside the translated code.

## Preserved behavior

Both CONNECT and HTTP forward requests pass through the same policy, route, connection, and pump logic. HTTP absolute-form requests are rewritten to origin form and proxy-specific headers are removed. Origin-form headers remain byte-for-byte unchanged. Header parsing keeps the original 64-request-header and 16-response-header parser capacities, delimiter overlap scanning, 64 KiB cap, initial body/tunnel bytes, and timeout ordering. Host authority parsing, default ports, bracketed addresses, host normalization, and malformed-request errors follow the source.

The allowlist check, pinned address selection, upstream bypass decision, CONNECT authentication, replay order, denial response, event order, and byte counts are implemented here. Direct connections consume only the addresses returned by the pinned-host adapter; upstream destinations are resolved by the upstream proxy. Each direction of the pump uses a separate duplicated native descriptor, a 64 KiB buffer, partial-write handling, byte counts after successful whole-chunk writes, and write-half shutdown at termination. The outgoing direction runs in a native thread with the original name and 128 KiB stack; the incoming direction runs in the caller and joins the outgoing thread. Errors and panic fallback match the source.

## Required native contracts

These interfaces are typed integration boundaries for sibling crates and operating-system facilities that are absent from this repository. The production module supplies no successful dummy implementation.

| Boundary | Required behavior |
|---|---|
| `NativeSocket` | Own one TCP or Unix descriptor. `duplicate` must duplicate the native descriptor with the same socket state, equivalent to Rust `try_clone`; it must not return an alias with independent close ownership. Reads and writes report native byte counts/errors, timeout changes affect the shared socket, shutdown supports read/write/both, and `drop` closes the owned descriptor exactly once. |
| `NativeJoin` / `Host.spawn_pump` | Transfer the entire `PumpJob` into the outgoing native thread. Start it concurrently with the caller; retain its owned sockets through execution. On spawn failure, destroy the rejected job. `wait` joins and returns the outgoing count or the native panic/join error. Destroying the join handle releases/detaches the join resource without destroying a still-running thread's captures. |
| `Host.parse_request` / `parse_response` | Match the pinned `httparse` parser, with the supplied fixed header capacity. Return owned snapshots of method, target, version, status, reason, and raw header values, retaining parser completion/errors. No returned slices may reference the input after return. |
| `Host.parse_url` | Match pinned Rust `url::Url`, including schemes, host normalization/IDNA, IPv6 formatting, path/query separation, explicit versus default ports, and parse errors. Return an owned `Url` snapshot. |
| `Host.is_ip` | Perform only Rust-compatible `IpAddr` literal parsing. It must never perform DNS resolution. |
| Allowlist and pinned host methods | Reuse the sibling allowlist and `PinnedHost::resolve` semantics. Return the vetted addresses, forbidden host, or resolution error without performing an additional unchecked resolution when dialing. |
| Upstream helpers | Match sibling bypass and redacted display rules. Resolve only the configured upstream host, and connect to the supplied address with the original 30-second per-attempt timeout. |
| Denial text helpers | Match sibling `DenyReason::human_explanation` and `proxy_status_error`. The translated code sanitizes only the quoted header details; it preserves the explanatory body. |
| Event sender | An owned unbounded sender handle. `send_event` consumes its event; a disconnected receiver returns an error, which this module intentionally ignores. |
| Clock/logging | A monotonic nanosecond clock and native debug/warning logs. Milliseconds are derived after subtracting clock readings, preserving sub-millisecond boundaries. |

`RuntimeState` owns actual `sync.arc.Arc` handles for policy and event resources. `handle` consumes its runtime owner and client stream. `Stream` and `PumpJoin` have deterministic Drop implementations, and `PumpJob.run` consumes the job and its socket captures. These are checked ownership transfers; integer native IDs are only borrowed while their corresponding actual owner remains alive. The native interfaces must obey the ownership and concurrency contracts above.

## Validation

The batch gate uses unmodified V revision `03b6396996becea6f8a2d9fbce698aa978dcd54c` with `-ownership -nocache -W -no-skip-unused -gc none -cc gcc -no-parallel`. Its full production build instantiates every declaration. Fifteen behavior groups cover header boundaries/caps, authority parsing, rewriting, policies/routing, connect attempts, upstream authentication and replay, denial sanitization, pump counts, descriptor cleanup on clone/spawn errors, full CONNECT and HTTP pipelines, closed event receivers, and write failure/half-close handling. Deterministic native socket mocks count every live descriptor and reproduce partial writes; the production thread boundary remains required.

Two negative fixtures exercise the real public `Stream`/`copy_one_way` APIs: a moved stream cannot be reused and a stream cannot be transferred while a live borrow still refers to it. A positive fixture verifies that a native descriptor duplicate is an independently usable owner while the original remains live. Behavioral tests also run under AddressSanitizer and UndefinedBehaviorSanitizer with leak detection disabled for V's standard-library allocations. The final shared validation receipt is `docs/top400_after300_batch4_validation.json`.
