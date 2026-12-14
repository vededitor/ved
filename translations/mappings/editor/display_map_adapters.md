# Display map: rank 45 translation and native contracts

This module translates `crates/editor/src/display_map.rs` from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The production scope contains
146 function bodies, one `ToDisplayPoint` trait declaration and 159 comments
through line 2772. Four test/test-support helper functions and the trailing
Rust test module are excluded under `top 200.txt`'s established scope. The exact
source comments are retained in `displaymap/source_comments.v`; adapted V
comments explain ordering and ownership alongside executable algorithms.

## Implemented decisions

`DisplayMap` owns the native buffer/subscription leases, immutable layer
snapshots, crease state, highlighting stores and optional companion binding.
The constructor obtains the buffer snapshot before subscribing, then creates
crease, inlay, fold, tab, wrap and block layers in source order. Synchronization
propagates the changed regions from each layer to the next. Folding, unfolding,
block mutations and inlay splicing retain the source's pre-mutation/post-mutation
synchronizations and the companion update order.

The local V implementation covers companion role/patch selection and balancing
block bookkeeping; copied fold/header state; LSP folding-range replacement;
text and inlay highlight updates; semantic-highlight invalidation; visibility
and diagnostic decisions; display/buffer/inlay/fold coordinate composition;
line boundaries and line-mode selection; contiguous versus isomorphic selection
ranges; clipping; UTF-8 byte columns; diagnostics and invisible-character
highlighting; text runs and newline removal before layout; relative buffer-row
movement; fully replaced tab rows; indentation fold discovery with syntax scope
and closing-delimiter handling; and the public point/row arithmetic.

`clear_highlights_with` deliberately preserves the source's returned boolean:
the Rust implementation ORs the retained-entry predicate into `cleared`.
Changing that behavior would be a bug fix rather than a translation.

## Ownership mappings

| Rust boundary | V representation |
| --- | --- |
| Owned display map, strings, arrays, maps and requests | Owning V values; consuming parameters move them |
| `&self`, immutable layer reads | Explicit `&Type` parameters |
| `&mut self`, map updates | Exclusive `mut` parameters |
| `Arc<HashMap<...>>` text/semantic stores | `sync.arc.Arc`, with explicit copy-on-write store replacement |
| Per-key `Arc<(HighlightStyle, Vec<Range<Anchor>>)>` | An Arc-backed `HighlightSet`; merge preserves the source's unique-versus-shared style behavior |
| Native `Entity` and `WeakEntity` | `NativeHandle` and `WeakHandle` backed by real Arc/Weak resource ownership |
| Companion `Entity<Companion>` and interior mutation | A shared native resource lease plus typed read/update adapters; V receives independent state snapshots |
| Borrowed display point converter | Cursor state contains no retained raw reference; each `converter_map(mut cursor, &snapshot, range)` explicitly borrows its snapshot |
| Owning optional results | A zero-or-one owned array, avoiding aliased optional-owner extraction |
| Returned iterators | Owned batches or explicitly borrowed snapshots; the function map records these API lowerings |

Native handles are constructed with `new_native_handle(id, kind, release)`.
The release callback runs when the final strong owner drops; a weak handle
cannot keep the resource alive. A numeric native ID alone never retains a
resource. Cloning a native handle retains its allocation instead of copying
or recreating the native object.

Ordinary exported functions take explicit receiver parameters, for example
`snapshot(mut display_map)` and `point_to_display_point(&snapshot, point, bias)`.
This preserves the Rust borrow/consume boundary while avoiding the validated
compiler's imported-method cleanup limitations. Small required clone/drop
wrappers forward to Arc operations. No `unsafe` block bypasses ownership checks.

Semantic-highlight replacement, companion binding, renderer replacement and
inlay splicing consume their owning collections. Imported-call probes verify
that their payloads cannot be reused afterward. Block insertion consumes an
explicit `BlockBatch implements Owned` instead of a raw array: construct it as
`BlockBatch{values: blocks}` and pass that owner to `insert_blocks`. The private
block-operation helper borrows this owner and clones entries into its retained
layer request. This avoids the pinned compiler's raw-array forwarding and
cleanup gaps. The input owner and request each release their renderer leases.
A positive imported call, rejected caller reuse and native release regression
guard this specific boundary.

Snapshots retain independent layer data and shared immutable highlights. Snapshot
getters return independent owning values instead of raw aggregate references.

A concrete compiler limitation was found in the initial lifetime-parameterized
converter: escaping a local snapshot was rejected, but moving that snapshot
while the returned converter remained live was accepted. The final API therefore
stores only cursor positions and scalar snapshot identity. Every conversion takes
its snapshot as an explicit borrowed argument. An owning value cannot be reused
at that call after it is consumed. The cursor itself may safely outlive the
snapshot because it contains no reference to its storage. Each new immutable
snapshot receives a process-unique atomic identity; snapshot clones preserve it.
Changing input snapshot resets all five stage cursors and the previous-end marker.
Tests cover this actual public call shape, a direct borrow conflict and snapshot
changes rather than claiming that the compiler enforces the former returned loan.

