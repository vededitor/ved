# Linux sandbox policy translation

Primary source: `crates/sandbox_linux/src/policy.rs`, rank 260 in `top400.txt`,
revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 63 production functions
and 124 comments are recorded in `linuxsandboxpolicy_translation.json`.

## Local behavior

The module implements policy/rule constructors, consuming rule builders, domain
normalization and matching, strict address/CIDR parsing and masks, address classes,
destination and port parsing, filesystem glob construction and matching, matching
state equivalence, rule precedence, DNS name verdicts, UDP relay-port selection,
permission widening, and conversion to serializable wire data.

Path lookups validate the complete byte path before allowing an early prefix
match. A fixed 32-component cache and a borrowed streaming fallback preserve
unbounded deep paths and byte-oriented glob semantics. Interior Unix `.`
components are normalized as Rust `Path::components` does; leading relative `.`
and every `..` component reject the lookup. Relative normal components and empty
paths retain the original implementation's behavior. Pattern construction still
requires an absolute pattern and rejects `.`/`..` and embedded `**`.

## Ownership and missing-module boundaries

| Rust contract | V representation |
|---|---|
| Owned `String`, path, vectors and rules | Consuming value parameters and owned V strings/arrays; explicit clones for independent copies |
| `&str`, `&Path`, borrowed component iterators | Reference parameters and explicit apostrophe lifetimes on pattern views and byte views |
| `Arc<dyn Fn(...) + Send + Sync>` | Actual `sync.arc.Arc[NativeHandler]`, retaining callback identity and destroying the native capture after the final owner |
| Optional `Access::Ask` payload | Access discriminant with a zero-or-one owning handler vector; filesystem access opinions are zero-or-one owned vectors |
| Imported `Responder` | Owned native token with required send and abandon callbacks; send consumes the token, while an unanswered token invokes native denial/cleanup |
| Imported handler registration closure | Required mutable `HandlerRegistry.register(&Handler)` interface, called for each Ask conversion in source order |
| `std::net::IpAddr` parsing | libc `inet_pton` for numeric addresses only; embedded NUL is rejected before FFI; masking, formatting and classification remain local |

Native handler callbacks must uphold the source's thread-safety and prompt-return
requirements. Native integrations supply process/request delivery, response
transport, registry retention, and serializer implementations. This policy module
does not install a sandbox or provide a default native implementation that silently
allows access. Missing integrations have explicit required contracts.

The custom Arc payload releases its native capture exactly once. Callback and
responder fixtures assert release/response counts and weak-reference expiration.
Consuming string conversions use borrowed copy helpers followed by explicit
owner destruction so owned aggregate fields cannot escape with freed storage.
Domain validation borrows the normalized owner without making a conditional
alias of that owning string.

## Validation

Run from the repository root after `bash scripts/update_v.sh`:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch6.py --module linuxsandboxpolicy
```

The driver uses `-ownership -gc none -no-skip-unused` for the production library,
runs the behavior tests, and checks positive and negative ownership controls.
Behavior checks include an independent recursive glob oracle, equivalence with
the state-based path matcher, paths up to 256 components, invalid UTF-8 paths,
protocol/port/address boundaries, last-opinion precedence, capped sorted UDP
ports, handler registration order, and native resource lifetime assertions.

The full Rust comment corpus is retained in `source_comments.v`; the mapping
preserves exact source line references for review against the pinned source.

The path cursor advances by copied scalar/fixed-array state and borrows the path
only while examining components. Returning a new cursor avoids upstream mutable
receiver escape analysis promoting cursors to heap allocations. A linker-wrapped
malloc/calloc/realloc test measures zero allocations across the source's shallow
and deep path query cases. Explicit idempotent Drop methods on pattern owners
release their storage and make the borrowed pattern-string escape fixture reject.
The final 17 behavior groups also pass AddressSanitizer with leak detection
disabled; that sanitizer run is a memory-access check, not a claim of zero leaks
in imported runtime code.
