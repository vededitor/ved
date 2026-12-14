# Project semantic-token ownership translation

`projectsemantics` translates rank 286,
`crates/project/src/lsp_store/semantic_tokens.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` (source blob
`2bb3b00540b147c5a5b5a365d133992820903c18`). Its source map covers all 26
production functions and 40 comment tokens. The two individually test-gated
inspection helpers and inline tests are excluded. Exact original comments
remain in `source_comments.v`; behavioral comments also accompany the V code.

This source is distinct from the previously translated editor-side
`crates/editor/src/semantic_tokens.rs`. The existing `semantictokens` module
provides the complete imported settings-rule records. The project cache,
request selection, stylizer construction, decoding and conversion algorithms
in this source are implemented here.

## Local behavior

The module implements configuration invalidation, lazy server/language
stylizers, dynamic-provider legend selection, shared per-buffer token queries,
server refreshes, full/delta requests, concurrent response collection, raw
updates, UTF-16 conversion, token iteration, and server/all-server eviction.

Queries distinguish an authoritative empty local server set from an unknown
empty guest set. They consume pending refreshes, remove disappeared servers,
record fetched servers separately from servers that returned tokens, and reuse
a shared task only while its version covers the queried version. Eviction
advances the generation so an older fetch cannot repopulate the cache. Buffer
version resets retain raw tokens and result IDs, matching the imported
`BufferLspData::reset_for_newer_buffer_version` helper.

One missing/refreshed server produces a targeted request; multiple servers
produce an unfiltered request. Refreshes requiring only a rebuild avoid a
network request. A targeted fetch sending no requests preserves other cached
servers. An absent unfiltered response evicts tokens; an actual empty response
map retains previous raw tokens. Stale results are ignored when updating the
cache, but still produce a rendering result from its current contents.

Local requests use a prior result ID only when the server supports deltas.
Remote fetches check capability, request the upstream project with its timeout,
upgrade the weak store, convert every server response, and retain successes
while logging individual failures. Transport failure or absent remote payload
produces an actual empty response map, matching the source's flatten/default
sequence. Requests start together and every pending response is polled on each
pass, preserving `join_all` concurrency.

Provider legends preserve reverse registration order, selector matching,
initial-capability fallback, and separate local/guest paths. A guest lacking a
selector context refuses to guess a filtered provider. Present initial
capabilities without a provider differ from absent initial capabilities.
Options and registration-options providers expose the same legend projection.

Stylizers concatenate global, language, and default rules, reverse the complete
sequence, then filter by optional token type. Every imported rule field is
retained, including modifiers, colors, decorations, weight and style. Names
and rules expose borrowed views. Unknown modifier bits are ignored. Duplicate modifier names retain the last bit-mask value, as HashMap collection
does. Modifier names use deterministic first-appearance legend order; the Rust
HashMap does not specify iteration order.

Raw edits apply sequentially, clamping start and deletion end. The five-u32
iterator ignores incomplete suffixes and reconstructs line/start coordinates
from deltas. Conversion clips starting UTF-16 points left, computes ends in
UTF-16 units, rejects backwards/overlapping ranges, updates the last end, then
skips zero-width tokens. Native anchors preserve the buffer identity. Every
nonempty 5,000-token chunk yields, including the final nonempty chunk. Empty
per-server results remain present in the returned map.

## Required imported contracts

