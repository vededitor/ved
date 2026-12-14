# Editor core translation and host contracts

`editorcore` translates rank 12, `crates/editor/src/editor.rs`, from Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The pinned source is 495,956 bytes and
13,476 lines. The function map covers 491 production bodies and 26 trait
declarations. Six test-only helpers and inline tooltip test instrumentation are
excluded. All 349 source comments are retained in indexed V comment files.

## Code boundaries

| Area | V implementation | External dependencies |
| --- | --- | --- |
| Editor construction and settings | `state_construction.v`, `state_accessors.v`, `state_types.v` | Workspace/project entities, subscriptions, language settings, unavailable sibling component constructors |
| Editing and transactions | `editing_*.v`, `buffer.v`, `history.v` | Language indentation suggestions, native horizontal measurements, project formatting and debugger operations |
| Snippets and menus | `state_snippets.v`, `state_context.v`, `state_ui.v` | Parsed snippets, native focus/action delivery, project task context |
| Selection/document highlights | `state_highlights.v`, `events_highlights.v` | Semantic-provider responses, Unicode SearchQuery results, shaped display coordinates |
| Buffer and LSP lifecycle | `events_buffer.v`, `events_lsp.v`, `events_folds.v` | Project/LSP requests, database reads/writes, timers and language registry |
| Completions and semantic services | `completion.v`, `semantics.v` | Snippet parser, language scopes, project semantic requests and TreeSitter word ranges |
| Snapshot calculations | `snapshot.v` | Display-map folds/wraps/blocks, native font measurements and blame renderer dimensions |
| Rendering and prompts | `render.v` | Existing `editorelement` module and the graphical host |

Case conversion uses V character mappings with retained Unicode 14 full-case
expansions and final-sigma handling. Exact word-boundary behavior for the external
`convert_case` dependency is available through the typed native adapter. A host
using a different Unicode data revision should supply matching boundary/casing
semantics.

The source-local methods perform their decisions and mutations in V. Calls to
other Rust modules are represented by typed snapshots, request records and
explicit completion methods. The adapters do not start a native window, language
server, debugger, network transport, database, or filesystem service by themselves.

## Ownership and identities

Build with `-ownership -enable-globals`. Arrays, maps, strings, optional retained
values and snapshots use `IClone` and explicit copies where Rust cloned an `Arc`,
retained a task capture, or borrowed data across a later mutation. Map values are
copied before mutation and written back explicitly. `SelectionHistory.transaction_mut`
therefore pairs with `update_transaction`, instead of exposing a mutable pointer
into a growing map.

The editor registry uses explicit entity IDs and heap editor handles. The host
must retain registered editors while callbacks reference them and remove released
handles. This registry is the boundary corresponding to GPUI entities and weak
entities. `EditorContext.allocate_id` provides a shared identity source. Per-editor
state is divided between `StateState`, `EditingState`, and `EventsState`; shared
selection history and change history live directly on `Editor`.

`docs/editor_constructor_fields.json` records all 208 source constructor fields.
Fields belonging to unavailable sibling modules retain typed empty, absent or
ready component state until a host supplies those components.

## Buffer, coordinates and undo

`BufferSnapshot` is an executable in-memory adapter for the external text and
MultiBuffer crates. Text positions and selection ranges use UTF-8 bytes. Edits
validate character boundaries and overlap, then apply from right to left. Equal
offset inserts retain source order through an explicit ordering key. UTF-16 LSP
and input ranges are converted at the API boundaries.

Anchors record a version and left/right bias. Buffer edit history forms a version
graph; resolving an anchor walks to a common version and applies the intervening
position mappings. Undo and redo restore text, excerpt metadata, buffer snapshots
and dirty state while retaining the version graph. This keeps anchors created
before an edit meaningful after undo. Nested transactions, grouping, redo history
and transaction-associated selections are explicit values.

This adapter is not a networked CRDT implementation. A collaborative host supplies
coherent buffer and excerpt snapshots and can supply exact external anchor
positions through `anchor_positions`. Full MultiBuffer backing-buffer edits,
replication, syntax reparsing and native display-map construction remain external
contracts. The adapter's local text editing and source-local editing commands do
not require a Rust executable.

`DisplaySnapshot` accepts native row metadata, mapping points, folds and shaped
glyph positions. Unwrapped text has a local identity mapping; precise wrapping,
fold projection, inlays and proportional-font hit testing require host snapshots.
`glyph_x` uses `row:byte_column` keys. `wrap_row`, `fold_row` and `soft_wrap_indent`
preserve the display metrics used by relative numbering and inline action
placement. Font, status-palette and blame-renderer APIs have explicit placeholder
boundaries. `external_dark_status_colors` is the neutral placeholder for the
unported default palette; window-specific styles use the supplied theme.

## Requests, callbacks and completion

`EditorContext.requests`, `EventsHost.requests`, and
`FoundationHost.semantic_requests` retain requests to external services. Their
records contain IDs, ranges, captured text and the operation needed by the host.
Completion methods perform the remaining source-local work. Hosts should deliver
results to the matching completion method, including errors and empty results,
and respect cancellation records and generation tokens.

Examples include document and selection highlights, sticky headers, task-context
menus, rename preparation, project formatting, language detection, inline values,
LSP data, fold metadata and opening excerpts. Replaced tasks invalidate stale
generations so an old result cannot overwrite newer state. Deferred selection
events and selection-history modes preserve transaction ordering.

ASCII search matching executes locally with the source's case-insensitive,
non-overlapping behavior. Non-ASCII matching emits `search.literal_unicode` and
uses its completion, preserving the external SearchQuery dependency. Snippet
completion uses supplied `Snippet::parse` results; a parse error is logged and
falls back to the original completion text, as in the source. Rename fallback
uses supplied TreeSitter surrounding-word information when unprepared rename is
the only supported operation.

Typed `EditorEvent` fields retain buffer IDs, excerpt anchors, per-buffer ranges,
UTF-16 replacement ranges, fold and split flags, review counts, transaction IDs,
navigation anchors and other source event data. The string kind identifies the
source variant and supports the already translated modules' event adapters.

## Rendering and input handles

`Editor.render` and the prompt/erased-editor render methods call the existing
`editorelement.EditorElement.new` implementation. Style conversion passes the
shared text, color, font, background and scrollbar data. The graphical host still
supplies the renderer's native measurements, display snapshots and effect
delivery.

`PromptEditor` owns confirmation/cancellation callbacks, removes its registered
blocks after completion, and restores focus to the parent. Its render result
contains a structured control tree and the concrete editor element. The host
routes action and click events to `PromptEditor.dispatch`.

Erased input handles resolve editor IDs through the registry. Their subscriptions
filter `buffer_edited` and `blurred` events and invoke retained V callbacks through
`dispatch_erased_event`; the host releases them with
`unsubscribe_erased_editor`. Native subscription delivery and lifetime management
remain host responsibilities.

## Validation scope

The source inventory and comment ledger can be regenerated with:

```sh
python3 scripts/record_editor_translation.py /path/to/zed/crates/editor/src/editor.rs
python3 scripts/check_translation.py
```

These commands inspect source text and declarations. They do not run behavioral
tests. The native shared-library and combined executable build commands and their
results are recorded in `docs/editor_validation.md`. No tests were written or run
for this translation.