Optional owned labels use zero-or-one string arrays for fold placeholders and an
owned string plus `has_text` flag for chunk replacements. This avoids unretained
aliases produced by the compiler's borrowed optional-owner extraction shape.

## Missing sibling modules and host callbacks

The `blockmap`/`multibuffer` translations now share the latest upstream V
compiler and apostrophe lifetime syntax. This module retains its typed dependency
snapshots and adapters as explicit integration boundaries. The native host can
bridge those modules, new V implementations, or the remaining Rust services.

All missing callbacks fail explicitly with an error or panic at the unavailable
boundary. They do not report successful rendering, folding or mutation. A host
must install the needed functions before exercising those operations.

| Contract | Required behavior |
| --- | --- |
| `Host.buffer_snapshot`, `subscribe`, `consume_edits` | Snapshot/read the retained MultiBuffer and own its subscription; preserve snapshot-before-subscription ordering |
| `Host.layer` | Dispatch `LayerRequest.kind`/`operation` to the corresponding Inlay/Fold/Tab/Wrap/Block/Crease implementation; return the new immutable snapshot and translated edit regions |
| `LayerSnapshot.forward`, `backward`, `clip` | Perform that layer's actual coordinate projection with the requested bias; columns are UTF-8 byte offsets |
| `LayerSnapshot.isomorphic` | Produce inlay-coordinate ranges covering actual buffer text, excluding inserted inlay text |
| Cursor callbacks | Retain each forward cursor's seek position; the V converter resets all five cursors on backward/overlapping input. Defaults call the provided stateless projection without changing results |
| `Host.companion` | Route the owning target handle to `apply_companion_request` under an exclusive entity borrow; the local V function implements the original update closures |
| `Host.companion_state`, `update_companion` | Read and publish the shared native Companion state; a returned block-layer `companion_state` is propagated through these callbacks |
| `Host.balancing_block` | Implement the sibling `block_map::balancing_block` conversion; an empty batch means no matching companion placement |
| `Host.split_patches` | Implement `patches_for_rhs_range` or `patches_for_lhs_range` selected by the supplied `rhs` flag; retain excerpt mapping and patch semantics |
| `Host.map_anchor_range` | Map a source buffer anchor range through the corresponding multibuffer excerpts; return none when unavailable |
| `Host.query_crease` | Query the external crease-map ordering/priority for the supplied buffer row; the V function implements both explicit-crease handling and indentation fallback |
| `Host.chunks` | Produce BlockSnapshot/custom-highlights chunks with syntax IDs, semantic/explicit overlays, diagnostics, renderer leases and inlay flags |
| `Host.sticky_header` | Produce the external block-map sticky-header excerpt result |
| Unicode callbacks | Implement the sibling invisible classification/replacement and Unicode grapheme segmentation APIs; preserve complete grapheme boundaries |
| `TextLayoutDetails.layout` | Shape text/runs through the native text system; return x positions for every UTF-8 byte column |
| `Host.observe_wrap`, `notify` | Register the wrap-map observer and deliver context notifications |

The layer host retains mutable sibling-map state keyed by `display_map_id`.
`LayerRequest.input` is the lower layer snapshot. The buffer snapshot, edits,
tab size and operation-specific ranges/blocks/inlays/renderers accompany the
request. Mutations return current metadata as well as text. In particular,
block height/placement, disabled headers, folded buffers, replacement input row
ranges, wrap indentation and row information must describe the returned state.
Native renderer arrays and owning request batches retain all resources until
consumed by the host.

`RowRange` is normally half-open. The return value of
`fully_replaced_tab_rows` is inclusive at both ends, matching its Rust
`RangeInclusive<u32>` return type. `HighlightKind` declaration order preserves
the source highlight ordering. A `NavigationOverlayKey` takes a process-unique
native type token, the typed replacement for Rust's `TypeId::of::<T>()`.

`Color` carries normalized RGB channels; native HSLA values must be converted
at the boundary. Overlay composition retains explicit optional style fields,
and transparent inlay foregrounds are alpha-composited with the editor
background before diagnostic overlays are applied.

## Validation

Use the latest upstream V ownership compiler from the
[compiler setup instructions](../README.md#compiler-bootstrap). Earlier compiler
hashes and test results remain historical validation records.

```sh
V_COMPILER=/absolute/path/to/v_ownership ./scripts/test_displaymap.sh
V_COMPILER=/absolute/path/to/v_ownership python3 scripts/check_displaymap_ownership.py
python3 scripts/record_display_map_translation.py /path/to/pinned/display_map.rs
```

All production declarations are checked and compiled with
`-ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared`.
Focused tests use explicit dependency fixtures to exercise source ordering,
UTF-8 projection, cursor reset, boundary/interior inlays, COW highlights,
LSP crease replacement, syntax-aware indentation folding, diagnostic carry
through inlays, invisible highlighting, Arc release/weak expiry and missing
adapter errors. These are new V behavior regressions; the upstream Rust test
module is not included. They do not establish a working native editor GUI.

The ownership fixtures require the exact invalid move/borrow diagnostic at the
intended fixture line, with no unrelated errors. A positive borrowing/cloning
control must compile. Source inventories and comment ledgers verify coverage;
they are separate from behavioral validation.
