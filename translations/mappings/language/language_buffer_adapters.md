# Language buffer translation and ownership

Rank 38 translates `crates/language/src/buffer.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb` into the `languagebuffer` module.
The exact source has 232,250 bytes and 6,282 lines, with SHA-256
`f3d88d5502e370bbfaeeab95a65ceb17b9938600f226f365640fd3dc5e40c854`.
The inventory maps all 251 production function bodies and 12 trait method
declarations. Seventeen test/support helpers and the trailing inline test
module are excluded according to `top 200.txt`; the exact prefix comment ledger
retains all 535 comments, including comments inside excluded helpers.

The provenance, per-function locations and exact comment text are in
`language_buffer_upstream.json`, `language_buffer_source_inventory.json`,
`language_buffer_translation_map.json` and
`language_buffer_comment_preservation.json`. `languagebuffer/source_comments.v`
preserves the source comments verbatim. Adapted comments explain the V logic,
ownership boundaries and external contracts beside their implementations.

## Implemented behavior

The module implements buffer creation and metadata, capabilities, saved/dirty
and conflict state, branch orchestration, operations and deferred collaboration
metadata, transaction boundaries and undo/redo orchestration, selection and
diagnostic ordering, completion-trigger unions, edit clipping/coalescing,
whitespace edits, final-newline insertion, diff conflict filtering, snapshot
and edit previews, parsing/reload completion, cancellation, autoindent
requests/plans, syntax navigation, language scopes, outline generation,
text/debug object queries, redactions, injections, word queries and chunk
highlight/diagnostic merging. UTF-8 offsets and point conversions, indent
sizes, row grouping and trailing-whitespace ranges are local algorithms.

The original text CRDT, parser, query engine, encoding decoder, settings store,
native task executor and file system are separate modules. Their missing
functions have typed adapters. A nonempty tree cannot silently return empty
query results merely because its query adapter is missing. Default adapters
return a named error or panic at the missing operation. Empty syntax legitimately
has no matches/captures and can preserve itself during interpolation.

`example_summary()` exercises real source-local indentation, whitespace,
character classification and preview operations without requiring native
services.

## Ownership lowering

