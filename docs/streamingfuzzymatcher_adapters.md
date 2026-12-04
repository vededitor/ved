# Streaming fuzzy matcher

Port of rank 306, `crates/agent/src/tools/edit_session/streaming_fuzzy_matcher.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

All 18 production functions are mapped. The port preserves incremental line alignment, replacement/insertion/deletion costs (1/3/10), deterministic direction tie ordering, the 80% line-match threshold, 200-row hint tolerance, exact-match precedence, overlapping KMP search capped at two candidates, trailing LF/CRLF range adjustment, snapshot refresh, and incomplete-line alignment extension. ASCII fuzzy comparison retains the Myers/Hyyrö 64-bit block algorithm and lower-bound early exit; the Unicode fallback computes scalar Levenshtein normalization.

## Ownership and sibling adapters

`StreamingFuzzyMatcher implements Owned` consumes a snapshot and owns query text, candidate arrays, and the matrix. It returns independent owned matches. Mutable methods borrow the matcher. Private `QueryLine['a]` borrows prepared text while owning its bit-vector workspace; the private buffer-line iterator uses lifetime-bound ranges into its owned cache.

The public `query_lines()` accessor returns an independently owned `[]string` snapshot rather than Rust's borrowed slice. Current unmodified V accepted mutation of the matcher while a returned array borrow remained live in a negative probe. Cloning the strings at this boundary preserves values safely across subsequent pushes, refresh, or matcher destruction; the additional allocation is an explicit integration tradeoff. No unsupported borrow rejection is claimed. Repeated exact and fuzzy outputs deep-clone candidate line pairs where Rust clones its Vec.

`TextBufferSnapshot` is a typed local replacement for the missing language snapshot API, using immutable owned UTF-8 text plus a version. Byte-column point/offset conversion, line length, and substring checking are implemented. The production matcher is complete; integration with the shared language/rope snapshot remains external. This adapter uses contiguous storage, so its coordinate operations scan from the start rather than using Zed's rope summaries. KMP itself scans bytes directly without allocating a search copy. Unicode whitespace trimming matches Rust's whitespace scalar set.

## Validation

Nine behavior groups cover overlapping ambiguity, CRLF disambiguation, incremental lines and owned query snapshots, fuzzy alignment, line hints and refresh, Myers distances across 64-bit block boundaries, Unicode fallback/whitespace, empty/unmatched queries, and retained snapshots after mutation or matcher destruction.

```sh
TMPDIR="$PWD/build/tmp" "$V_COMPILER" -ownership -gc none -no-parallel -no-skip-unused -o build/streamingfuzzymatcher_tests streamingfuzzymatcher/matcher_test.v
build/streamingfuzzymatcher_tests
```

The batch report records actual execution and compiler revision. Source comments and every production function are indexed in the adjacent JSON manifest.
