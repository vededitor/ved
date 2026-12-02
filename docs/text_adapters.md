# Text core translation

This module translates rank 73, `crates/text/src/text.rs`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The inventory maps all 268 production bodies and six trait declarations. The seven functions in the test-support-only Buffer impl are excluded. The production debug registry after that impl is included. The indexed comment ledger preserves all 95 comments, including two comments in an excluded test-support helper.

## Implemented behavior

The fragment model retains insertion timestamps, per-insertion byte offsets, dense locators, deletion timestamps, version vectors, affected insertion slices and per-version maximum undo counts. Local visible offsets are converted to full offsets before generating an operation. Remote full offsets include only insertions observed by the operation's version. Unobserved concurrent insertions have zero width in that coordinate system and sort by descending Lamport timestamp at an insertion boundary. A delete affects only text visible to the issuing version. Local branch clocks are allowed to be lower than existing fragment clocks; observed fragments are never treated as concurrent.

Operation delivery records history, blocks later operations from a deferred replica, deduplicates pending timestamps, and drains the ordered pending queue after new dependencies arrive. Undo and redo retain histories, increment saturating undo counts, preserve historic visibility, and publish patches. Nested transaction depth, grouping intervals, grouping barriers, parent transactions, targeted undo/redo and transaction merging are explicit V methods.

Snapshot readers include anchors and bias, prior-version text, edit and range projection, byte/UTF-16/row-column conversion, character boundaries, external character columns, indentation, prefix comparison, line endings and debug annotations. Snapshot edits and fast-forward retain the source's version precondition.

## Ownership

`Buffer` is an owned value with a destructor that cancels unresolved waiters. Snapshots retain an `arc.Arc[FragmentTree]`; shared text retains an `arc.Arc[TextChunk]`. Clones retain allocations, and all structural arrays have explicit independent copies when necessary. Operations, transactions, inserted text, edited snapshots and native subscriptions transfer ownership at value-taking APIs. Immutable readers take `&` receivers and mutations take `mut` receivers.

`TextView['a]`, `LineEndingChunks['a]`, `Edits['a]` and `RopeBuilder['a]` retain explicit borrows of their source storage. Scalar character/byte iteration copies values. Returned string slices are independently owned under V ownership mode. `into_snapshot` retains the Arc-backed snapshot before releasing the consumed Buffer and its pending sender registrations.

Wait tickets and their registrations share `arc.Atomic[int]` state. A ticket's `result() !bool` returns false while pending, true after completion, and an error when the owner abandons waiting. An executor can poll this continuation without a blocking busy loop.

## Missing sibling and native modules

The self-contained Rope adapter stores a shared UTF-8 string; the fragment-tree adapter stores an immutable ordered vector behind Arc. This preserves content, fragment identity and snapshot semantics, but does not reproduce the rope/sum-tree logarithmic complexity or tree-node-level structural sharing. Rebuilt states retain shared text allocations. The original native tree's bulk parallel construction is an implementation detail of the missing sum-tree dependency. Clock, locator and undo adapters implement the dependency operations needed by text.rs.

`SubscriptionCallbacks` is the explicit boundary to the missing subscription Topic/Patch transport. Its subscribe/publish callbacks fail when absent. There is no successful no-op subscription. Native subscription and host tokens are released exactly once through Drop, with shared host leases keeping native context alive. Callback input patches are borrowed; an asynchronous transport must copy them before returning.

Rust generic coordinate traits are represented by explicit `Position` variants and `TextSummary` values containing byte, UTF-16 and both point dimensions. Materialized convenience results accompany lifetime-borrowed cursors. Generic payload association remains available in `summaries_for_anchors_with_payload[T]`.

The debug registry receives an explicit mutable registry and externally supplied type/hash keys. `with_locked` takes the application's mutex and applies the supplied callback under that lock. Caller-specific global registry allocation, callsite identity, hashing and formatting belong to the host; replacement order, occurrence indexes, key removal and anchor conversion are implemented here.

## Validation

The batch workflow compiles every production body using `v -ownership -gc none -no-skip-unused -shared`. `behavior_test.v` exercises translated CRDT algorithms directly. `scripts/check_textcore_ownership.py` verifies move rejection, live-borrow rejection, local-reference escape rejection and positive ownership controls. Actual compiler/test results are recorded by the batch workflow; source mapping coverage alone is not proof of behavioral equivalence.
