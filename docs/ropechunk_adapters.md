# Rope chunks

Rank 344 translates `crates/rope/src/chunk.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob `961bfbe4c8786ef9052b8d0008af7d804ad2e548`. The 49 production functions occupy lines 1–820; the inline test module at lines 821–1249 is excluded. All 30 production comment tokens are preserved in `ropechunk/source_comments.v` and indexed in the translation map.

## Logic and ownership

The production bitmap remains 128 bits, represented by two `u64` limbs. Masks, unbounded shifts, bit counting, and the source's branchless bit-selection algorithm retain their full-width behavior. The port includes construction, append/prepend, splitting and slicing, byte/character/UTF-16 summaries, line and point conversions, clipping, boundary diagnostics, and stateful tab iteration. The small `u16` bitmap used only by Rust's tests is not used for production.

`Chunk` is an owning, clonable value with explicit destruction of its string storage. The heapless Rust string is represented by an owned V string with the same 128-byte capacity check and a valid-UTF-8 input contract. `ChunkSlice['a]` contains actual `&'a Chunk` and `&'a string` borrows; addressed string slices retain their owner's lifetime and backing bytes. Text is exposed through borrowing `text()` accessors. `split_at` returns a `SplitResult['a]` with `left()` and `right()` views so that both projections retain the root chunk loan. Converting a slice into a chunk copies the text into a new owner. `Tabs` is an owning iterator even though its state consists of scalar bitmaps. A mutable `CharacterCount` wrapper represents the source's mutable scalar output argument to `longest_row`.

## External contracts

`Point`, `PointUtf16`, `OffsetUtf16`, `TextSummary`, `Unclipped`, and `Bias` are typed value adapters for the sibling rope and sum-tree modules. Integer offsets are V collection indices. The text boundary helpers implement the UTF-8 contracts of the Rust string methods. Normal builds retain debug coordinate failures; `-prod` builds log and take the source's fallback branch. Logging writes diagnostics to standard error through the logging adapter.

The missing `unicode_segmentation::GraphemeCursor` dependency is represented by a `GraphemeBoundary` callback. `clip_point` uses an executable adapter backed by upstream V's Unicode 13 grapheme tables. `clip_point_with_boundary` accepts a boundary implementation matching the application's chosen Rust dependency version. All local clipping control flow, ASCII fast paths, directional movement, and UTF-16 surrogate handling are implemented. Unicode versions newer than V's table may produce different default grapheme boundaries until that external service is connected.

## Validation

The 11 focused behavior groups check full-width masks and bit selection, Unicode construction, append/prepend, borrowed splits, UTF-16 round trips and surrogate clipping, grapheme clipping, tab positions, 64/128-bit edges, invalid boundary recovery, copied chunks that survive their source owner, and views returned from a caller-owned chunk. Five negative fixtures require rejection of chunk reuse after transfer, tab-iterator reuse after transfer, and escaping text, slices, and split views. The final batch report records results, compiler identity, and file fingerprints.

```sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -ownership -no-parallel -no-skip-unused -cc gcc -gc none -o build/tmp/ropechunk_behavior ropechunk/behavior_test.v
build/tmp/ropechunk_behavior
python scripts/audit_top400_after300_batch2.py ../zed-source --module ropechunk
```