Build with `-ownership` using the latest upstream V compiler. Explicit lifetimes
use `'a`, including `&'a T` references and `View['a]` types. Follow the
[compiler setup instructions](../README.md#compiler-bootstrap) before building.
The compiler hashes and patches in earlier validation records describe the
original port; current validation records the selected executable's own version
and hash.

Rust owning collections become owning V strings, arrays, maps and structs.
Snapshots copy mutable collections and retain immutable shared resources.
`SharedText`, `Language`, `FileHandle`, native registrations, selection arrays,
parse watchers and other shared state use real `sync.arc.Arc` allocations.
Task tickets and changed-buffer observers use real `arc.Weak` allocations.
An integer ID routes a native callback; it does not keep the resource alive.

`NativeResource` owns its registration and calls the supplied release callback
when the last shared owner is destroyed. `TaskLease` cancels unfinished work
when its final task owner drops. Completing a task marks the lease finished;
its later drop does not issue cancellation. `CompletionSender` closes an
uncompleted channel on drop and releases its owner. Parse/reload/autoindent
slots and yielded syntax resource holders are private arrays containing zero
or one owner: `pop()` explicitly
transfers ownership when a completion takes the task. This avoids an observed
pinned-compiler problem with taking an owned field through an immutable Option
binding. Early reload returns explicitly consume the unused sender.

The host must serialize mutable buffer access and honor the borrowed arguments
passed to callbacks. Atomic reference counts keep owners alive; they do not
permit concurrent mutation of buffer state or a returned immutable snapshot.
Callback functions and native context registrations must outlive their owners.

### Borrowed cursors and owning results

The pinned compiler does not reliably carry a raw returned pointer's loan
through a method call, and an Option containing a borrowed aggregate can lose
its owner provenance after unwrapping. Returning a presence-tagged borrow from
a mutable iterator also incorrectly propagates a mutable owner loan into the
next call. The public API uses the following explicit lowering:

| API value | Ownership retained | Lifetime after the original snapshot drops |
| --- | --- | --- |
| `TextView['a]` from `borrow_bytes` / `borrow_range` | Direct `&'a TextSnapshot` loan | Cannot escape the owner; moving or assigning it while the view is live is rejected. |
| `BufferChunks['a]`, `Diagnostics['a]`, `DiagnosticGroups['a]`, `SelectionViews['a]`, `SyntaxLayers['a]` | Direct snapshot loan plus owned iterator state | Cursor remains scoped to the original snapshot. |
| `BufferDiagnostics['a]` | Direct buffer loan plus owned indices | Cursor remains scoped to the original buffer. |
| `Chunk` / `SharedTextRange` | Clone of the same text `Arc` plus a byte range | The bytes remain available without copying the text. |
| `DiagnosticRef`, `BufferDiagnosticRef` | Owned copy of the selected diagnostic payload | The copied range/message remains valid independently. |
| `DiagnosticGroupView` | Owned copies of the selected group's entries | The group remains valid independently. |
| `SelectionView` | Clone of the existing selection-array `Arc` plus a subrange | The array remains available without copying its elements. |
| `SyntaxLayerView`, `SyntaxNodeView` | Selected immutable DTO copy plus native tree resource `Arc` | The selected value and native tree registration remain alive. |

The `Ref`/`View` result names above describe their query roles; iterator results
in the right-hand rows are owning values, not borrowed values. They can be
returned from a helper that destroys its cursor and snapshot. Result wrappers explicitly implement `Owned`. Moving an owning
result consumes it, and reuse is rejected. Owning result wrappers expose
`copy_value()` for an explicit payload copy. The compiler specially handles method names such as `to_owned`, so these new
owning APIs use an ordinary copy-method name. A separate observed traversal
gap misses a moved receiver inside a chained call-result field projection.
The strict fixtures bind the explicit `copy_value()` call and require rejection
at that call, then read its payload separately. These tests establish the
recorded cases; they do not establish that the experimental compiler rejects
every equivalent expression spelling. The borrowed `TextView.to_owned()` keeps
its explicit owner loan. See `language_buffer_compiler_limitations.md`. Syntax results copy the selected
node or layer only; they do not copy an entire `BufferSnapshot` per result.

The `TextSnapshot` raw byte-slice methods and yielded-result map-entry/node
pointer accessors remain private to implementation helpers. Public text views
and yielded results expose lengths, scalar reads and explicit owned copies. The source-local chunk algorithm remains a private borrowing iterator;
the public wrapper retains the text owner for each yielded chunk. This keeps
the algorithm's range boundaries and highlight state unchanged.

`SelectionSet` and `SelectionView` explicitly implement `Drop`/`Owned` and
release their `Arc[[]Selection]`. A native retention regression found that the
pinned compiler otherwise freed the containing map without dropping this nested
generic field. The explicit destructor fixes the observed missing release and
also makes move tracking of the result explicit. Final-owner counts are asserted
by the native and sanitizer tests.

## Typed external operations

| Adapter surface | Required behavior |
| --- | --- |
| `TextAdapters.create/edit/apply/history/branch` | Supply the actual text buffer/CRDT, operation log, transactions, undo/redo, subscriptions and waiting primitives. Returned state and requests own their data. |
| `TextAdapters.edited_snapshot/fast_forward` | Construct an actual edited text snapshot and commit its native state. Local code assembles buffer previews around it. |
| `TextSnapshot.anchor_offset/make_anchor/can_resolve/edits_since` | Resolve and create stable CRDT anchors, decide availability and enumerate real edit deltas. Plain byte-offset fixtures are used only in tests. |
| `SnapshotAdapters.parse/interpolate` | Parse or resume the supplied owned snapshot and preserve parser progress on timeout. The result includes the updated syntax even when `complete` is false. |
| `SyntaxSnapshot.queries/captures` | Return actual query matches/captures, including layer/node/capture identities, for the requested range and query options. Local algorithms interpret and combine them. |
| `SnapshotAdapters.row_chunks` | Return actual anchor-based row chunks and query byte limits from `row_chunk`. Local cache keys, reads, invalidation and highlight merging remain in V. |
| `SnapshotAdapters.settings/regex_match/runnables/unified_diff` | Resolve native language settings, execute language regexes, query runnable ranges and render the separate diff engine's unified output. |
| `NativeAdapters.resolve_settings/subscribe_settings/subscribe_base` | Resolve current buffer settings and return real owning observation registrations. Releasing the registration must unregister the callback. |
| `NativeAdapters.decode/normalize/text_diff` | Decode with the requested encoding and binary-byte-header policy, normalize line endings and compute the separate text diff algorithm. |
| `NativeAdapters.try_autoindent` | Run the supplied local autoindent plan within the foreground budget, or return absence so an owned background work item is queued. |
| `SnapshotAdapters.yield_now` | Perform the executor's cooperative yield at the source's old-row group and new-range boundaries. |
| `NativeAdapters.cancel_task/now` | Cancel the identified unfinished task and supply a monotonic clock value. |
| `FileData.load_text/load_bytes` | Read the actual local file. The returned text/bytes are owned. File handles retain their native owner throughout pending reload work. |
| `LanguageRegistry.read_version` | Read the current shared registry version, including changes while parsing is pending. A registry with a native resource requires this live callback; a standalone static fixture can use its value field. |
| `BufferEntity.read/edit` | Borrow the retained base-buffer entity for a snapshot or edit operation. The returned snapshot owns its resources. |

A missing callback does not acknowledge queued work or fabricate a successful
write. Error-returning operations preserve errors; infallible external APIs
panic with the missing service's name.

## Scheduling and completion

`Context` collects owning events and work items. The host drains the queues,
executes the appropriate `run` method on its executor and calls the matching
completion/failure method on the current buffer. The work item owns captured
text, language, file, registry and request data and carries a weak task ticket.
A canceled ticket fails before executing work. Completion validates the task ID
before applying a result, so replacing work cannot apply an obsolete result.
The V module supplies the source-local state machine; queue draining alone does
not claim that native I/O or parsing has finished.

Reload replaces and cancels the preceding task before checking whether the new
file is local. A nonlocal or absent file therefore closes the new completion
receiver and cancels the previous request. Reload decoding preserves the source
BOM/forced-encoding rules. Errors complete the receiver with the error instead
of claiming a successful reload.

Synchronous parse timeout preserves the adapter's partially updated syntax
snapshot for background continuation. Completion reads the current language
registry version through the retained live registry callback. If unknown
injections coincide with a version change, the local state machine schedules
another parse. Native tests cover both progress preservation and this version
race, as well as cancellation and exact final release.

## Source details deliberately preserved

- Word collection inserts a word only when a non-word delimiter is reached;
  the source does not flush the last unterminated word at EOF.
- The first-character `is_digit(10)` rule is ASCII `0` through `9`; other Unicode
  numeric characters still participate in the alphanumeric word classifier.
- Character classification and lowercase comparison use generated Rust 1.100.0
  Unicode 18.0.0 tables, including the multi-scalar lowercase expansion of
  U+0130. Provenance and generator hashes are in `language_buffer_unicode.json`.
- Trailing-whitespace scanning preserves rope chunk boundaries, UTF-8 byte
  offsets, selected-row filtering and the source's whitespace definition.
- Diagnostic ordering, severity precedence, unnecessary-code intervals, outline
  annotation/depth grouping, capture unions/reverse output and the source's
  redaction/injection early termination remain local V logic.

## Validation scope

The final module record is `language_buffer_validation.json`; public ownership
fixture diagnostics are in `language_buffer_ownership_validation.json`.
The runners compile all three V test files, each with the whole module, using
ownership checking. The behavior fixtures provide only the native contracts
they exercise; they do not implement Zed's production CRDT or parser.

AddressSanitizer uses GCC with `-gc none` and
`ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. It checks the tested lifetime and
resource paths for memory errors. Leak scanning is disabled; explicit Arc final
owner counts, registration release counts and task cancellation counts cover
the relevant native lifetimes separately. The port does not claim a complete
graphical application or execution of the excluded Rust test suite.
