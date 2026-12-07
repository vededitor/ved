# Multibuffer anchor translation

This module translates rank 658, `crates/multi_buffer/src/anchor.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map inventories all 52 production function/trait declarations and all 23 comment tokens. The test-support text-anchor accessor is also implemented. Original comments remain in the production corpus.

## Behavior

`Anchor` and `ExcerptAnchor` are scalar copyable values. The port preserves minimum/maximum ordering, path ordering before buffer identity, reused-path handling, missing-buffer equality, text comparison, diff-base resolution and bias ordering, bias conversion with unresolved diff anchors retained, first/last excerpt conversion, inclusive range overlap, ascending start/descending end range order, boundary-anchor validity, and the early resolution check before cursor seeking. Source panic messages are retained. UTF-8 offsets, UTF-16 offsets, points, native 20-byte identifiers, text-anchor formatting and arbitrary dimension summaries are typed sibling boundaries.

`summary[T]` accepts a `Dimension[T]` implementation for custom multibuffer dimensions. The four built-in conversion methods request the corresponding fields of the native summary. `AnchorSeekTarget.debug` omits the snapshot and path index exactly as the Rust formatter does.

## Ownership

Build with the unmodified current V compiler and `-ownership`; this port was validated with V 0.5.3 revision `a941386592e1b408545ec158177e374dc485da0e`. `Snapshot`, `SnapshotState`, and `AnchorSeekTarget` implement real owned moves and private destruction. Snapshot arrays are immutable after construction and are released explicitly. An `Arc` owns the complete snapshot, including a shared native adapter payload; the final release destroys that payload and the index arrays. A `Weak` handle does not keep either alive.

Rust returns an aggregate containing borrowed path and buffer references. The current compiler accepts some aggregate-borrow escapes, so this translation represents that aggregate as an **owned immutable snapshot lease**. A seek target retains the existing snapshot allocation, and the `path_key['a]` and `buffer_snapshot['a]` accessors return named-lifetime references tied to the target's actual owning lifetime. There are no retained raw references inside the target, and an escaped owned target remains valid. Consuming the target releases its retain. Copyable anchors do not retain a snapshot.

The external native service is erased behind `NativeApi`. The `snapshot(...)` constructor is explicitly `unsafe` because V interface erasure loses nested borrow provenance: the supplied concrete adapter must own every native snapshot described by its tokens, contain no borrowed local references, and release native allocations in its own `Drop`. That admission is solely for external native ownership. It never bypasses source-local reference checking. No unchecked pointer casts, fake borrowed lifetimes, compiler modifications, or disabled ownership flags are used. `snapshot_without_native(...)` is a safe constructor with an owned `MissingNative` adapter.

## Missing sibling APIs

`NativeApi` supplies PathKey ordering/equality/formatting, text anchor comparison/resolution/validity/bias, the excerpt sum-tree cursor, dimension summaries, first/last anchor construction, and native anchor identifiers. Tokens are opaque scalar identifiers; this module never interprets them as pointers, invents text ordering, or serializes them as the native 20-byte ID. Implementations own the actual snapshots. All adapter calls are synchronous and may retain none of their borrowed arguments. Missing operations panic with specific adapter-unavailable messages, allowing compilation without pretending the text, rope, language or sum-tree libraries already exist. Source-local ordering and validity branches stay in V.

## Safe integration example

```v
import multibufferanchor

snapshot := multibufferanchor.snapshot_without_native(
    [multibufferanchor.PathKey{23}],
    []multibufferanchor.BufferState{},
    []multibufferanchor.DiffState{},
    []multibufferanchor.Excerpt{},
    multibufferanchor.Point{})
weak := snapshot.downgrade()
anchor := multibufferanchor.in_buffer(0, multibufferanchor.TextAnchor{2, 17, .left})
target := anchor.seek_target(&snapshot)
drop_owned(snapshot)
assert target.kind == .missing && target.path_key().token == 23
drop_owned(target)
assert weak.upgrade() == none
```

This example exercises an absent-buffer target without needing a native text backend. Full application integration supplies an owned `NativeApi` at the explicit unsafe boundary.

## Validation

Seven behavioral groups cover extrema and accessors; path replacement/text/missing-buffer order; diff anchors; bias propagation; seeking and validity order; dimensions/opaque identifiers/formatters; and range ordering/containment/overlap. Two focused cleanup groups cover repeated snapshot index allocation and native adapter final release after the last seek target. Ownership fixtures reject snapshot moves, target moves, escaped field references, and erased-native admission outside an unsafe block. The imported positive control checks copied anchors, shared snapshot retention, weak expiration, and a target intentionally returned by value after its original snapshot binding leaves scope. The full gate compiles all production declarations and runs behavior/cleanup and imported positive controls normally and under ASan/UBSan. The supplemental heap gate requires actual allocations and zero live tracked allocations in both measured scopes.
