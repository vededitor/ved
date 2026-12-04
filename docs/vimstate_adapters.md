# Vim global state, registers, marks, and dialogs

This module translates rank 191, `crates/vim/src/state.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The production scope is all 1,948
source lines: 70 explicit functions and 14 real comment tokens. The function
map and comment ledger are in `vimstate_translation.json`; comments remain in
adjacent V code and in `vimstate/source_comments.v`.

## Implemented behavior

`modes.v` implements all eight mode labels and predicates, all operator IDs,
status strings, waiting rules, and dot-recording rules. The derived Serde mode
variant names are available through `serialized_name` / `mode_from_serialized`.
Imported operator objects, surround targets, anchors, and motions have typed
payloads; their native interpretation is outside this Rust source.

`registers.v` preserves clipboard metadata, the first-string-entry conversion,
Unicode lowercase selection, uppercase append semantics, reserved registers,
Linux/FreeBSD primary-selection routing, small-delete and numbered-register
rotation, yank stamps, current-buffer path lookup, dot recording, macro
recording, and focused-view weak upgrades. A native `ClipboardItem.text()`
operation is a separate boundary from the local first-string conversion.
Action recordings deep-clone native boxed actions; insertion recordings clone
an `Arc` to shared text. Insertion recording intentionally follows the source's
macro behavior even while a replayer exists.

`marks.v` implements loading, clipping restored positions, converting anchors,
local and global lookup, buffer watching, rename migration, changed-mark
persistence, and deletion. The keyed containers are indexed owning arrays with
unique-key insertion/replacement, preserving the source's map behavior without
exposing hash-table iteration order. Paths are byte strings in an actual Arc;
platform prefix/relative-path operations and lossy display are native boundaries.
The first valid matching worktree is selected before querying its open buffer.
A missing open buffer does not cause a later matching worktree to be tried.
The source's early return when deleting a buffer-backed global mark is preserved:
that branch removes anchors but retains its global location entry.

`views.v` produces executable horizontal-row plans with source fonts, typography,
selection styling, padding, highlighting, and alignment. `Row.selected` requests
the theme's `element_selected` background, and `font_buffer` / `text_buffer`
represent the corresponding GPUI style operations. Register rows retain the
source's byte-index cutoff (`index > 100`) and invisible-character replacement
ranges. Mark collection preserves local-before-global deduplication, including
empty local anchor lists, content syntax highlights, other-buffer titles,
path rows, the exact ASCII-uppercase sort grouping, and point-column width.
Confirming a mark calls the focused editor's Vim addon and dismisses only after
finding both an addon and a selected match. The local source methods with empty
bodies remain empty; they are not missing-service placeholders.

`globals.v` installs the five source observer categories. The returned
`Registration` owns the settings observer's `was_enabled` state. Its event methods
implement keystroke cloning, new-workspace hooks, enable/disable transitions,
existing-workspace registration, and workspace-release removal. `AppState.globals`
provides the mutable global access boundary; `globals_view['a]` exposes an
explicit lifetime-bound read borrow. `update_globals` runs the callback against
the exclusive global state and a separate borrowed host context.

`database.v` retains both SQL migrations, the `VimDb` domain and `WorkspaceDb`
dependency, all six source queries, point-pair encoding, malformed-row filtering,
and background write jobs. Every SQL statement uses typed bound arguments.

## Ownership and task contracts

Native entities, shared text, and paths use self-qualified `sync.arc.Arc[T]` and
`Weak[T]`. Native entity payloads are ordinary owning values; there are no owning
`shared` fields. `Resource` implements `Drop` to release its imported handle.
`ActionBox` and deferred jobs implement `Owned`, so unique native actions and
pending task captures cannot be implicitly copied. Read APIs borrow their input
entities, arrays, paths, and context. Explicit drops constrain temporary native
snapshots and promoted Arc owners where required by the upstream compiler.

A `MarksState` stores weak references to both its workspace and its own native
entity. Subscriptions belong to that state and are released on replacement or
buffer release. `LoadMarksJob` upgrades the state only around native reads or
updates; it releases the first upgrade before the database work and upgrades
again afterward. The database connection and query arguments remain owned by
`DatabaseJob`. A pending marks-dialog job owns the source's strong workspace
capture and weak picker capture. A register-dialog factory owns its optional
editor; a marks-dialog factory owns only a weak workspace.

The following native borrow/update adapters must dispatch to the implemented
local methods, rather than reproduce their logic:

| Host boundary | Required local dispatch |
| --- | --- |
| `install_marks_state` | Store the supplied `MarksState` as the entity payload. |
| Buffer-store subscription | Call `MarksState.on_buffer_added` for BufferAdded. |
| Buffer change/release subscription | Call `on_buffer_event` / `on_buffer_release`. |
| `marks_workspace_id` | Borrow the entity payload and call `workspace_id`. |
| `apply_loaded` | Update the payload and call `loaded` with the owned result. |
| `read_marks_matches` | Borrow the payload and call `collect_matches`. |
| `apply_marks_matches` | Borrow the picker delegate mutably and call `MarksMatchesUpdate.apply`. |
| Register/marks modal factory | Consume the job and call its local `build` method. |
| Observer/action dispatch | Call the corresponding `Registration` or local toggle method. |

Scheduling adapters own jobs until they execute or cancel them. They must not
run a just-created entity's load callback synchronously before
`install_marks_state` has installed its payload. This mirrors GPUI's deferred
task polling. Dropping a returned native task must drop its captured job.
A zero-length task-handle array represents the source's already-completed task.

## Compiler-facing ownership boundaries

The current unmodified compiler validates returned mark and row arrays through
small output-builder helpers: an outer function owns the result array, and an
inner function appends through a mutable borrow. No result array is cloned to
bypass ownership checking. Temporary snapshots with potentially escaping native
return types are copied into a named local before they are borrowed.

The dot-recording transfer consumes actions with `pop`, reverses the resulting
array, and releases the emptied source allocation. This preserves action order
and one owner per boxed action; it avoids the extra native action clone generated
by assigning directly from a borrowed aggregate field. This extraction takes
linear time, as do lookups in the indexed keyed containers. Database path
arguments have explicit cleanup on the earlier write-lease and query-preparation
error paths as well as on execution failure.

## Imported services

`Host` supplies GPUI entity access, clipboard/native selection access, Unicode
character classification, buffer snapshots and anchors, project/worktree lookup,
Vim addon calls, native observers/modals/tasks, theme syntax lookup, SQLite
connection/prepared-query access, and the imported JSON point-pair codec. These
are typed, named boundary functions. Uninstalled services panic with the missing
boundary name. No source-local algorithm is a success-shaped stub.

A native SQLite write lease and prepared query are owning `Resource` values;
their destructors run on success and failure. Query execution borrows bindings
for the duration of the native call. Clipboard selection metadata is opaque to
this source's logic and is retained as its imported JSON payload.

## Validation

The manifest records the exact unmodified upstream compiler, runnable commands,
source audit, behavior groups, sanitizer results, and hashes of the validated
files. Tests cover native release counts, Arc reference counts, cancellation,
error unwinding, Unicode/UTF-8 behavior, source branch decisions, and render-plan
structure. Compilation establishes these adapters' types; it does not install
the missing native services or claim a complete running editor.
