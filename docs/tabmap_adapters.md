# Tab map translation (rank 135)

Source: `crates/editor/src/display_map/tab_map.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. All 40 production function bodies
and 60 production comment entries are recorded in `tabmap_translation_map.json`.
The inline source tests and explicitly guarded test helpers are excluded.

## Translated algorithms

The port implements tab-size clamping, the 256-byte expansion boundary,
UTF-8 byte/character accounting, left/right-biased collapse, fold/tab/buffer
coordinate conversion, clipping, partial tab chunk iteration, chunk seeking,
text summaries and summary joining, forward tab-stop scanning, bounded nearby-row
scans, cursor resetting, version changes, expansion-aware incremental edit
extension, overlapping-edit compaction and old/new edit coordinate mapping.

The source's 128-bit masks use two `u64` halves. Character-range counts retain
the source's inclusive end semantics. Chunk scanning retains the 128-byte bound
and supports UTF-8 character boundaries on either side of the split. Language
styling and supplied highlight ranges are forwarded through `ChunkOptions`;
text-summary scans request no tree-sitter or diagnostics styling. `StyleRun`
records are typed stand-ins for already-computed native fold/highlight metadata.

`sync` clones the immutable by-value V input into a mutable work array, then
merges edits in place without reallocating that work array. This is a storage
adaptation to V's mutability rules; edit contents and ordering follow the Rust
algorithm. Width changes replace the whole range; unchanged versions with no
edits remain unchanged.

## Ownership and missing dependencies

`FoldSnapshot` owns immutable `FoldStorage` through real `sync.arc.Arc`.
`TabSnapshot` clones retain that same storage. The required fold/inlay/native
coordinate adapter is a typed callback; its default implementation explicitly
fails. `plain_text_snapshot` is an explicit identity-fold fixture constructor,
not an implementation of the native editor's folding engine. Production hosts
supply folded text, source buffer metadata, style ranges and coordinate mapping.
The lightweight `RowInfo`/`MultiBufferSnapshot` types describe those external
module boundaries; full editor row metadata and native rendering remain external.

Current upstream V does not reject every borrowed aggregate escaping a local
owner. To keep returned objects safe, `TabChunks`, `FoldChunks` and
`TabPointCursor` own cloned snapshot/Arc owners, and each emitted `Chunk` owns
an independent text slice. They may safely outlive their original snapshot.
This adds small chunk copies and some cursor-state copies compared with Rust's
borrowed iterators; it preserves text, positions, metadata and scan behavior.
`Chunk.text_view()` provides an explicit lifetime-checked borrowed string view.
The custom Chunk destructor explicitly releases that string; V custom Drop
replaces automatic field destruction. No owned snapshots are replaced with
untracked raw pointers, and no ownership checks are disabled.

## Validation

Validation uses unmodified V 0.5.2 at
`23a9611d80cba890032708cc9743e115eca3b13e` with `-ownership -W -gc none
-no-parallel -cc gcc`; the all-declaration gate additionally uses
`-no-skip-unused -shared`. Eight focused behavior groups cover Unicode and biased
coordinates, partial chunks and styles, cursor reuse/reset, the expansion
boundary and incremental edits, summaries, 128-bit masks, returned iterators
outliving source snapshots, and explicit styling/highlight options.

Ownership fixtures reject using a fold snapshot after `TabMap.new` consumes it
and returning a string borrow from a local Chunk. The positive control clones
the snapshot and returns a genuinely owning iterator from a local scope.
AddressSanitizer is run with leak detection disabled; it checks memory access
and destruction errors, not total allocation retention in V's standard library.
