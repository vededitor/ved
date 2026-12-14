# Edit-file tool compiler and ownership notes

The unmodified compiler is built from V `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`; binary SHA256: `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. The authoritative pinned `doc/ownership.md` SHA256 is `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`. Aggregate ownership is inferred recursively; stale summaries suggesting otherwise do not apply.

## Measured lowerings

1. **Mutable owning replies across branch returns.** An initial implementation assigned a host reply into a mutable `Reply` and returned it from several branches. Normal execution emitted guarded duplicate string-free diagnostics; GCC AddressSanitizer identified a heap use-after-free during cleanup of a pending-construction continuation. `await_request` and `poll_receiver` now use immutable local owners in separate ordinary function scopes and clone outgoing replies. Pending requests, receivers and source continuation behavior are preserved. The complete suite subsequently passed ASan and the guarded-free gate.

2. **Direct assignment to owning fixture globals.** The compiler generated cleanup using unqualified C global names for direct global-array/string reassignment. The deterministic test state now uses one `Fixture` global with explicitly mutated fields. Production state does not use this form. Compiler source and generated C were not edited.

3. **Dynamic JSON map values.** V forbids taking addresses of map values outside `unsafe`, and `json2.Any` lacks a universal `.clone()` method. The decoder uses local recursive JSON cloning, checked field iteration and owned aggregate carriers for edit arrays. This avoids unsafe map pointers and owning map guards. Field lookup is linear in object field count; these records have two relevant fields.

## Established ownership patterns

Production operations use ordinary functions with explicit receivers. Drop methods are thin forwards to ordinary cleanup functions. Native Arc allocations release exactly once; their wrapper's callback service parents release afterward. Custom Drop explicitly clears descendants because it suppresses automatic descendant cleanup. The producer-side obligation for external unparented clones is documented in the adapter guide; retained parents are per wrapper, not shared-control-block metadata.

Owning optional values use presence flags or zero-or-one owner arrays. Outgoing fields are independently cloned rather than partially moved out of consumed aggregates. Public consumption and final native release are preserved at the cost of short-lived Arc increments and copies of paths, edit payloads and pending requests. Path decisions, edit order and scheduling order do not change.

The Rust outer Arc<Self> and its sole immutable Arc context field are represented by the retained `Tool` context owner; there is no other tool state whose identity can differ. Native sessions remain sibling resources and must own their sibling context/finalization guard. The task retains tool/input/event owners through both source awaits.

The explicit foreground future introduces no worker threads into GPUI operations. Its select leaf must preserve unbiased simultaneous-ready selection and leave the losing input unconsumed. Pending capture destruction precedes service release. Streaming-frame path/partial/full values are cleared before the sibling `run_session` await. Returned snapshots own their data and native leases rather than relying on incomplete returned-reference enforcement.

## Validation scope

The full build uses `-ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared`, followed by an `nm -a --defined-only` audit of every mapped function, macro/closure helper and derive helper. `_test.v` is compiled directly because the ownership compiler does not implement the ordinary test-runner command.

ASan uses GCC, `-gc none`, frame pointers, no PIE and `detect_leaks=0:halt_on_error=1`. Its script rejects both sanitizer failures and guarded duplicate-free messages, including diagnostics during an otherwise successful exit. Native acquisition/release counters and service-liveness assertions independently verify final release. This is not a general heap leak audit: the pinned standard library retains its documented GC allocation policy even when user code is ownership checked.

Six negative controls require the intended source file, line, diagnostic and every reported column, with no unrelated errors. The positive control executes valid clone/borrow/Arc-Weak usage and lets a context snapshot outlive its Tool. There are no suppressed diagnostics, unsafe workarounds, compiler patches or generated-C edits.
