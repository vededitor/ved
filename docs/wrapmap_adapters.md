# Soft wrap map

This GPL-3.0-or-later module translates the **61 production function/trait declarations and 32 production comments** in `crates/editor/src/display_map/wrap_map.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, rank 145. The function inventory includes the `SumTreeExt.push_or_extend` trait declaration and its implementation. Test-only helpers and the inline Rust test module are excluded. The exact source-to-V map is [wrapmap_translation_map.json](wrapmap_translation_map.json); `source_comments.v` preserves the production comments with source line references.

## Local behavior

The implementation owns the soft-wrap transform sequence and implements full and incremental wrapping, edit interpolation while wrapping is pending, output-row patch calculation/composition, pending-version pruning, font/width/indent updates, soft-wrap indentation, row summaries, longest-line lookup, buffer/tab/wrap coordinate projection, bias-sensitive clipping, row-boundary lookup, cursor movement, chunk iteration and row metadata. Invisible standalone graphemes become measured element fragments, with replacement widths cached by replacement character. Existing measured-width elements keep their native widths. Generated wrap chunks have the source's empty masks and metadata, while sliced input chunks preserve and shift their masks and retain the native styling owner.

The source's previous-row-boundary behavior, including its `input.lines.row > 1` condition, is retained and covered by the original example inputs. Pending completion applies the new snapshot, composes the inverse of interpolation patches and then the completed patch, clears the task, flushes newer edits, and notifies the owner. Small work executes synchronously. Full rewrap uses a 5 ms native wait budget; incremental work uses 1 ms. The 100-row yield threshold and update-pass-plus-new-row dispatch threshold are retained.

`patch_adapter.v` additionally translates the row specialization of `crates/text/src/patch.rs` from the same pinned source. Its real patch-composition implementation is the default; patch operations are not fabricated successful placeholders.

## Ownership

`TabSnapshot` owns an actual `sync.arc.Arc[TabData]`; immutable snapshot clones retain that owner. `WrapSnapshot` owns its transform storage and its tab snapshot. `deref['a]` and `TabSnapshot.text['a]` expose explicit borrowed projections tied to their owner. `WrapChunks`, `WrapRows` and `WrapPointCursor` retain snapshot clones in place of Rust's aggregate borrowing cursors. Yielded chunks own their text and retain actual native metadata owners, so they can outlive the iterator safely.

Native text services, font resources, snapshot resources and metadata have typed `Arc` owners. A pending `Task` is a unique owner with an idempotent destructor that cancels and releases its native handle. Work owns its snapshot, pending edit queue, font and service owner. Scoped cleanup releases temporary old snapshots, fragment builders and completed work explicitly where the current compiler omits automatic cleanup after mutable or borrowed calls. Queue removal drops pending snapshot owners before invoking the standard array removal operation. The tests assert actual native close/cancel counts and remaining strong-owner counts; a successful type check alone is not the ownership evidence.

## External adapters and representation choices

The missing sibling/native operations have explicit typed callbacks: text-system font resolution and glyph width; invisible-character and grapheme rules; native `LineWrapper.wrap_line`; tab/fold/buffer coordinate conversion and clipping; chunk styling; executor dispatch, polling and yielding; and GPUI notification. An unconnected operation returns an explicit error. Supplying text data alone does not silently invent a coordinate conversion, glyph measurement or line wrapper.

`TabData` is an owning projection of a tab-expanded snapshot supplied by the host: expanded text, chunks, row metadata and a retained native resource. The host must keep those projections mutually consistent. Native metadata behind each resource retains information outside this module's typed projection. `Services.dispatch` consumes owned work and either returns a completed result or a unique pending task. The caller's scheduler polls `WrapMap.poll`; a host can run the consumed work on a background executor. The test executor computes work locally and defers result delivery to exercise the local pending/completion policy; it does not claim to test operating-system thread scheduling.

The sum-tree cursor is represented by a linear vector cursor with the same prefix-summary and left/right boundary semantics. Operations preserve the source results but do not have the Rust sum tree's logarithmic complexity or structural sharing. Consolidating edits clones the incoming edit storage before compaction to satisfy current V array ownership, so the Rust comment asserting allocation reuse is preserved as source documentation rather than an allocation guarantee of the V representation. Text-fragment copies and retained iterator snapshots likewise trade allocation cost for explicit ownership. Native widget construction and the surrounding editor display-map integration remain the host's responsibility.

## Validation

Run the source audit and full ownership/native gates with the repository-managed current compiler:

```sh
python3 scripts/audit_top200_batch_115_149.py /workspace/scratch/b4ce3ed7f57a/zed-upstream --module wrapmap
python3 scripts/validate_top200_batch_115_149.py --module wrapmap --sanitizers
```

The driver compiles all declarations with `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`, then compiles and runs the behavior suite under ASan and UBSan. Negative fixtures check move-after-consume and an escaping borrowed text projection; a positive control also compiles and runs natively. The validation record stores the exact compiler revision and module fingerprint. Sanitizer runs disable general leak detection, while the targeted resource counters independently check the native owners described above.
