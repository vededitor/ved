# Text buffer translation (rank 73)

The `textbuffer` module translates `crates/text/src/text.rs` from pinned Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. Its source inventory contains **268
production function bodies, six interface declarations, seven excluded test
helpers, and 95 comments**. The separate upstream `mod tests` file is outside the
selected source. The in-file test-support methods are excluded under `top 200.txt`'s
scope; the debug annotation implementation remains available.

## Implemented behavior

The port keeps the insertion and deletion CRDT in this module. Remote edits use
full offsets measured in their source version. Unobserved insertions have zero
extent in that coordinate space, survive a concurrent deletion, and sort by
descending Lamport timestamp at a shared insertion position. Splitting a fragment
preserves its insertion timestamp and relative offset. Deletions record their own
edit timestamps, while undo records maintain versioned maximum counts and parity.

The implementation includes operation deferral by dependency version and replica,
transaction nesting and time grouping, explicit transaction merging, undo/redo
stacks, historical text, stable biased anchors, edits since a version, conversion
of current offsets to prior versions, subscriptions, speculative snapshots and
fast-forward checks. Line-ending detection, CRLF and lone-CR normalization,
indentation, UTF-8 byte positions, UTF-16 positions, and debug annotation identity
are implemented rather than replaced with success-returning placeholders.

## Ownership

Build and test with **`-ownership`**. Strings, fragments, operations, histories,
snapshots and transaction vectors have owning V storage. Read methods borrow
their receivers. Consuming APIs such as `edit`, `apply_ops`, `fast_forward`, and
`into_snapshot` transfer owners. Independent snapshots and returned history
records explicitly clone their data; they remain valid when the live buffer is
edited. Returned-field accessors use independently owned values because the current compiler accepts a live returned-field loan across a move; see `text_buffer_compiler_limitations.md`. `SharedText` uses `sync.arc.Arc[string]`: cloning shares the allocation
and increments the strong count, and callers requesting its text receive an independent owned string.

Rust iterator adapters become ordered V loops or owned result vectors. The
`Edits` cursor owns its immutable edit records because the compiler also accepted a source move through an explicitly named iterator lifetime. Iteration therefore stays valid after the source snapshot is consumed. Returned history entries are independent copies instead of references
that could be invalidated by a vector mutation. `History.transaction_mut` is an
owner-scoped edit-ID append operation, which is the mutation used by the selected
file's merge logic.

One-shot continuations retain atomically shared state. The buffer owns canceling
sender handles and `WaitTask` owns the receiver handles. Dropping a pending sender
produces the same “gave up waiting” error as the Rust future; sender destruction
is idempotent, including explicit cancellation followed by collection cleanup.
Subscription storage is shared, while the buffer holds weak subscription handles.

`Buffer.drop` cancels pending senders and explicitly destroys every owned field.
The current V compiler treats a custom destructor as a replacement for recursive
field cleanup, so cancellation alone would retain history and deferred payloads.
The destructor is idempotent. `into_snapshot` clones the snapshot before consuming
the buffer so the remaining history and waiters are also destroyed. Incoming
operation batches, applied operations, and temporary deferred-operation copies
have explicit scoped cleanup. Arc/Weak checks require exact live-owner counts
before and after history destruction, deferred delivery, and snapshot extraction.

The subscription core explicitly destroys pending patch batches when its final
Arc drops. This is necessary because generated aggregate cleanup skips `shared`
fields. The current shared-wrapper allocation remains a V runtime integration
limit; the public safe API does not expose its compiler-created wrapper for
manual reclamation. Pending batch payloads and buffer weak handles are destroyed.
An empty replacement map header also remains when the snapshot is reset during
custom destruction. These small runtime allocations are recorded separately from
the exact Arc/Weak checks for retained text and operation payloads; the port does
not claim complete allocator-level reclamation under `-gc none`.

## Dependency boundaries and API adaptations

| Rust dependency or abstraction | V contract |
| --- | --- |
| `rope::Rope`, cursors and chunks | Owned UTF-8 text with exact byte/UTF-16 conversion helpers and a mutable `Chunks` cursor. |
| `sum_tree::SumTree`, `TreeMap`, `TreeSet` | Ordered arrays with explicit summary, locator and insertion-key operations. Snapshot isolation is preserved; tree sharing and logarithmic complexity are not provided by the placeholder storage. |
| `clock::{Lamport,Global}` | Scalar Lamport IDs delegate ordering, ticks and observations to `clock`. The buffer retains its map-backed version vector. |
| `undo_map::UndoMap` | Versioned undo entries with the maximum-count/parity contract. |
| `Arc<str>` | `SharedText`, backed by `sync.arc`. |
| `postage::oneshot` and executor | Owned `WaitTask.poll() !bool`: false means pending, true means complete, and an error means cancellation. The host executor supplies wakeup/scheduling. |
| `subscription::Topic` | Weak subscriber registry with shared, lock-protected publication batches. Consumers receive each patch batch in publication order. |
| Rust generic `usize` position interfaces | `ByteOffset` implements the V interfaces. Common byte APIs take `int`; `edit_positions[T]` and `snapshot_with_position_edits[T]` accept typed ranges. |
| `TextDimension` | Explicit generic conversions for `int`, `Point`, `PointUtf16`, `OffsetUtf16` and `TextSummary`; edit lengths instantiate scalar and point subtraction. |
| Debug caller location, `TypeId`, hash | Explicit `DebugKey(type_id, hash)` supplied by the host Rust Hash/FxHasher and callsite adapter; no substitute hash algorithm is used. State retains replacement and occurrence ordering under a mutex. |

The Unicode lowercase table is copied unchanged from the repository's existing
`languagebuffer/unicode_properties.v` implementation. It retains the Rust 1.100.0 /
Unicode 18.0.0 provenance and the MIT attribution in `docs/rust_unicode_LICENSE-MIT`.
It handles context-free multi-character lowercase expansion such as U+0130,
which V's single-rune lowercase conversion cannot represent.

## Verification

Run `python3 scripts/audit_ranks_35_37_73.py /path/to/pinned/zed --rank 73` to check
exact source identity, all function mappings, original comment ledgers, adapted
comments beside the V implementation, macros, closures, derives and async blocks.
The audit establishes coverage and attribution, not behavioral equivalence.

Run `V_COMPILER=/path/to/v_ownership python3 scripts/check_text_buffer_ownership.py`
for the complete module build, targeted behavior checks and expected compiler
rejections for invalid moves and a live direct borrow, with returned-reference gaps reported separately. The script writes the actual
results and compiler identity to `docs/text_buffer_ownership_validation.json`.

These modules are independently compilable components. The unported native host
and persistent-tree integrations are still required for a complete Zed editor.
