# Thread archive and project picker translation

Source: `crates/agent_ui/src/threads_archive_view.rs` at Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 164 of the top-200 list.
The production scope is lines 1–1783; the trailing Rust inline test module is
excluded. All 62 production functions and all 7 real source comments are
recorded in `threadsarchive_translation.json`. The comment ledger preserves
comments verbatim, with the corresponding algorithm comments also adjacent to
translated logic.

## Executable local logic

`archive.v` implements contiguous ASCII-insensitive character matching with
UTF-8 byte offsets, local-day/ISO-week buckets, duration labels, stable creation
(or update fallback) ordering, bucket separators, title and project-basename
filtering, archived-only fallback, logical scroll restoration, one-shot
selection preservation, keyboard selection/focus, branch-name invalidation,
restore/activate/archive/delete actions, and detached deletion task ordering.

`picker.v` implements workspace candidate construction, score and candidate-ID
ordering, two-field sibling aggregation with a row cap, grouping of current,
open, and recent workspaces, smart-case matching inputs, group headers and
selection, folder prompt handling, working-directory updates, and archive
activation. The fuzzy engine and database are imported services; all
source-local preparation, grouping, sorting, completion, and state mutation
remain in this module.

`render.v` produces owning, typed element trees for the archive, every row
variant, header/window-control placement, toolbar, modal, grouped picker rows,
highlighted names/paths, and footer. These trees retain all labels, icons,
spacing, border and color roles, key contexts, selected/disabled/hover/running
states, tooltip actions, list/scroll handles, and callback payloads. A native
renderer materializes them with GPUI. An archive `.list` calls
`render_list_entry` for its visible indices; roots carry a weak native owner
for callback routing. `handle_action`, `on_hover`, and the picker action
handler contain the source callback bodies. A `vertical_divider` differentiates
the traffic-light divider from horizontal picker separators. UI utility
constructors, `ThreadItem`, `HighlightedMatchWithPaths`, and native window
controls are imported rendering boundaries, not omitted source-local logic.

## Ownership and lifetime contract

Owned Rust values move into V values and jobs. Borrowing APIs accept `&`/`mut`;
`selected_match` explicitly returns `?&'a StringMatch` tied to the delegate.
Entities/focus handles use actual `sync.arc.Arc[threadsarchive.Resource]`;
weak entities use `sync.arc.Weak[threadsarchive.Resource]`. Shared immutable
text returned by the picker uses `Arc[threadsarchive.Text]`. Arc/Weak generic
arguments are fully module-qualified to remain valid when all modules are
compiled together. Native `Resource` owns its token and invokes its release
callback exactly once when destroyed. The token identifies a native object;
it is always enclosed by its owning resource or a real Arc/Weak.

The view owns its list, editor, focus, subscriptions, and cancellable task
handles. Replacing a task handle releases/cancels the previous handle. The
scheduler owns each `BranchNamesJob`, `DeleteThreadJob`, `WorkspaceLoadJob`,
`ActivationJob`, or `FolderPromptJob`, including all moved captures, until
completion or cancellation. Its calls into local job methods borrow the job.
Weak upgrades are checked against the supplied live view/modal before any
mutation, and successful upgraded Arc values are released explicitly. A
branch-name task does not keep the view alive. Detached deletion owns its
connection task and metadata and can finish after the view is destroyed.
Callbacks and render plans own only the capture clones required by their
Rust counterparts; borrowed values never escape a host call.

No owning `shared` fields or unchecked pointer lifetime extensions are used.
The module does not need an interior-mutability cell: the native UI executor
provides an exclusive borrowed view/delegate for each update callback. The
native picker handle routes callbacks to `ProjectPickerModal.delegate`; it
must not retain a pointer to the temporary delegate used during construction.
`new_picker` constructs the imported `Picker::list(...).list_measure_all().embedded()`
widget. Likewise, the filter subscription delivers only `BufferEdited` to
`on_filter_edited`, and the focus subscriptions route to the corresponding
local focus methods.

## Missing imported services

`Host` declares typed callback slots for GPUI entity/focus/subscription/event
operations, list state and window chrome, thread metadata and archived worktree
storage, agent-server icons and connections/session deletion, filesystem and
workspace database access, picker and modal operations, Unicode case conversion,
platform path formatting, fuzzy matching, telemetry, and scheduling. Every
unbound slot panics with the exact missing imported boundary instead of
reporting fabricated success. Host callbacks consume owned arguments and must
release them if not retained.

The adapters supply these imported data shapes without discarding information
used here:

- `ThreadMetadata.thread_id` is a lossless canonical encoding of the imported
  opaque Rust ID; the adapter supplies its original equality semantics.
- `ThreadMetadata.display_title`, `folder_paths`, and `worktree_paths` reflect
  their imported metadata methods; paths preserve original ordering.
- `RecentWorkspace.paths` and `identity_paths` contain `ordered_paths()` order;
  `group_key` preserves `matches_identity` semantics via the typed host callback.
- `LocalDate.epoch_day` is a native timezone-converted local civil day ordinal.
  Monday-based week identity equals the source ISO-week equality across year
  boundaries. Instants retain seconds and nanoseconds.
- Unicode lowercase/uppercase and native path compaction/basename operations
  are imported adapters, preserving platform and Unicode behavior. The local
  `fuzzy_match_positions` intentionally uses Rust's ASCII-only case folding.
- Host fuzzy matching represents completion of the imported async operation.
  The UI scheduler performs awaiting off the native UI executor and returns
  the result to the local completion step; it must not block the UI thread.

Production and behavior validation records are in the adjacent translation
manifest. The independent V behavior fixtures exercise imported boundaries
with explicit deterministic substitutes; they are not a claim that the full
Zed UI or database has been ported.
