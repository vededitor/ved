# Editor selection translation

`editorselection` translates rank 95, `crates/editor/src/selection.rs`, from Zed
commit `1ee5d079e0c70319134f3579db345be210b808bb`. All 2,822 source lines are
production: 67 function bodies, 73 comments, 10 macro sites, 134 closures and
one separate async block. There are no excluded test helpers. The source and
this modified translation use GPL-3.0-or-later, verified against the pinned
editor Cargo manifest. The adjacent provenance and translation-map JSON files
record exact hashes, source positions and executable V symbols.

## Implemented behavior

The V editor implements selection synchronization handlers; generic selection
mutation and deferred effects; live-anchor refresh; remote updates; marks and
selection ends; line selection and splitting; match selection in both
directions, wrapping and whole-word/case options; enclosing symbols, syntax
expansion/shrinking/siblings, delimiter selection and bracket motion; undo and
redo; mouse clicks, drag/extend/end and rectangular selection; and cursor-group
growth, reversal, projection and invalidation. All these algorithms execute in
the module. They are not placeholders forwarding the selected source to a
native editor.

`source_comments.v` is an exact, source-indexed comment ledger. Explanatory
comments beside the V logic explain ownership, selection granularity, folded
coordinates, line-end rules, primary-cursor ordering, rectangle geometry and
deferred effects. `record_editor_selection_translation.py` reproduces all
records and verifies that every mapped symbol exists.

## External contracts

| Boundary | V representation and required native behavior |
| --- | --- |
| MultiBuffer/DisplaySnapshot | `Snapshot` owns text and immutable row, anchor-resolution, fold, syntax and bracket records supplied by the host. Offsets are UTF-8 byte positions. `resolved_anchors` supplies CRDT resolution for older version/offset pairs; invalid anchors are listed explicitly. |
| Language-aware word boundaries | The native host supplies complete `word_ranges`. The `text_fixture` utility is explicitly an unwrapped monospace fixture, with a simple ASCII/non-ASCII-byte word classifier; it is not a language parser. |
| Font shaping and wrapping | `LayoutRow` supplies byte boundaries and shaped x coordinates, block-line flags, widths and underlying buffer-row identity. Native hosts must supply actual font/layout data. The V rectangle logic uses these coordinates and em-width overshoot. |
| Logical columns, folds, tabs and graphemes | `Snapshot.columnar` owns the real rank-93 `columnarselection.DisplaySnapshot`. Scoped calls borrow it and return owning result wrappers. Projection and grapheme providers remain that module's explicit external contracts. Missing columnar snapshots panic with a descriptive missing-adapter error. |
| GPUI/clipboard/collaboration | `Host.requests` contains typed, owned pending `Effect` records. The native host consumes them on the appropriate thread. Queueing a request does not claim that a GUI, clipboard, collaboration hub or database effect has completed. |
| Selection synchronization | The host installs the two requested subscriptions and routes events to `receive_sync_change` and `send_sync_change`. `SyncSubscription` shares a `SubscriptionState` through `sync.arc`; final destruction calls the explicitly supplied native unsubscribe callback. Native peer IDs retain Entity identity. |
| Syntax and delimiters | A Tree-sitter/language adapter supplies nested syntax nodes, sibling links, symbol ranges and bracket pairs. The selected-source traversal, tie-breaking and selection-history rules execute in V over those records. |
| Aho-Corasick | Selected-source calls build one pattern, which the portable matcher supports with byte matching and ASCII-only case folding. Single empty patterns yield zero-width boundaries. Multiple-pattern construction returns an explicit missing-Aho-adapter error, because standard Aho-Corasick's earliest-ending match semantics must not be replaced silently with leftmost scanning. |
| Selection persistence | A pending persistence effect owns snapshot-resolved selections, editor/workspace IDs and a generation. The executor supplies `SERIALIZATION_THROTTLE_TIME` and `EditorDb.save_editor_selections`. It checks `persistence_request_is_current` before dispatch, then reports completion through `finish_persistence`; errors include editor/workspace context. New generations cancel replaced pending work. |

`unfold_inclusive` and `unfold_autoscroll` preserve the two native unfold
arguments independently. Restoration requests contain buffer point ranges;
database requests contain snapshot-resolved byte-offset selections. Primary
clipboard requests are enabled only by a Linux/FreeBSD-capable host.

## Ownership

Compile with `v -ownership`. `Editor`, `Snapshot`, queries, deferred effects
and owned arrays/maps are inferred owning aggregates. Immutable access uses
borrowed parameters/receivers, mutation uses exclusive `mut` receivers, and
returned text/selection payloads own independent storage. Generic selection
callbacks execute exactly once and return their generic result. Internal
replacement closures capture independent selection payloads.

History entries share immutable `SelectionSet` allocations through `sync.arc`;
cloning a history entry increments the same allocation's reference count.
Dropping a joined subscription releases the two native handles once, when its
last shared owner disappears. No snapshot reference is stored in queued
effects or returned as a public borrowed carrier.

The tested unmodified V compiler at
`951e94037d43e542dceacd81c915e51c9a70d8c9` rejects use of moved editor, snapshot
and history owners, and rejects returning a history Arc borrow after the
owner's scope ends. It currently accepts an arbitrary user-written function
that returns `&local_snapshot`; the probe records this compiler gap instead
of treating it as a passing rejection. The module exposes no such borrowed
return API. The rank-93 bridge also uses scoped operations and explicit
owning result wrappers to avoid exposing the known returned-carrier and
fresh scalar-array move gaps. Query results use a private-array `MatchResults`
owner with borrowed `len()` and scalar-copy `at()` accessors; internal raw
selection-array helpers remain private.

## Reproduce validation

```sh
V_COMPILER=/path/to/v_ownership bash scripts/test_editor_selection.sh
V_COMPILER=/path/to/v_ownership python3 scripts/check_editor_selection_ownership.py
python3 scripts/record_editor_selection_translation.py /path/to/zed/crates/editor/src/selection.rs
```

The behavior executable covers matches, wrapping, whole-word precedence,
history, initial primary-cursor preservation, case folding, line boundaries,
mouse granularity, logical/display cursor groups, syntax and brackets,
deferred effect batching, remote-effect suppression, CRDT anchor refresh,
owned history snapshots and subscription sharing. The whole-module build
uses `-no-skip-unused -shared` so uncalled production declarations also
compile. AddressSanitizer and UndefinedBehaviorSanitizer validate the same
behavior executable; leak detection is disabled because V standard-library
allocations outside the ownership-checked module remain GC-managed even
with `-gc none`.
