# Highlight cache translation (rank 815)

All nineteen production functions and the original cycle-prevention comment are mapped. The implementation includes chunk-wise FxHasher keys, exact text verification after hash lookup, clipping highlight runs, grammar-map freshness checks, size accounting, separate text and chunk budgets, LRU recency, replacement cost adjustment, oversized-entry rejection, eviction and clearing.

Real `sync.arc.Arc` and `Weak` preserve the important ownership difference: text cache entries retain weak grammar references to avoid grammar/cache cycles, while returned highlights and chunk cache entries retain strong references. Payload cloning retains Arc allocations. Explicit aggregate destructors release those Arc/Weak fields and clear nested owning arrays; tests verify that clearing the final chunk owner releases its grammar and that text entries cannot revive a dropped grammar.

The sibling `Grammar`/`HighlightMap` contract is represented by an identity and atomically updated revision. The language host supplies these identifiers. Cache access uses V exclusive mutable receivers in place of Rust's internal mutex and shared receivers; no public API permits concurrent aliased mutation. This narrows the borrowing API while preserving serialized cache operations. A caller that needs shared concurrent access must serialize access in its host. The source's consuming iterator is an eagerly collected owned run array. LRU lookup returns an owned Arc clone instead of a reference into an array that an insertion can relocate.

The supplemental FxHasher byte implementation is reused from the repository's already translated `gpuiplatform/hashes.v` (rustc-hash 2.1.3); each source chunk is a distinct write and finish rotates the accumulator as in the original hasher. Budgets use V representation sizes with the same key/value/cost and approximate four-pointer node accounting.

Tests cover LRU eviction and replacement, oversized and zero-cost entries, clear, run clipping, atomic revision invalidation, hash collision text checks, multiple grammar sources, weak-cycle prevention, strong chunk ownership and UTF-8 chunk matching. Imported ownership controls prove insertion consumes highlights and explicit Arc clones preserve live owners.

Text-cache insertion derives weak sources through a borrowed `SourceEntry`
helper. This preserves the owning `ResolvedHighlights` returned to its caller,
including when all twenty modules are compiled together. The imported
`positive_text_insert` fixture covers this exact public API and checks retained
grammar ownership and subsequent invalidation.
