# Block-map translation and native adapters

Rank 36 translates `crates/editor/src/display_map/block_map.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The production prefix ends at line
2948. All 97 production functions and 83 prefix comments are recorded. The
`BlockSnapshot::text` helper is guarded by `#[cfg(test)]` even though a tracing
attribute appears between that guard and the function. It and the trailing
Rust test module are excluded; the V regressions exercise the production API.

## Implemented behavior

The V module implements block placement and ordering, overlap coalescing,
replacement suppression, incremental transform reconstruction, insertion,
resizing, removal, intersection filtering, buffer folding, header suppression,
excerpt/header generation, companion edit projection, wrap-difference spacers,
companion balancing blocks, row summaries, longest-line queries, forward and
inverse point mapping, clipping, streaming point cursors, chunk masking,
newline overflow, row information, sticky headers, IDs and renderer replacement.

The source's SumTree and TreeMap contracts are represented by ordered owning
arrays and an ID map. Cursor locations include both input and output row
positions; left/right boundary bias and zero-height transforms remain explicit.
Incremental synchronization preserves unaffected transform prefixes/suffixes,
expands edits to replacement boundaries, coalesces intersecting edits and
reconstructs affected headers/spacers. Array seeks and summary accumulation are
linear scans, so this representation has higher asymptotic costs than Zed's
balanced trees. This is a performance difference, not a native-service stub.

The `multibuffer` module already present in this repository supplies owned
buffer snapshots, stable anchors, excerpt boundaries, row information and
coordinate conversion. Borrowing uses the types of that module instead of a
second incompatible buffer representation.

## Ownership

Compile with `-ownership`. `BlockMap` owns its snapshots, transform arrays,
custom-block array and ID map. `BlockSnapshot.clone()` creates independent
collection storage and clones `sync.arc.Arc[CustomBlock]` handles; custom blocks
retain their allocation identity across snapshots. Resizing creates a new
CustomBlock while sharing its renderer slot. Removing a block does not destroy
an older snapshot's retained block.

`BlockPlacement.start/end/as_ref`, `BlockMapReader`, `BlockMapWriter`, companion
views, `BlockPointCursor`, `BlockRows`, `BlockChunks`, located blocks and sticky
headers carry explicit V lifetimes. The intersection query returns a borrowed
array-slice reference. Read helpers take `&` receivers, and mutating operations
take `mut` receivers. Native IDs route operations; they do not replace owning
Arc values or borrowed references.

A read of an owning Option through a mutable receiver would take its payload.
The iterator and synchronization code instead calls immutable inspection
helpers which explicitly clone the shared Block handle. Companion writer
inspection similarly clones its owned supplied multibuffer snapshot while
retaining scoped references to the two mutable maps. These copies preserve the
source state and do not consume a snapshot's optional block while reading it.

The consumed renderer map is a `RenderReplacements implements Owned` value,
which makes transfer and destruction explicit at the public V boundary.

Rust's `Arc<Mutex<RenderBlock>>` is represented by an Arc containing a locked
shared renderer slot. Renderer callbacks are owned by another Arc whose
`RenderResource.drop()` invokes the native release callback exactly once.
The shared slot explicitly releases its previous callback during replacement,
and its final Drop releases the remaining callback. The shared lock storage
uses V's shared allocation support. The code contains no unsafe block or
ownership-check suppression.

## Wrap, fold, tab and inlay boundary

`WrapSnapshot` is an owned snapshot supplied by the host. Its `lines` carry
rendered UTF-8 text and row information. The host must supply:

| Callback | Required result |
| --- | --- |
| `make_wrap` | Buffer point to wrap point, preserving left/right bias through inlays, folds, tab expansion and wrapping |
| `to_buffer` | Inverse point projection at the supplied snapshot revision |
| `previous_boundary`, `next_boundary` | Wrap-row boundaries for the underlying buffer row |
| `fold_intersection` | Whether a buffer row intersects a fold |
| `styled_chunks` | Actual wrapped text chunks, styling/diagnostics and byte masks for a requested row range and highlights |

An unconnected callback reports a missing-adapter error or panics at the
required boundary; no native result is invented. `unwrapped_snapshot()` is an
explicit identity adapter for an already supplied multibuffer with no inlays,
folds, tab expansion, soft wrapping or native highlights. It is useful for
plain-text hosts and the executable example; it is not selected implicitly by
an unconfigured native display map. It uses the existing multibuffer chunk
provider, so native styling still follows that provider's contract.

## Companion boundary

`Companion` accepts actual source/target point ranges, per-excerpt row patches,
and counterpart buffer IDs from the parent DisplayMap/diff integration. The
callbacks are `convert_to`, `convert_from`, `convert_rows`, `is_rhs`, and
`counterpart_buffer`; missing callbacks fail explicitly. Patch records retain
source, target and edited excerpt ranges and all constituent point edits.

Spacer baseline calibration, grouping, start/end spacer combination, trailing
spacers, and ID allocation execute locally. Writer insertion creates the
source-supported Above/Below balancing blocks; Near and Replace have no
balancing counterpart. Resize, removal and buffer folds propagate to the
paired map without recursively propagating back. An inverse writer retains a
companion read view so rebuilding its affected range also rebuilds spacers.
The host supplies current multibuffer snapshots when constructing the paired
writer; refreshing the external MultiBuffer entity remains a host operation.

## GPUI renderer boundary

`RenderCallback` receives its retained resource ID, scoped mutable `Window`
and `App` values, and a complete `RenderInput`. That input includes the block
ID, height, line height, indentation padding, x/width, margins, em width,
selection state and editor style. The native callback returns a typed Element
or an error. The provided App and Window are host state contracts, not a
running GPUI window. Element identifiers retain their block family and anchor
identity for the host's native ID conversion.

Balancing blocks call `App.spacer_adapter` with the same rendering inputs and
mutable native contexts. An absent spacer adapter errors. The deliberate
empty renderer returned by `CustomBlock.properties()` follows the source's
`// Not used` callback; it is not used to replace a live CustomBlock renderer.

## Validation commands

```sh
V_COMPILER=/absolute/path/to/v_ownership_serial ./scripts/test_blockmap.sh
V_COMPILER=/absolute/path/to/v_ownership_serial python3 scripts/check_blockmap_ownership.py
python3 scripts/audit_blockmap.py /path/to/pinned/block_map.rs
```

The rejection checks are public-API probes, including escaping cursors/writers,
use after move and moving a snapshot while a cursor still borrows it. Their
result depends on the pinned compiler fixes documented by the repository.
Native behavior fixtures do not establish full GPUI or upstream runtime
integration, and the original Rust test suite is not executed.
