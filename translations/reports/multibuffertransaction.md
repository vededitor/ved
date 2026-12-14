# Multibuffer transaction translation

This module translates rank 667, `crates/multi_buffer/src/transaction.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map accounts for all 31 production functions across the complete 546-line file. The Rust source contains no comment tokens.

## Preserved behavior

`History` preserves nested transaction depth, Lamport transaction numbering, the default 300 ms grouping interval, empty-transaction removal, redo invalidation, reverse removal searches, stack transfers, grouping barriers, and first-entry-wins merging. An empty pushed transaction still advances the clock. Duplicate buffer identifiers in a pushed input retain the last input value. Grouping compares each transaction's first edit with its predecessor's last edit, includes the equality boundary, and saturates reversed instants at zero. `group_until` checks the requested transaction before its finalization barrier.

`MultiBuffer` retains singleton dispatch and the multi-buffer start/end, merge, finalize, targeted undo, forget, undo and redo flows. Undo and redo traverse no-op transactions, rewrite per-buffer boundaries from native history, and invoke every participating buffer even after another buffer reports a change. Only successful undo emits `TransactionUndone`. Merging removes the source before checking whether the destination exists, including self-merges. Missing buffers are skipped where the Rust implementation skips them.

Edited-range translation collects left-biased start anchors and right-biased end anchors, sorts all endpoints together, requests native dimension summaries, and pairs adjacent summaries. It does not merge overlapping input ranges. An odd trailing summary is ignored, matching `as_chunks::<2>().0`. Missing transactions, buffers and excerpts follow the source's early-return or skip behavior. Heap sort supplies the source's unstable ordering without retaining a comparison closure or borrowing mutable storage across a sort callback.

## Ownership

The module uses the current unmodified V compiler with `-ownership`; validation records V 0.5.3 revision `a941386592e1b408545ec158177e374dc485da0e`. `History`, `Transaction`, `TransactionSet`, `MultiBuffer`, resource handles, input lists and range lists implement owned moves and private destruction. Stack transfers move transactions. Deep clones explicitly allocate independent map and stack storage. Private stack and anchor arrays never expose slices and carry `.noslices`, allowing obsolete growth allocations to be released.

Rust's borrowed transaction lookup is represented by an independent owned snapshot in the public read API. Mutation helpers use private stack locations and immediate references, never a public reference into a growable array. The snapshot remains valid after removal or further history mutation. This conservatively adds a copy to reads; it does not change the selected transaction or its data.

`Resource` holds an `Arc` of an owned native payload. Input construction retains a resource; moving a resource into a buffer transfers that owner. Final strong release destroys the payload, and a weak reference does not keep it alive. `payload['a]` returns a directly checked reference tied to the resource owner. The erased-native constructor is explicitly unsafe because current V interface erasure does not preserve nested borrow provenance. Its caller must supply a payload owning all native state, retaining no local borrows, and releasing its allocations in `Drop`. The safe placeholder constructor owns only a scalar identifier.

Map destruction calls V's underlying `map__free` inside a guarded private destructor. Ordinary map `free()` also initializes fresh empty storage, which is inappropriate during final destruction. Explicit cleanup handles owned return values and temporaries for which this compiler does not insert all releases automatically. These cleanup boundaries are exercised under ownership checking and sanitizers; they do not disable checking or modify the compiler.

## Missing sibling APIs

The borrowed synchronous `Context` interface represents the GPUI entity operations, language/text buffer histories, snapshot and excerpt queries, anchor operations, summaries, monotonic time and event emission supplied by other source modules. These methods may retain none of their borrowed arguments. `MissingContext` has typed adapter-unavailable implementations, so every production declaration compiles while unavailable native operations fail explicitly. Source-local history, ordering and control flow remain implemented in V. The source returns `MultiBufferOffset` ranges; the adapter represents those offsets as `u64`.

The application owns the native context independently of each translated operation. This port does not implement GPUI, language buffers, text snapshots or their event loop.

## Validation

Twelve behavioral groups cover nested and empty history, interval boundaries, finalization, duplicate input identifiers, removal and independent snapshots, native start/end ordering, push finalization, undo/redo traversal, merges, targeted operations, edited-range pairing and singleton behavior. Three further groups check history allocation release, native payload destruction after the last input owner, and repeated edited-range resource release.

Four imported negative fixtures check use after a consumed transaction set, use after a consumed input list, an escaped resource-payload borrow, and erased-native admission outside an unsafe block. The positive control exercises independent snapshots, consuming removal, valid named-lifetime access, shared retention and weak expiration. The full gate builds every production declaration and runs the behavior groups and positive control normally and with ASan/UBSan.

The supplemental allocation gate requires actual allocations and zero live tracked allocations in each of its three measured scopes. The edited-range scope borrows a pre-existing native context whose log capacity and input data are prepared before measurement; all translated buffers, transaction maps, temporary snapshots, anchors and returned ranges are created and destroyed within the measured operation. Native host context lifetime and compiler-generated interface boxing are outside that scope. These focused checks do not assert that the V standard library or a complete GPUI application is free of leaks.
