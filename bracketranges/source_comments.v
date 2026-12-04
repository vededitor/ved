// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

// Exact production comments; translated explanations accompany the V logic.
// Rust source line 1
//! Bracket pair discovery for [`BufferSnapshot`]s.
// Rust source line 2
//!
// Rust source line 3
//! Bracket queries run per [`RowChunk`](super::row_chunk::RowChunk) and the results are
// Rust source line 4
//! cached in [`TreeSitterData`](super::TreeSitterData) until the buffer is reparsed.
// Rust source line 5
//! Tree-sitter error recovery can produce bogus or incomplete query matches, which are
// Rust source line 6
//! repaired chunk-locally before caching, see [`ChunkBrackets`].
// Rust source line 34
/// A single bracket pair candidate produced by a brackets query, before
// Rust source line 35
/// bogus tree-sitter matches are repaired and color indices are assigned.
// Rust source line 61
/// Identifies a brackets query pattern, unique across all grammars of a syntax map.
// Rust source line 68
/// One delimiter (open or close) of a bracket pair candidate.
// Rust source line 69
/// Ordered by buffer position first, so sorting yields document order.
// Rust source line 80
/// Finds all [`super::row_chunk::RowChunks`] applicable to the given range, then returns all bracket pairs that intersect with those chunks.
// Rust source line 81
/// Hence, may return more bracket pairs than the range contains.
// Rust source line 82
///
// Rust source line 83
/// Will omit known chunks.
// Rust source line 84
/// The resulting bracket match collections are not ordered.
// Rust source line 149
/// Returns bracket range pairs overlapping or adjacent to `range`
// Rust source line 154
// Find bracket pairs that *inclusively* contain the given range.
// Rust source line 160
/// Returns enclosing bracket ranges containing the given range
// Rust source line 180
/// Returns the smallest enclosing bracket ranges containing the given range or None if no brackets contain range
// Rust source line 181
///
// Rust source line 182
/// Can optionally pass a range_filter to filter the ranges of brackets to consider
// Rust source line 190
// Get the ranges of the innermost pair of brackets.
// Rust source line 216
/// Bracket pair candidates of a single row chunk, in the middle of being repaired.
// Rust source line 217
///
// Rust source line 218
/// Tree-sitter error recovery makes bracket queries unreliable in two ways: a query
// Rust source line 219
/// can match one open delimiter against several closes (bogus patterns), and it can
// Rust source line 220
/// omit delimiters that only exist as concrete leaves inside ERROR nodes (incomplete
// Rust source line 221
/// patterns). Affected patterns are re-paired chunk-locally, while trustworthy query
// Rust source line 222
/// output is kept as is.
// Rust source line 259
/// Runs the bracket queries and collects pair candidates overlapping the chunk,
// Rust source line 260
/// marking patterns that pair one open delimiter with several closes as bogus.
// Rust source line 269
// The bounded query drops any pair spanning more than `MAX_BYTES_TO_QUERY`
// Rust source line 270
// (tree-sitter's containing byte range requires full containment), which
// Rust source line 271
// resets bracket depth at chunk boundaries. Every such pair encloses a
// Rust source line 272
// chunk edge, so recover them with two point-sized unbounded queries that
// Rust source line 273
// only traverse the syntax tree spine around each edge.
// Rust source line 283
// Track the close seen for each open delimiter: a second, different close
// Rust source line 284
// for the same open means the pattern's matches cannot be trusted.
// Rust source line 378
/// Bracket queries can omit delimiters swallowed by tree-sitter error recovery.
// Rust source line 379
/// Collects the concrete delimiter leaves inside ERROR nodes and marks the
// Rust source line 380
/// patterns whose query output misses some of them as incomplete (and bogus).
// Rust source line 387
/// Patterns whose open and close delimiters map to exactly one distinct
// Rust source line 388
/// syntax-node kind each, making their leaves recognizable inside ERROR nodes.
// Rust source line 393
// Kinds are observed from this chunk's matches only: a pattern
// Rust source line 394
// alternating several delimiter tokens may pass this check when just
// Rust source line 395
// one alternative occurs in the chunk, and a pattern whose every
// Rust source line 396
// match was swallowed by an error is never recovered at all.
// Rust source line 402
// Syntax leaves cannot distinguish the two roles of delimiters such as quotes.
// Rust source line 487
// Recovery needs both delimiter roles inside this chunk's ERROR nodes;
// Rust source line 488
// a pair split between an ERROR node and a regular node is left as queried.
// Rust source line 495
// A count mismatch means some delimiter genuinely lacks a partner while the
// Rust source line 496
// user is editing; repairing would invent one. Balanced counts can still pair
// Rust source line 497
// unrelated stray delimiters, which is accepted as best-effort recovery.
// Rust source line 525
/// Certain patterns produce bogus or incomplete matches during error recovery.
// Rust source line 526
/// Repairs only those patterns, keeping trustworthy grammar output intact:
// Rust source line 527
/// clean patterns may legitimately pair an open in one chunk with a close in
// Rust source line 528
/// another, and must not be dropped by the chunk-local repair.
// Rust source line 553
/// A cross-product of bogus matches multiply pairs its delimiters, while
// Rust source line 554
/// structural error-recovery pairs stay uniquely paired and can be trusted.
// Rust source line 570
// Tree-sitter represents missing error-recovery tokens as empty nodes.
// Rust source line 575
/// The concrete delimiters of bogus patterns that lie within the chunk, augmented
// Rust source line 576
/// with the ones recovered from ERROR nodes, sorted in document order.
// Rust source line 595
/// Re-pairs the chunk-local delimiters of bogus patterns with a stack walk in
// Rust source line 596
/// document order. A close without any open on its stack gets one inferred right
// Rust source line 597
/// before it, unless the grammar paired it with an open beyond the chunk.
// Rust source line 603
// Map each close to its expected open length (for inferring opens)
// Rust source line 642
// Push all opens before this close onto stack
// Rust source line 652
// Try to match with most recent open
// Rust source line 661
// No open on stack and the grammar offers no open beyond the
// Rust source line 662
// chunk either - infer one based on expected open_len
// Rust source line 698
/// Pairs with a delimiter outside the chunk (boundary queries recover
// Rust source line 699
/// those to keep bracket depth stable across chunks) cannot be verified
// Rust source line 700
/// by the chunk-local stack: the delimiters beyond the chunk are unknown.
// Rust source line 701
/// Trust grammar output for whichever remained unmatched, but only
// Rust source line 702
/// uniquely paired ones: cross-product bogosity multiply pairs delimiters.
// Rust source line 735
/// Drops the bogus candidates that did not survive the repair and adds
// Rust source line 736
/// candidates for the repaired pairs that the queries never produced.
// Rust source line 776
/// Overlapping query patterns can attribute one physical pair to several
// Rust source line 777
/// patterns, both when queried and when repaired. Keeps the first match,
// Rust source line 778
/// following the pattern order in the query.
// Rust source line 791
/// Assigns nesting-depth color indices and returns the matches sorted by open range.
// Rust source line 801
// Certain languages have "brackets" that are not brackets, e.g. tags. and such
// Rust source line 802
// bracket will match the entire tag with all text inside.
// Rust source line 803
// For now, avoid highlighting any pair that has more than single char in each bracket.
// Rust source line 804
// We need to  colorize `<Element/>` bracket pairs, so cannot make this check stricter.
