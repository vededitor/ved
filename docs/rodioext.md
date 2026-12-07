# Audio source adapters (`rodioext`)

This port covers rank 613, `crates/audio/src/audio_pipeline/rodio_ext.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its function/comment map covers all 65 production declarations and all 44 production comment tokens in lines 1–607.

The V module implements processing and inspection buffers, take limits and nanosecond duration rounding, rolling channel-volume means and mono conversion, replay queue eviction, shared activity state, replay history, and the source metadata methods. Processing buffers emit only complete batches; inspection emits the entire input while calling its observer only for complete batches. The two missing rodio resampling constructors are a typed `ConversionApi` boundary. A native implementation must supply actual sample-rate/uniform-source conversion; the tests verify constructor parameters and ownership, not an unavailable DSP implementation.

## Ownership and native boundaries

Sources, processors and inspectors are explicit owners. Moving them into adapters transfers their retained state. Their private interface slots are drained on `Drop`, and each native payload's destructor runs once. Native admission is explicitly unsafe: payloads must own all captures and may not retain a borrowed callback buffer. There is no lifetime extension of V-owned buffers. `ProcessBuffer.buffered['a]` ties its read-only inspection borrow to the owner. A safe finite `samples` constructor supports integration without an erased native payload.

Replay queues use `arc.Arc` for the Rust `Arc` lifetime and `arc.Atomic[bool]` for the activity flag. A mutex serializes the queue operations that the missing native crossbeam ring supplies upstream. Interior mutation is confined to the mutex-protected queue, and returns always move owned sample arrays; the last handle releases queued chunks, the retained partial chunk, and the mutex. Queue capacity and batch size are runtime values rather than Rust const generics. Duration values are unsigned nanoseconds; array capacities are restricted to representable supported allocations.

## Preserved source behavior

The source predicate is literally `active && queue.strong_count() < 2`; this is preserved even though a dropped, unexhausted writer can leave an empty reader waiting indefinitely. Tests inspect that predicate without entering the nonterminating branch. `ReplayQueue.len` counts `max(full_chunks - 1, 0) * chunk_size + last_chunk.len`. The final partial chunk is retained separately and contributes to the length, but `pop` returns only ring chunks. Repeated EOF calls replace that partial chunk with an empty one. Dropping a writer does not flush its partial buffer or mark it inactive. These details are tested, not silently changed.

Mono conversion clamps the number of samples per iteration to eight, matching the upstream loop, and uses the previous iteration's connected-channel count as its divisor. Source span compatibility and unknown-duration cases match upstream. `ToMono.size_hint` explicitly supplies Rust Iterator's inherited `(0, None)` default, so the adapter also satisfies `SourceApi` when chained into another source adapter; a retained-source counter verifies the complete chain's destruction. Empty processing/inspection buffer sizes retain the source's invalid-index behavior when iteration attempts an element.

## Validation

The standard rank-600 gate compiles every production declaration with the latest unmodified V compiler in ownership mode, runs ten behavior groups and an imported positive control normally and with ASan/UBSan, and rejects moved-source reuse, a local-owner borrow escape, and safe admission of an erased native callback. Callback/source release counters verify actual destructor execution. The machine-readable receipt records compiler revision, flags, source hashes and outputs. LeakSanitizer is not enabled by the shared gate; no global leak-freedom claim is made.

```v
import rodioext

mut source := rodioext.take_samples(rodioext.samples([f32(1), 2, 3], 1, 3), 2)
assert source.next() or { 0 } == 1
assert source.next() or { 0 } == 2
assert source.next() == none
```
