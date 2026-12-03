# Columnar selection translation and ownership

`columnarselection` translates rank 93, [`crates/editor/src/columnar_selection.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/columnar_selection.rs), from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. Its production prefix is lines 1–600. All **22 production bodies**, **4 macro sites**, **18 production closures**, and **3 derived-trait sites** are mapped to V. The three explicitly test-only helpers, two guarded work-counter closures, and the trailing Rust test module are excluded under `top 200.txt`'s scope policy. The exact production prefix contains **zero comments**; the empty original-comment ledger is intentional. Adaptation comments accompany the translated algorithms. Source and editor Cargo identities and the GPL-3.0-or-later license are recorded in `columnar_selection_upstream.json`.

## Public API

```v
columns_for_ranges(snapshot &DisplaySnapshot, ranges &[]PointRange) ColumnResults
points_for_rows(snapshot &DisplaySnapshot, queries &[]RowQuery) PointResults
```

Both calls borrow the snapshot synchronously and return explicit owning wrappers for their arrays. `ColumnResults` and `PointResults` implement `Owned`; their arrays are private and their borrowed `len()` and `at(index)` methods return scalar copies. They expose no borrowed array or slice. All borrowed cursor/carrier types are module-private. `PointResult{valid, value}` is the scalar representation of Rust `Option<(Point, Point)>`; `value` contains `start` and `end` Points. `example_summary()` exercises real ASCII batching and row-end clipping and needs no external Unicode or native UI service.

## Behavior implemented in V

The port implements endpoint batching and sorting, independent answers in input order, range normalization, invalid/empty selection handling, monotone grapheme-column traversal, UTF-8 flooring, independent cursor forks, reverse traversal, saturating ASCII movement, lazy nonempty chunk polling, tab-control substitution, binary chunk lookup, two-scalar joins, resumable Unicode cursor queries and pre-context provision. Point recovery retains fold-placeholder retreat, virtual-text canonicalization, hidden block-row rejection, original-buffer grapheme validation, cross-buffer-row cursor reuse, and the previous endpoint frontier.

One-element `BufferRowCursor` arrays represent mutable Option slots: `pop()` transfers a row cache when its forward slot becomes the backward slot. They do not clone strings or share mutable cursor state. Two-scalar bridge extraction reads at most eight UTF-8 bytes rather than scanning full chunks.

## Required sibling snapshot adapters

`DisplaySnapshot` owns `tab_rows`, `buffer_rows` and `ProjectionHost`. Each `SnapshotRow` owns its `InputChunk` records and an external `GraphemeProvider` implementation. The snapshot constructor is responsible for the source sibling APIs:

| Contract | Required behavior |
| --- | --- |
| `tab_rows[].length` | Expanded tab row byte length, from `TabSnapshot::line_len`. |
| `tab_rows[].ascii` | Whether the fold-row text summary has equal byte and character counts. |
| `tab_rows[].chunks` | Tab chunks in row order with `is_tab`, language tree-sitter styling and diagnostics disabled, and no highlight overlays. |
| `buffer_rows[]` | Original multi-buffer line byte length, byte/character summary, and UTF-8 chunks for the complete row. |
| Projection callbacks | The source tab/fold/buffer/display projections with `Bias::Left`. |
| `placeholder_range` | Fold-placeholder range at the given fold point, or `none`. |
| `is_block_line` | The original display snapshot block-line predicate. |

Every UTF-8 chunk must be scalar-aligned. Nonempty chunks must cover exactly the declared row length, and an expanded tab chunk must contain at most 128 bytes, matching the source's fixed tab-control buffer. Empty chunks are skipped lazily. `identity_host()` is an explicit convenience for unprojected plain-text snapshots; it is not a substitute for the sibling adapters of a real editor display map. Missing projection callbacks panic with an explicit missing-adapter message.

## Required Unicode adapter

`unicode_segmentation::GraphemeCursor` belongs to another crate. `GraphemeProvider` preserves its operation boundary rather than replacing it with a different Unicode version:

- `new_cursor` initializes extended-grapheme state at a clamped byte position.
- `set_cursor` resets the native state for the requested byte position.
- `query` performs `next`, `previous` or `check`, updating the offset as the Rust cursor does and returning a boundary, no boundary, a pre-context request, a directional chunk request, or an invalid-offset result.
- `provide_context` borrows the requested preceding UTF-8 slice for the duration of the call.

`GraphemeState` is copyable scalar state with a fixed payload for categories, regional-indicator counts, pre-context positions and resumption flags. A provider must preserve independent clone semantics and must not encode owning pointers or retain references to text/context, including the temporary join bridge. `MissingGraphemes` allows ASCII paths to run but explicitly panics when Unicode querying is requested. A real Unicode provider remains an integration dependency.

The behavior suite supplies a fixture provider with known grapheme boundaries and forces chunk and context continuations. It verifies combining marks split across chunks, four-byte emoji, tab-control separation, buffer-boundary checks and cursor forks. This validates the translated protocol and algorithms; it does not claim to implement the missing Unicode library.

## Ownership and compiler verification

The private `ColumnarSelectionRows['a]` stores `&'a DisplaySnapshot`. Private `RowText['a]` and `RowChunks['a]` store `&'a SnapshotRow`; source strings are borrowed through those owners. The `@[heap]` annotations provide stable referenced addresses required by V's ordinary checker. They do not transfer ownership of a snapshot into the query. Endpoint, result and cache arrays are owned V values. A join bridge copies at most eight bytes and is borrowed synchronously by the provider. Read-only methods use borrowed receivers, mutations use `mut`, and returned results transfer their storage.

The unmodified V compiler at `951e94037d43e542dceacd81c915e51c9a70d8c9` rejects moved snapshot/cache/result-owner reuse and both local-snapshot/local-row escapes at the intended lines. It accepts moving or replacing a snapshot while a returned borrowed carrier still exists, even with an explicit lifetime or a no-op Drop marker. **The public API does not expose those carriers or their constructors:** it scopes their full use inside a borrowed call and returns only owned results. The private implementation never modifies or moves the snapshot. Bare scalar arrays can also alias in this compiler, so the public results wrap their private arrays in explicit `Owned` structs. Both function-returned result owners have move-reuse rejection probes. The two internal compiler gaps and the separate public visibility gate are recorded honestly; visibility failures are never counted as ownership rejections. No compiler suppression, unsafe escape, or compiler modification is used in this module.

## Reproduction

```sh
python3 scripts/record_columnar_selection_translation.py /path/to/pinned/zed/crates/editor/src/columnar_selection.rs
V_COMPILER=/path/to/v_ownership bash scripts/test_columnar_selection.sh
V_COMPILER=/path/to/v_ownership python3 scripts/check_columnar_selection_ownership.py
v -ownership -gc none -cc gcc -enable-globals -nocache -no-parallel -no-skip-unused -shared -o libcolumnarselection.so columnarselection
v -ownership -gc none -cc gcc -path "$PWD|@vlib|@vmodules" run examples/columnar_selection
```
