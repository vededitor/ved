# Streaming character and line diff

Port of rank 383, `crates/streaming_diff/src/streaming_diff.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

All 21 production functions are mapped. Character diff retains column-major rolling scores, insertion/deletion weights (-1/-20), exponential rewards for equal runs, score tie ordering during backtracking, Unicode byte lengths, coalesced operations, and consumed finalization. Line diff preserves buffered insertion/deletion, common-suffix cancellation, newline boundary classification, sorted changed rows, and final kept rows. Every production comment appears in the source-comment ledger.

## Ownership and sibling adapters

The diff owns rune buffers, score storage, and equal-run workspaces. Push borrows incoming text; returned operation arrays own inserted text. `finish` consumes a character diff, matching Rust `self`. Line-diff methods borrow the diff mutably and the source rope immutably.

`Rope` is a typed stand-in with owned immutable UTF-8 text and byte-column `Point` conversion. Its range is one contiguous chunk. Rope integration and fast summarized coordinates remain external. Rust BTreeSet rows use maps whose keys are explicitly sorted for output. Small enum payloads use a scalar discriminator and equivalent fields. Rust's private disjoint mutable column-slice pair becomes checked column indices used only while the matrix is exclusively borrowed; this avoids introducing aliasing references. Equal-run workspace values are swapped in place, retaining ownership of each allocation.

## Validation

Eight behavior groups cover reconstruction over varied chunk sizes and Unicode edits, equal-run behavior/final deletion, matrix layout, first/last-line deletion, newline insertion/deletion, middle-line replacement, Unicode common-suffix cancellation, and unchanged rope completion.

```sh
TMPDIR="$PWD/build/tmp" "$V_COMPILER" -ownership -gc none -no-parallel -no-skip-unused -o build/streamingdiff_tests streamingdiff/diff_test.v
build/streamingdiff_tests
```

The enclosing batch report records actual run results and compiler revision. The source-recording script regenerates exact function/comment mappings from the pinned upstream files.
