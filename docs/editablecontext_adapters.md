# Editable context

Rank 337 translates `crates/edit_prediction_context/src/editable_context.rs` at
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob
`ce275191417bab19eb40fe82d99d47cb5d8700eb`. All 31 production functions and 50
comment tokens in lines 1–989 are mapped. The inline Rust test module at
lines 990–1238 is excluded from the production inventory.

## Behavior

The collectors preserve cursor/current-file priority, edit-history ordering,
full-file deduplication, Git-log selection and its 10-file/10,000-row limits,
oracle snippet expansion, and BM25 ordering. Oracle snippets are collected before
BM25; oracle full files follow it. Missing files, invalid rows, failed opens,
nonlocal Git contexts, and failed Git indexing follow the source's respective
skip and logging branches. File lookup first uses the supplied path, then the
path with its first component removed when that fallback is nonempty.

All local range logic is implemented: anchor resolution, whole-line conversion,
bounded block snapping, overlapping priority segments, bridges across gaps of
at most three rows, and equal-order coalescing with source-priority ties.
Byte-budget selection sorts candidates by order/file/excerpt, counts only
previously uncovered rows using UTF-8 byte lengths, skips wholly covered or
oversized candidates, and retains independently owned selected results.

Oracle padding performs the source's inclusive 10–40-row calculation after
calling `ContextHost.hash_path_row_salt`. That callback must reproduce the
pinned Rust combination of `Path::hash`, `u32` row and salt hashing, and
`collections::FxHasher`. There is deliberately no substitute hash algorithm in
production. The test host uses explicit predictable hash values to verify the
local padding bounds and ordering, not as a claim of Rust hash compatibility.

## Ownership

`CollectionInput` consumes the project, active buffer, history, oracle targets,
and selected sources. Entities and retained paths/text use actual
`sync.arc.Arc` ownership. Collectors borrow host services and clone a strong
handle only when retaining it. `RangesByBuffer`, `BufferRanges`, and
`CollectionInput` have explicit destruction; collector completion releases
temporary entity captures before returning. Opened result wrappers, skipped duplicate
handles, and completed snapshots are explicitly released at their consuming
boundaries. Returned `RelatedFiles` and nested
excerpts own their storage and survive the host and snapshots that created them.
Budget filtering clones Arc handles, preserving shared text/path identity.
The bytes inside `SharedText` are private and exposed by the explicit lifetime
borrow `shared_text_value(&owner)`, retaining the actual Arc handle's provenance.

The buffer-keyed collection uses unique entity IDs in a vector. Ordering between
equal-priority files is unspecified by the source HashMap, so this adapter's
deterministic insertion order is not an additional ordering guarantee. Scalar
points, anchors, ranges, orders, and source labels are value records. Snapshot
text-range extraction copies bytes into an independent string owner.

## Missing-module boundaries

`ContextHost` declares the external GPUI/project/entity, BM25, Git-log, file/path,
logging, and exact hashing services. The collectors are generic over a concrete
host, avoiding mutable-interface boxing and its extra retained entity owner.
The `await_*` callbacks return completed operation results in the same sequence
as the Rust awaits. A host must bridge the application's task executor and UI
update boundary; this module does not implement the GPUI event loop, concurrent
task scheduling, cancellation, or Git/BM25 retrieval itself. The adapter therefore
provides a sequential completion interface, not an independent asynchronous
runtime.

`BufferSnapshot` supplies immutable text, line starts, and stable-anchor position
overrides. Applications resolve CRDT anchors into the corresponding snapshot;
`AnchorBias` preserves before/after choices. `FileLocation` supplies Unix-style
worktree and file components. Host path callbacks retain platform-specific
component removal, relative-path validation, and project lookup semantics. The
local good-block-start predicate follows the pinned
`zeta_prompt::multi_region::is_good_block_start`; whitespace trimming follows
Rust's Unicode whitespace set.

## Validation

The 12 focused behavior groups instantiate the generic collectors with a concrete test host,
so all production collector branches are type checked with ownership enabled.
Behavior groups cover range splitting and bridging, source priorities, Unicode
snapping, anchor resolution, byte budgets, collector order, path fallback,
errors, deduplication, exact Arc retention, and results surviving their host.
Four negative fixtures require moved inputs, moved range collections, moved filtered
results, and escaped Arc text borrows to fail on their marked lines. The final
batch receipt records the exact compiler revision, test counts, sanitizer
results, and file fingerprints.
