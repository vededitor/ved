# Protocol core translation

Rank 339 translates `crates/proto/src/proto.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`f7c59fd5df1e90320c8b9a3c9049021bdb9fa43f`. All ten production function bodies
and both production comments are mapped. The trailing Rust test module is
excluded; the V suite exercises the production behavior independently.

## Macro bindings and generated dependencies

`generate_catalog.py` verifies the pinned source blob and translates every
macro argument into checked V metadata: **398 messages**, **223 request/response
pairs**, **21 LSP request/response/deduplication bindings**, and **206 entity
bindings**. It also records the exact LSP query names and write permissions.
The source's foreground exception for `ToggleLspLogs` is preserved. Runtime
lookup uses generated matches rather than constructing the complete catalogue.
`catalog.json` makes all bindings reviewable; the generator needs only the
pinned `proto.rs` file. `source_comments.v` preserves the original comments.

The Rust file imports generated protobuf structs through `include!`, and
imports the macro and typed-envelope modules. Those imported schemas are
represented by a typed `MessageKind`, an immutable owned `MessageBody`, and
required native `EnvelopeCodec` methods. The codec must decode/validate the
actual protobuf payload, populate its exact kind and entity/LSP fields, append
encoded bytes to the supplied buffer, and report the generated message's
encoded length. There is no successful fallback codec in production. Raw
payload bytes retain fields the local functions do not inspect.

Local macro behavior is implemented: payloads move into/out of envelopes,
wrong-variant extraction returns none, typed dispatch preserves sender and
message metadata and rejects missing/unregistered payloads, entity bindings
select project/channel IDs, and LSP bindings carry buffer IDs, versions,
response types, cancellation policy and permissions. V uses checked kind tags
for the source's generated associated types; invalid pairings are rejected.
The native generated-schema implementation remains an integration boundary.

## Local value and chunking behavior

Timestamp conversion normalizes nanoseconds exactly as `Duration::new`, rejects
duration overflow, delegates platform-specific checked epoch addition, and
panics on failure as the source unwrap does. Pre-epoch system times convert to
the zero timestamp. `SystemTimeAdapter` supplies canonical native time values
and bounds. `Uint128` uses two 64-bit halves; nonce conversion preserves every
bit without a floating-point conversion. Peer packing, ordering and display
are small adapters from the pinned typed-envelope sibling.

Worktree and repository iterators consume their input messages. Production
chunks use the source limit of 256; explicit test-support constructors use two.
Updated and removed lists each have their own limit. Worktree repository
updates preserve the source's two independent status limits before saturating
the shared budget, including empty repository records. Removed repositories
appear only in the final worktree chunk. Empty worktree updates still emit one
chunk, retaining the input's last-update condition.

Repository updates always end with the extra empty-status chunk. Only that
chunk carries branch lists and branch-list errors, and it always has
`is_last_update = true`. All other generated repository fields are preserved
and cloned into each chunk. Imported nested Git status payloads retain their
complete encoded representation. V arrays transfer entries through owning
`pop_left` operations; this preserves order and ownership, although shifting
array storage costs more than Rust's `IntoIter` for large inputs.

## Ownership

Requests, envelopes and iterators own their input payloads. Mutable iterator
receivers borrow their state while returning independently owned chunks.
Strings and metadata clones have independent storage. Immutable protobuf
payload bodies use real `sync.arc.Arc` owners. This shares immutable imported
payload data where Rust clones a generated struct; mutation requires a new
payload value. A `BufferVersionView` retains that allocation, and its `get()`
returns an explicit lifetime-bound borrow. The view can safely outlive the
source payload. Envelope extraction and typed dispatch explicitly destroy
consumed containers, including wrong-variant and empty exits.

## Validation

The complete-declaration build uses unmodified V
`03b6396996becea6f8a2d9fbce698aa978dcd54c`, explicit `v_ownership`, with
`-ownership -nocache -W -no-skip-unused -gc none -cc gcc -no-parallel`.
Thirteen behavior groups cover conversion boundaries, every catalogue entry,
priority/deduplication/permission exceptions, retained and moved ownership,
codec append/error propagation, empty and multi-chunk updates, independent
limits, saturating budgets and final branch metadata.

Three negative fixtures target actual consuming update/payload APIs and an
escaping public version-view borrow; a positive fixture checks retained views,
copyable numeric values and owned iterator output. The fourth-batch execution
receipt records the final production, behavior, sanitizer and ownership results.
Live generated protobuf integration and platform time bindings require native
implementations of the stated contracts.
