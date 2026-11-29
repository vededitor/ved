# Multi-buffer translation and native adapter contracts

The rank-27 source is `crates/multi_buffer/src/multi_buffer.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The fetched file is 315,775 bytes and
8,564 lines, SHA-256
`3d16e03b46f1534ed0c308d7797935f203a3ccb00aae272779eadd949f0e7a3f`.
The inventory covers the entire file, including the production cursor, iterator,
coordinate-conversion and debug implementations after test-support blocks.
There are **413 production function bodies, eight trait declarations, and
eleven excluded test-support helper functions**. All 187 source comments are
retained exactly in the comment ledger and `source_comments.v`.

## Local implementation

`multibuffer` executes the source's excerpt ordering, range merging, buffer edit
partitioning, adjacent/overlapping edit coalescing, selection routing, observer
event mapping, status aggregation, text summary concatenation, diff expansion
and collapse, transform rebuilding, cursor navigation, anchor resolution,
coordinate conversions and metadata lifting in V.

The sum-tree dependency is represented by ordered arrays and explicit prefix
summaries. Tree seek bias, zero-input deleted transforms, excerpt footers and
empty final excerpts retain separate branches. This changes lookup complexity
to linear scans; it does not delegate source-local decisions to a native host.
Coordinates use V `int`, matching V string/array index capacity. Public
`MultiBufferOffset`, `BufferOffset`, `MultiBufferOffsetUtf16` and
`MultiBufferRow` wrappers keep the source conversion contracts distinct.
`DimensionValue` carries a tagged byte/UTF-16/point dimension, while
`DimensionPair` preserves the optional secondary projection. Both byte and
UTF-16 columns are implemented, including surrogate-pair clipping bias.

The source's `MBTextSummary` fields remain separate: bytes, Unicode scalar
count, UTF-16 units, final position, first/last-line scalar counts, last-line
UTF-16 width and longest-line position/count. Concatenation checks the joined
last/first line before the right-hand longest line, preserving tie behavior.

## Ownership and lifetime

Ownership uses V's compiler-checked moves, borrows, `sync.arc` and recursive
scope destruction. The module requires `-ownership`; runtime lease counters do
not stand in for ownership. `MultiBuffer`, `Runtime`, `AnchorWait`, the enclosing
indent continuation and debug registry are `Owned` state. Snapshot projections
retain independent deep-clone semantics for strings, arrays and maps.

Rust `Entity<Buffer>` and `Entity<BufferDiff>` are represented by
`StrongHandle implements Owned, IClone, Drop` containing an `arc.Arc` native
resource. Assignment transfers the handle. `clone()` adds an owner of the same
resource; the final drop invokes the native release callback exactly once.
`Runtime.release(handle)` is an optional eager, **consuming** release, so using
that handle again is a compile-time move error. `WeakHandle` contains an
`arc.Weak`; weak captures neither retain the entity nor resurrect an expired
allocation. A newly acquired entity with the same numeric ID has a distinct
allocation and generation.

The runtime registry, observers and topic callbacks store weak references.
`BufferState` owns its buffer; `DiffState` owns its diff and optional inverted
main buffer. V drops those nested owners when a `MultiBuffer` leaves scope,
including on an error return. `release(mut runtime)` additionally removes
observer/topic bookkeeping immediately. `Runtime.prune_expired()` removes
inactive weak records and runs before allocating another runtime ID. Weak
records never postpone native destruction. A cloned `MultiBuffer` owns separate
subscriptions and change-record targets.

`MultiBuffer.read[^a]()` returns `&^a MultiBufferSnapshot`, tied to its receiver.
The cursor, rows, chunks, forward/reverse byte readers, indentation iterator,
indent continuation, and buffer metadata views carry `[^a]` and `&^a` fields.
These are borrowed views, so their snapshot must remain alive and unchanged.
`read_synced()` processes pending native changes before borrowing;
`snapshot()` returns an independent owned clone after sync. The guarded
`unsafe` map-address operations only establish immutable borrows after a
membership check; they never save a runtime pointer for later destruction.

Snapshot location results (`BufferPosition`, `BufferPoint`, `BufferAnchor`)
remain IDs and coordinates derived from owned immutable projections. The
corresponding `MultiBuffer` owner methods return `OwnedBufferPosition`,
`OwnedBufferPoint`, and `OwnedBufferAnchor`, each containing a cloned
`StrongHandle`, preserving Rust's `(Entity<Buffer>, coordinate)` retention.
These results keep their buffer alive after the MultiBuffer is dropped.
`for_each_buffer` passes `&StrongHandle` to its callback.

An `AnchorWait` owns one `NativeAnchorWait implements Drop` guard per issued
request. Each guard owns a buffer handle and cancellation callback. Dropping a
pending wait, abandoning construction after an adapter error, or calling
`cancel()` cancels its requests and releases its captured entities. Successful
polling marks guards complete before dropping them. No explicit `cancel()` is
needed for scope cleanup, and an unfinished request is never reported complete.

Supply paired `Runtime.native_retain` and `Runtime.native_release` callbacks to
bridge the first and final V strong owner to native entity retention. Without
those hooks the V projection still has Arc ownership, but the host must already
manage the backing native entity. `Runtime.cancel_native_wait` performs native
request cancellation; it must tolerate a request that has already completed,
since a wait can be dropped before the next poll observes completion. These
callbacks must own any captured adapter state and must not borrow the runtime.

Read-only option fields use immutable borrows. Ownership tests exercise final
native release, surviving Arc clones, expired Weak handles, ID reuse, scope
destruction of MultiBuffer captures, dropped versus completed waits, partial
construction errors, and retained owner-level locations.

## Native Buffer boundary

Supply immutable `BufferSnapshot` projections through
`Runtime.supply_buffer_snapshot()`. The projection contains actual UTF-8 text,
a monotonically increasing adapter revision, native status flags, file and
language metadata, and revision edits for stable text-anchor adjustment.
The adapter revision represents native version-vector change order; it is not
a replacement CRDT implementation.

`NativeAdapter` accepts a `NativeRequest` and returns a result containing an
optional updated snapshot and explicit completion state. Supported operations
are native edits (including preceding/following-line and noncoalescing modes),
autoindent ranges, selection updates/removal, group-interval updates,
anchor waits, preview preservation and change-observer registration. Group
intervals use nanoseconds. Missing adapters return an explicit error.

The V edit algorithm produces native anchor ranges before dispatch. It sends
deletions before insertions, reconstructs block autoindent columns after
coalescing, and emits `BuffersEdited` using the affected buffer IDs. The native
adapter must honor those stable anchors across the two calls and supply the
resulting real buffer snapshots. Buffer changes are queued with
`record_buffer_change()` or `observe_buffer_change()` and incorporated by sync.

`BufferSnapshot.edits_since_provider` is the typed boundary for the native
`Buffer.edits_since_in_range` operation. It must return edits relative to the
requested excerpt range and prior version, with old/new ranges in their
respective coordinate spaces. An unavailable provider fails explicitly.
The V sync algorithm sorts changed paths, refreshes each native snapshot and
status count, offsets native edits into excerpt coordinates, reconstructs
changed excerpts, and feeds those edits to the local diff-transform algorithm.

`History` preserves source-visible grouping and independent undo/redo identity
projections when cloning. The source's transaction implementation is in the
untranslated sibling `transaction.rs`; this file contains no native undo engine
to substitute. The `TransactionUndone` event remains part of the typed event
contract. Transaction implementations must supply native transaction IDs and
effects through their eventual sibling integration.

## Diff and chunk boundary

Supply `BufferDiffSnapshot` with actual native hunks, base text, word ranges
and changed-row counts. Diff computation belongs to the missing `buffer_diff`
crate. The V implementation performs hunk intersection, metadata lifting,
inserted/deleted status mapping, word-range conversion, expansion preservation,
inverted-diff handling and transform synchronization locally. Replacing a diff
subscription releases the prior one. Inverted observers upgrade their weak
main-buffer capture for the event and release that temporary lease afterward.

All five production `log::trace!` sites dispatch a typed `TraceEvent` through
`MultiBufferSnapshot.trace_sink` when a host installs a logger. Events preserve
the source site, message, edited ranges, prior transform input/output position
and expanded hunk range. The sink defaults to disabled, matching a disabled
trace logger; snapshot cloning retains the callback and immutable reads do not
consume it.

Plain text chunks are sliced from supplied immutable UTF-8 text. Native
language-aware chunk requests dispatch `BufferSnapshot.chunk_provider`;
missing syntax/diagnostic styling fails explicitly. Chunk style identity and
per-byte character/tab/newline masks remain attached when a chunk is split.
Excerpt and deleted-hunk footers are explicit one-byte newline chunks.

Forward/reversed byte readers retain the source's consumption behavior. The
reversed reader's partial-read prefix-copy followed by suffix consumption is
intentionally preserved from Rust lines 8378–8393 and pinned by a regression.

`MultiBufferSnapshot.grapheme_counter` is the typed UnicodeSegmentation
dependency. It receives the complete concatenated selected text, so combining
sequences crossing chunk boundaries are not counted independently. Missing
segmentation fails explicitly; there is no scalar-count substitute. Uniform
offset sampling similarly requires an actual uniform RNG callback after local
range validation.

## Language and metadata boundary

`BufferMetadata.native` receives a typed `MetadataRequest` and returns a typed
`MetadataResponse`. It covers language/scope/settings, parser bracket and
text-object queries, suggested indents, runnable ranges, diagnostics, syntax
ancestors, outlines, symbols and collaborative selections. Missing native
queries fail explicitly. Local source logic handles clipping, visibility,
mapping, grouping and policy around those returned results.

The port's `CharClassifier` uses the repository's previously pinned Rust
Unicode alphanumeric table plus local scope characters and Rust whitespace
classification. Line-indent helpers were checked against the pinned native
text helper contracts. The enclosing-indent search is a resumable owned
continuation: it yields pending work every 100 visited rows and preserves the
source's 2,500 blank-row and 25,000 boundary-search limits. Indent guides and
line-indent iteration remain local and use immutable cursor borrows.

## Validation and regeneration

Run `scripts/test_multibuffer.sh` with the pinned ownership compiler selected
by `V_COMPILER`. Each V test source is compiled directly with `-ownership
-enable-globals -nocache -no-parallel`; the V test-driver binary is not used.
The focused suites cover Unicode and excerpt boundaries, deletion/base
coordinates, metadata mapping, native request ordering, stable anchors,
observer lifetime, repeated optional reads, deep clones and task cleanup.

Regenerate the provenance, full source inventory, exact comment ledger and
function map with:

```sh
python3 scripts/record_multi_buffer_translation.py /path/to/pinned/multi_buffer.rs
```

The recorder asserts the exact byte count, line count and SHA-256, validates
every mapped V symbol, and includes explicit `excluded_test` entries for all
eleven helpers. It does not translate Rust or certify native dependency
implementations. The constructor audit separately records the source defaults
and the adapter inputs required to construct real native projections.
