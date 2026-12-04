# Fold-map translation

## Source inventory

`foldmap` translates rank **111**, `crates/editor/src/display_map/fold_map.rs`,
from pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` under
GPL-3.0-or-later. All **86 production functions** have entries in
`docs/foldmap_translation_map.json`; all **53 production comments** appear in the
indexed `foldmap/source_comments.v` ledger. The inventory excludes cfg(test)
helpers and the inline test module, while retaining every non-test body and
trait implementation.

The port implements fold insertion/removal, adjacency and overlap merging,
metadata and widths, incremental transform replacement, edit widening and
consolidation, summaries, coordinate conversion and clipping, fold queries,
rows, styled chunks, characters, renderer capture, and fold summary/dimension
arithmetic. The local fold algorithms do not call an external folding service.

## External services

`InlayServices` is the typed boundary for the sibling inlay map and multi-buffer
snapshot. It contains explicit callbacks for summary/point/offset conversion,
inlay-to-buffer mapping, scalar clipping, stable anchor creation and resolution,
anchor comparison, excerpt-boundary validation, row information, and styled
chunks. Each callback borrows a concrete `NativeResource`. An `InlaySnapshot`
owns an Arc of these callbacks and the resource, plus the snapshot's version and
lengths. Clones retain the exact immutable native snapshot. Unconnected callbacks
return errors identifying the missing operation; the infallible Rust-equivalent
methods surface such contract failures as panics rather than inventing text,
anchors, or styling.

The source's external `ToOffset` trait is available through typed
`BufferPosition`/`PositionRange` entry points for byte offsets, buffer offset
wrappers, points, and stable anchors. Point conversion asks the buffer service,
while anchor conversion asks the snapshot's resolver. Byte-range entry points
avoid conversion when the caller already has offsets. Anchor sentinels are
handled locally, and normal anchor order is supplied by the native buffer. The
source's start-ascending/end-descending range ordering and before/after biases
remain part of the fold implementation.

`ThemeService` supplies the application's buffer font and theme colors. The local
`fold_element` builds the complete source container recipe: fold ID, cloned font,
placeholder text color, normal/hover/active backgrounds, extra-small rounding,
and full size. `Font` retains family, features, fallback families, weight, italic
state, and optional owned native descriptors. The host can attach children,
events, and instantiate that recipe with GPUI. Unconnected theme access is an
explicit error.

Fold render functions and custom inlay render functions own their native
captures. Returned `Element` values own any native element resources. A default
fold's callback returns the empty element specified by the source. It does not
pretend to draw a native widget. `ChunkRendererContext` retains cloned native window and application owners,
exposes lifetime-bound borrowed accessors, and carries the maximum width. This
retained-context adaptation avoids storing stack references in a public aggregate. The renderer invokes the original fold callback with the first fold's ID
and original anchor range, including when overlapping folds have merged into a
larger displayed range.

The behavior fixture supplies materialized text and deterministic anchor edits,
with actual owned rope allocations behind each native snapshot handle. It also
provides native allocated callback handles and observes their close counts.
These fixtures are validation inputs, not fallback production services.

## Local policy preserved

Empty fold ranges and ranges crossing an excerpt boundary are ignored before
allocating fold IDs. Fold IDs increase monotonically. Overlapping ranges always
merge for display; touching ranges merge only when both the first fold and next
fold permit adjacency. The earliest fold supplies the placeholder and render
capture. Stored folds remain separate entries so filtered removal can recover
the underlying overlapping ranges. Placeholder equality compares callback Arc
identity, width constraint, and optional collapsed text; it deliberately ignores
the merge flag and type tag, as Rust does.

The incremental synchronization algorithm retains unaffected transform objects,
extends edited regions to transform boundaries, combines overlapping edits,
rebuilds affected folds from resolved anchors, and merges adjacent isomorphic
transforms. Its second pass widens edits through old and new folded regions,
limits widening against neighboring edits, and converts the widened ranges into
display offsets. Version-only changes retain transforms but advance the fold
version. Measured-width updates affect known fold renderer IDs only and generate
display edits only when a width changes.

Edit consolidation sorts by old start ascending and old end descending, combines
touching or overlapping old ranges, and extends the new range to include every
merged edit. Compaction uses the existing allocation. The focused test compares
the native array data address before and after consolidation to check the source
allocation-reuse requirement.

All point columns are UTF-8 bytes. Transform summaries use the concrete
`textrope` summary implementation. Bias chooses the beginning or end of a
placeholder; a point exactly at a fold start stays at that start even for right
bias. Converting a point inside a placeholder directly to a byte offset retains
the source assertion rather than silently treating it as ordinary text.

Fold chunk iteration preserves the source's whole-placeholder behavior: a range
beginning inside a placeholder still yields the complete placeholder and
advances by its complete byte length. Placeholder character masks ignore starts
beyond bit 127, matching Rust's unbounded shift. Native chunks preserve syntax,
highlight, diagnostic, unnecessary, underline, tab and inlay fields, renderer,
and all three masks. Mask shifts and the source's end-mask expression are kept
literally, including its distinction between the original and sliced bit index.
Rows retain the source's seek/skip behavior when traversing folded newlines.

## Representation and ownership adaptations

The source SumTrees and TreeMap are ordered V arrays and a V map. Search and
prefix-summary queries are linear, and snapshot cloning copies the arrays while
retaining native and render owners. This changes complexity and allocation
behavior, but does not outsource local folding policy or substitute a full-file
replacement for the incremental edit algorithm. Equal-key fold sorting is stable
in this representation; the Rust unstable sort does not promise an equal-key
order.

`FoldMap`, `FoldSnapshot`, writers, folds, transforms, chunks, native service
resources, and callbacks use actual owning values and explicit `Drop` methods.
Custom drops release their owned fields directly, including arrays, strings,
captured callbacks, and Arc owners. Stored optional owned payloads use private
zero-or-one arrays with borrowed or owned-clone accessors, avoiding unsafe direct
option projections. Scalar optional widths, tags, and style IDs remain options.

The V `write` method **consumes the map** and returns an exclusive owned
`FoldMapWriter` plus the synchronized result. `writer.finish()` returns the map
for subsequent reads or writes. This expresses the source's exclusive mutable
writer relationship as an ownership transfer and avoids a public aggregate
containing an escaping mutable reference. Dropping a writer without finishing
releases its map. Retained iterators and cursors own snapshot clones, and yielded
chunks/folds own their text and captures. Borrowed `Chunk.text_view`, snapshot
accessors, and renderer-context accessors retain explicit source lifetimes.

Styled native chunks retain the service resource so opaque style identifiers
remain valid after the originating iterator and snapshot have dropped. Render
closures retain their actual function allocation and native resource; they can
be invoked after the fold map and snapshot have been destroyed. Exact strong
counts and native close counts check these paths in addition to sanitizers.
Read-only loops borrow owned array elements explicitly: the current compiler
otherwise clones owned loop variables without releasing those implicit clones.
The bias enum is declared locally because shorthand variants through an imported
enum alias resolve inconsistently in this compiler; explicit conversions at the
rope boundary preserve left/right semantics without changing the compiler.

## Validation

Validation uses the latest managed, unmodified **V 0.5.2** compiler at revision
`e35f54e0b45fc5cfdd5300b29e91a4e329649269`, with
`-ownership -W -gc none -no-parallel -cc gcc`. Every production declaration is
compiled through `-no-skip-unused -shared`. Focused tests cover source-style
golden edit sequences, adjacent and overlapping folds, excerpt filtering,
typed/inclusive removal, coordinate and summary boundaries, rows, edit widening,
width changes, callback capture/release, styling, whole placeholders, long
bitmaps, allocation reuse, retained range iteration, and inlay/buffer composition.

Behavior and positive ownership controls run natively with AddressSanitizer and
UndefinedBehaviorSanitizer. The shared runner disables leak detection; explicit
native resource close counts and Arc counts provide the release checks. Marked
negative fixtures require errors on the exact lines that reuse a consumed map
or return a snapshot borrow from a local owner.

```sh
python3 scripts/audit_top200_batch_111_143.py ../zed-upstream --module foldmap
python3 scripts/validate_top200_batch_111_143.py --module foldmap --sanitizers
```

The validator creates a fresh temporary directory for each compiler invocation.
Commands, diagnostics, native results, sanitizer logs, compiler identity, and the
validated module fingerprint are recorded in
`build/top200_batch_111_143/foldmap/` and
`build/top200_batch_111_143/foldmap_validation.json`.
