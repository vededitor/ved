# Path keys and multibuffer excerpt reconciliation

This module translates rank 400, `crates/multi_buffer/src/path_key.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob `6eed70806d3ecbdd406ca22e1e5bb3f5f731fe6d`). All 934 source lines are production code. The source inventory maps all 21 functions; `source_comments.v` retains the 15 production comment tokens with their original locations. There are no inline or standalone tests to exclude from this source file.

## Implemented behavior

The port implements path construction and component ordering, stable path indices, excerpt range construction and merging, overlapping-range updates, expansion and grouping, and the complete insertion, reuse, reassociation, and removal branches. Excerpt replacement preserves the distinction between equal anchors and equal resolved offsets, including UTF-8 boundary edits. It also preserves primary-only range notifications, trailing newline changes, preceding separator widening, adjacent patch coalescing, buffer removal events, and the returned “added a new excerpt” result. Path comparison ranks `/` before all other bytes, matching `RelPath`; retained anchors for removed or reassociated buffers follow the source comparison fallback.

## Ownership

`PathKey`, excerpts, buffer states, events, and the multibuffer are owning V values. Paths and immutable buffer snapshots use upstream `sync.arc.Arc`; cloning a shared handle retains the same allocation. Read operations borrow their receivers and arguments. Consuming public methods transfer their input owners; explicit `drop_owned` calls release consumed inputs and temporary owners at the corresponding boundaries. `PointRanges`, `GroupedRanges`, and `AnchorRanges` wrap returned collections in owning values.

`AnchoredExcerptTask` owns the path, buffer handle, input ranges, and captured snapshot. Its target is guarded by an actual `sync.arc.Weak` handle. Dropping a pending task releases its captures. `prepare_background` computes ranges against the captured snapshot; `finish` upgrades the weak handle, checks target identity, applies the foreground update, and returns the original anchors with their path index. A missing target yields an empty result. The adapter exposes these two stages to a scheduler; `poll` performs the background stage on its first call and the foreground stage on the next.

## External module contracts

| Rust dependency | V adapter and integration boundary |
| --- | --- |
| `util::rel_path::RelPath` | `RelPath` stores a UTF-8 string and preserves component comparison. Callers provide normalized relative paths; the adapter does not implement the separate path validation and normalization service. |
| `SumTree`, cursor summaries, and insertion-indexed path set | An ordered excerpt vector, a cached-length builder, and an insertion-indexed path vector reproduce the cursor operations used here. Traversal and copying have linear costs rather than the original tree's persistent update costs. |
| `language::Buffer`, `Entity<Buffer>`, and `BufferSnapshot` | Immutable shared snapshots provide text, byte-based line/point operations, file paths, status, and remote IDs. The `read_buffer` callback returns the current snapshot; its default retains the supplied snapshot. Foreground application reads it again after converting ranges against the captured snapshot. |
| `text::Anchor` and anchor resolution | `TextAnchor` carries buffer ID, byte offset, generation, and bias. `anchor_offsets` maps `generation:offset:bias` keys to resolved offsets; comparison uses raw offsets for equal insertion generations, and resolved offsets for different generations, followed by bias. The integration must provide coherent relocation data. CRDT fragment ordering and deleted-diff-base anchors belong to the external text/diff services and are not represented by this adapter. |
| Sibling `build_excerpt_ranges` and `merge_excerpt_ranges` | Executable adapters preserve context-line expansion, stable start ordering, overlap/adjacency merging, and the retained primary range. Position conversion supports `Point`, `TextAnchor`, and integer byte offsets. |
| Sibling synchronization and diff transforms | `sync_mut` records synchronization calls through `sync_count`; it does not replay external buffer edits. Callers must keep stored excerpt lengths and snapshots coherent. `diff_transform` is an injectable edit transformation callback whose default returns edits unchanged. The live and snapshot diff maps record removal contracts, without implementing the separate diff engine. |
| GPUI context, subscriptions, and task executor | Observer/subscription registration, changed-buffer membership, events, published edit batches, and notifications are typed in-memory records. Events retain their shared buffer handles. A caller supplies task scheduling and foreground target access. Connecting these records and stages to the editor's GUI and executor remains external integration work. |

## Validation

The behavioral suite covers ordering and shared allocation identity; inserted and reused excerpts; primary-only changes; UTF-8 boundary edits; buffer reassociation and removal; expansion and grouping; stale anchors; 120 mixed path updates with patch reconstruction; deferred tasks, cancellation, and foreground snapshot refresh; and ownership after events escape the model and after the public API releases its resources. Four negative fixtures cover path reuse after transfer, task reuse after transfer, reuse of returned owning point ranges, and an escaping borrow from a local path owner.

Compile the complete suite with the current unmodified upstream compiler:

```sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -ownership -no-parallel -no-skip-unused -cc gcc -gc none -o build/tmp/pathkey_behavior pathkey/behavior_test.v
build/tmp/pathkey_behavior
python scripts/audit_top400_after300.py ../zed-source --module pathkey
```

The final batch validation report records the compiler revision, test results, ownership diagnostics, and fingerprints of the files actually validated. This source inventory records translation coverage and does not substitute for those execution results.
