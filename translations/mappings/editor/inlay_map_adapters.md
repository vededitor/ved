# Inlay map: source translation and integration boundaries

Rank **102** translates `crates/editor/src/display_map/inlay_map.rs` from Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The exact source contains 101,695 bytes and
2,706 lines. Its production prefix has **57 function bodies and 42 comments**; the
`randomly_mutate` and test-only `text` helpers and the inline test module are excluded.
The source inventory records the excluded helpers rather than counting them as translated.

The V implementation retains the source's transform summary arithmetic, passthrough fast path,
version handling, trailing-excerpt invalidation, incremental edit patches, insertion ordering,
invalid-anchor filtering, UTF-8 coordinate conversions, clipping around biased inlays, streaming
range mapping, row iteration, highlighted chunks, and REPL/color render decisions. All production
function bodies, five macros, seventeen closures, and seven derive sites have source maps.
Original comments are in `inlaymap/source_comments.v`; adapted V comments remain beside their
implementations.

## Dependency boundaries

| Rust dependency | V representation and host responsibility |
| --- | --- |
| `MultiBufferSnapshot` | `BufferSnapshot` retains an immutable `BufferData` through `sync.arc.Arc`. The host supplies valid UTF-8 text, edit/non-text/trailing-excerpt counters, resolved anchors, row descriptors, and materialized styling spans. |
| CRDT `Anchor` | `Anchor` is a copyable identity, fallback offset, and bias. Nonzero IDs resolve through the snapshot's anchor table. The host must preserve ordering, supply updated offsets, and mark invalid anchors. Zero IDs provide fixed-offset anchors for standalone use. Missing nonzero IDs are invalid and are not displayed by sync. |
| `SumTree<Transform>` | An immutable `TransformTree` array retained by `Arc`. Searches and prefix summaries scan the array; the ordering and arithmetic are preserved, but this adapter does not provide SumTree's asymptotic performance. Sync rebuilds affected regions and retains snapshot isolation. |
| `Rope` and text chunks | Owned UTF-8 strings and 128-bit character/tab/newline maps. Yielded chunks explicitly copy their slices; they can outlive their iterator. UTF-8 and UTF-16 summaries retain the source's fields and coordinate units. |
| `text::Patch` | Ordered edit insertion drops empty edits and merges overlapping/touching old ranges, updating both old and new endpoints. |
| `CustomHighlightsChunks` | Materialized language, text, and semantic spans from the host. Chunk splitting retains span boundaries and language-aware decisions. `Style` identifies a native style; ordered `style_layers` preserve the native composition order for the host to apply. Inlay highlight layers must follow the host's sorted HighlightKey order. |
| GPUI render closures | `ChunkRenderer` owns a real `Arc<RendererCapture>`. `render(theme)` creates a typed `RenderPlan` with the original layout, text trimming, colors, border, and size decisions. `UiHost.draw` is the native element integration point. `MissingUiHost.draw` returns an explicit unavailable-service error. |

The materialized buffer and styling types are adapter contracts, not implementations of the
editor's CRDT, syntax services, or native GPUI renderer. They let the translated source-local
logic compile and run independently without pretending those dependencies are connected.

## Ownership

Validation used the latest unmodified upstream V at that time,
`bd8add2a9f4aafe06f3fa2e1d6d0cdcf48d63365`, with `-ownership`. For new builds,
refresh the latest compiler with `bash scripts/update_v.sh` and use the resulting
`build/toolchain/v/v`; the recorded revision is validation provenance, not a pin.
Read operations borrow `&` parameters and mutation uses `mut`. Constructors consume their owning
inputs. Inlay text, chunk slices, highlight arrays, and returned edit arrays have real V ownership.
Immutable buffer/tree snapshots and renderer captures use `sync.arc.Arc`, not numeric reference
counts in an adapter. Snapshot and buffer destructors explicitly release their Arc fields.

The pinned compiler accepted moving a snapshot while an aggregate returned by a method still
held its reference. Adding a named lifetime, `Owned`, an explicit-reference constructor, and
explicit snapshot destruction did not reliably retain that loan. The public API therefore returns
**owning views**: cursors and iterators retain cloned immutable snapshot Arc owners, chunk iterators
also clone highlight descriptors, `deref()` returns a cloned `BufferSnapshot`, and hint/current-inlay
views return explicit owned clones. These values preserve the original immutable contents and
remain valid after the source scope ends. Mutable iterator types use `Owned`, so moving the cursor
makes its former binding unusable. No public view or iterator returns an unchecked raw reference.
The source map records this allocation/lifetime adaptation; it is not a claim that the compiler
rejected the earlier borrowed-aggregate shape.

Retain **both owning values** returned by constructors and mutations when using this compiler.
Discarding an owning tuple slot with `_` can omit its destructor. For example, bind both the map
and snapshot from `new_inlay_map`; do not use `_, snapshot := ...`. The shipped runtime validation
binds its returned owners and checks last-owner release with weak references. This is a compiler
limitation, not a reason to suppress ownership diagnostics or change the compiler.

## Validation

From the repository root:

```sh
V_COMPILER=/path/to/v TMPDIR=/path/to/writable/tmp bash scripts/test_inlay_map.sh
V_COMPILER=/path/to/v TMPDIR=/path/to/writable/tmp python3 scripts/check_inlay_map_ownership.py
V_COMPILER=/path/to/v TMPDIR=/path/to/writable/tmp bash scripts/sanitize_inlay_map.sh
python3 scripts/record_inlay_map_translation.py /path/to/zed/crates/editor/src/display_map/inlay_map.rs
```

The build links every production declaration using `-ownership -W -gc none -nocache
-no-parallel -no-skip-unused -shared`. Ten behavior groups cover UTF-8 mapping/clipping, biased
co-located inlays, exact insertion/removal patches, multiline rows and streaming ranges,
multiple edits inside one transform, invalid anchors, empty/trailing-excerpt handling,
highlight precedence and bitmaps, renderer capture lifetime, and retained iterator lifetime.
Four negative fixtures require the intended move/borrow diagnostic at the expected line; two
positive controls compile and execute. The sanitizer run checks invalid accesses and frees with
leak detection disabled. Separate weak-reference assertions check final release of the shared
snapshot and renderer allocations. These checks do not claim complete native-editor integration
or allocator-wide leak freedom for V's standard library.