| Contract | Required native behavior |
| --- | --- |
| Settings methods | Supply current global/default/language rules and default semantic-token mode. Language-rule arrays are zero-or-one optional values. Complete rule records use the existing translated settings projection. |
| Buffer methods | Supply native entity identity, complete vector clocks, and immutable text snapshots. Other store updates follow the same version/reset policy. |
| Server/request methods | Perform full/delta capability probes, filtered local requests, upstream capability checks, timeout-aware upstream requests, and typed remote response conversion. |
| `schedule` | Own and schedule the shared query task on the native entity executor. Poll until completion/cancellation and register wakeups for pending I/O. Scheduling occurs after the shared cache entry exists. |
| `background_spawn` | Own the supplied local `ConversionJob` and run it on the native background executor. Yield after each false poll result. Return tokens only after completion. Scheduling is imported; the complete conversion algorithm remains local V code. |
| `context_update` | Enter the native application context and report an unavailable context before updating the cache. Native UI/context work follows the original executor/thread contract. |
| Legend methods | Snapshot the relevant local/remote capabilities and registrations in original order, construct selector contexts with the original adapter and unknown-path semantics, and execute the imported selector matcher. |
| Refresh methods | Emit the local event, generate the next wire request ID, and send the downstream envelope with project/server identity. Log send errors without undoing local invalidation. |
| `TextApi` | Implement rope clipping and UTF-16/byte conversions against one immutable snapshot; construct inside-biased anchor ranges containing a buffer ID. |
| `NativeResource` | Retain complete native buffer/client/selector/context/response objects and release their final owners. Identity is an observation helper, not the ownership representation. |

Optional native record arrays contain zero or one value. Required interfaces
have no production no-op/default-success implementations. Concrete native
resource/future types implement `Owned, Drop`; a same-named method on a
copy-only type does not activate V destruction. Pending futures register
executor wakeups, and dropping a future cancels/releases native work. Callbacks
must not synchronously reenter a store update while its write guard is held.
Entry operations follow GPUI entity-executor serialization. Internal locks
protect shared state and its borrowed views.

## Ownership

`SharedCell` owns state and a native read/write lock in an actual Arc. Guards
retain the owner, unlock once, and tie returned references to explicit
lifetimes. Small unsafe mutation blocks run only under live write guards.
Query tasks retain the buffer and capture the store weakly, so retaining a
shared task in the cache does not form a strong cycle. Remote fetches retain
their upgraded store until all response conversions complete.

`ServerTokens` uses actual Arc storage. Delta updates make a private updated
copy, preserving older raw snapshots; this implements `Arc::make_mut`
semantics even where a unique-owner optimization was possible. `TokenSlice`
uses actual Arc-backed immutable output slices. Shared results clone these
handles; shared failures retain an Arc containing the complete V `IError`.
Native owners and text snapshots also have explicit Arc clone/drop operations.

The five-u32 iterator and stylizer views carry apostrophe lifetimes. Fixtures
reject an escaping server-token view and reuse of a moved owner, and exercise
the positive iterator/COW API. As with the current compiler's mutable iterator
aggregate behavior observed in `editormovement`, this gate does not claim
exhaustive iterator-escape rejection. Borrowed-view owners remain alive for
their declared lifetime.

Explicit scoped cleanup covers current compiler gaps for owned native
projection arrays and intermediate polled results. Tests check final native
release, Arc counts, weak-store expiration, remote keepalive duration, and
completion/cancellation lifetimes.

## Validation

The source audit covers 26 functions and 40 comments. Fourteen behavior groups
cover rule/legend selection; COW edits and iteration; UTF-16, overlap and chunk
conversion; cache reuse; stale versions/generations; refresh/shrink/grow;
absent versus empty responses; remote joins/errors; weak ownership and shared
errors; and refresh events/wire messages.

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch6.py --module projectsemantics
```

The gate uses unmodified current upstream V with `-ownership`, `-gc none`,
and `-no-skip-unused` for production. The receipt at
`build/top400_batch6/projectsemantics/validation.json` records the compiler
revision and each result. Native GPUI, LSP transport, settings, selector and
rope adapters remain required integration work; these local checks do not
claim a connected complete Zed application.

Validation completed with clean V `0.5.2 1bb7dc1` at revision
`1bb7dc1e0159a18ec032dca0f11efe6f75504382`. All fourteen groups also passed
AddressSanitizer with `detect_leaks=0:abort_on_error=1`; exact native destruction
and shared-owner assertions remained enabled.
