# Bracket ranges

Rank 394 translates `crates/language/src/buffer/bracket_ranges.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`d4e257d2ffd9d43954708e4c813ea8e4499e15bb`. All 866 lines are production source:
there are 27 functions and 86 comment tokens, with no inline or standalone tests
to exclude. The translation map and exact comment ledger cover that full source.

## Production behavior

The port executes the bounded query and both UTF-8-clipped unbounded boundary
queries, reconciles each query's grammar indices, drops repeated candidates,
and identifies patterns pairing an open with multiple closes. It walks concrete
leaves inside syntax ERROR nodes, restricts recovery to unambiguous delimiter
kinds with balanced counts, and removes missing placeholder nodes from incomplete
patterns. Repair preserves the source's per-pattern stack matching, inferred
opens, delimiter depth precedence, and uniquely paired cross-chunk exceptions.
Physical-pair deduplication keeps the first pattern. Coloring preserves stable
equal-close ordering, the one-short-delimiter rule, and stable open-range output.

Public discovery retains chunk omission, cache lookup and insert-if-absent,
strict overlap filtering, inclusive UTF-8 adjacency, newline-only exclusion,
maximum syntax-layer depth selection, and the later-pair winner on equal
innermost lengths. Cached results and returned results own independent copies.

## Ownership

`BufferSnapshot`, its data, query batches, candidate collections, bracket matches,
and returned collection wrappers are explicit owning values. Snapshot reads
borrow; internal `ChunkBrackets['a]` borrows the actual snapshot that owns grammar
configuration and syntax nodes. Consuming `into_colorized_matches` and
`BracketMatch.bracket_ranges` release their input owner. `text()` returns an
explicit lifetime-bound borrow and the snapshot destructor releases its owned
data and cache. The cache has a real mutex and is allocated once per snapshot;
its destructor drops cached owners, destroys the mutex, and releases the two
native allocations. The small `unsafe` blocks only release those owned native
allocations and never bypass borrow checking.

Rust's lazy result iterators are represented by owned `BracketMatches` values.
The internal borrowed candidate filter uses owned indices into the borrowed
candidate collection, preserving order without copying or exposing candidates.
Byte ranges and pattern/delimiter keys are copyable scalar records; result
collections remain move checked even when their elements contain only scalars.

## External contracts

`SnapshotData` supplies immutable buffer text, grammar configurations, resolved
row-chunk anchors, syntax layers, and query records. These are executable typed
adapters for the missing text, syntax-map, tree-sitter, row-chunk, and language
modules. The default `query_records` provider filters already-produced query
records by the requested byte extent and the same centered containing-byte
window used by the pinned syntax-map implementation. Applications replace the
`QueryProvider` callback with their actual Tree-sitter query service; this port
does not parse source text or run a grammar by itself. Each batch explicitly
supplies its grammar ordering. Its grammar indices refer to configured grammars
in the immutable snapshot. Capture indices, node kinds, absolute byte ranges,
node child indices, error flags, and layer depths are supplied by that service.

The row-chunk adapter selects supplied chunks touching either endpoint row and
returns them by chunk ID, matching the source service's inclusive row-edge
selection. Anchors are already resolved into offsets for this snapshot. The
public discovery API takes byte ranges; external `ToOffset` implementations for
points and anchors should resolve their coordinates before calling it. The local
previous/next-offset behavior clips across whole UTF-8 scalars.

Typed set adapters retain unique keys in vectors; the source's unspecified hash
iteration order is not an API guarantee. This preserves local results while
using linear membership checks. Delimiter-depth and pair-count tables remain
maps. Stable sorts include the original sequence index as an explicit tie key.
These collection and parser boundaries are integration/performance limitations,
not replacements for any local repair or colorization branch.

## Validation

The 14 focused behavior groups cover cache ownership and omission, all three query
requests, large cross-chunk spans, UTF-8 clipping, bogus cross-products, inferred
open widths and depths, cross-chunk trust, balanced and ambiguous ERROR recovery,
grammar reordering, physical-pair deduplication, stable color ties, range and depth
filters, returned-owner lifetime, and 48 generated balanced UTF-8 documents
compared with an independent reference stack. Four negative fixtures require moved
snapshots, moved result collections, moved individual matches, and escaping text
borrows to be rejected on their marked lines. The final batch receipt records
compiler identity, sanitizer results, counts, and file fingerprints.
