# Editor runnable-task ownership translation

`editorrunnables` translates rank 264, `crates/editor/src/runnables.rs`, at Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb` (source blob
`7ccecf101f52722df44f38b36ed3fdbcdfc2d0b0`). The map covers all 26 production
functions in lines 1–853 and all 11 production comment tokens. The inline
Rust tests and the individually test-gated `RunnableData::insert` helper are
excluded. Original logic comments remain beside the translated behavior;
`source_comments.v` also provides the exact comment corpus.

## Local behavior

The V module implements runnable caches and version checks, ordered row
lookup, per-task statuses, capture-variable collection, LSP-source filtering,
syntax-node and row-distance selection, lazy task resolution, template-tag
selection, asynchronous refresh, nearest-task spawning, completion callbacks,
and the run indicator's appearance and input handling.

Rows within a buffer remain sorted, preserving the source BTreeMap's search
and capture-override order. Buffer and status collections use local arrays;
their lookup is linear rather than hash indexed. Cross-buffer order was not
specified by the Rust HashMap. `Global.changed_since` retains the imported
clock's vector comparison: a longer vector or a larger value at any paired
position indicates a change. It is not reduced to a single revision number.

`RefreshJob` implements the source's asynchronous sequence in V: debounce,
upgrade project, reject collaborative projects, gather LSP tasks, scan runnable
ranges, construct row tasks, apply invalidations, merge matching LSP rows,
and insert with current buffer versions. A singleton scan uses the complete
anchor range; a multi-buffer scan uses the visible range. Language templates
are suppressed only when `prefer_lsp` is enabled and usable LSP rows exist.
LSP tasks without a location or an anchor in a visible excerpt are skipped.
Failure to enter the native context update aborts the refresh.

`TemplatesTask` queries the inventory separately for each consumed runnable
tag, preserves duplicate matching bindings and stable ordering, sorts by the
full task-source ordering, and retains only the leading equal source. `RowsTask`
awaits these per-range operations sequentially and preserves source row,
column, context range, and capture values. These algorithms are local V
behavior; the services below supply their imported operations.

`SpawnTask` awaits a context, uses the first successful resolution, overrides
its reveal strategy, marks the task running, and schedules it with history
recording enabled. Its completion callback records success as passed and all
other source outcomes as failed. Task selection first attempts an enclosing
syntax node, then falls back to absolute row distance. The node containment
check is inclusive at the end, as in this source; ordinary context ranges
remain half open.

## Imported service contracts

`Services` supplies missing GPUI, project, task-inventory, buffer, tree-sitter,
display mapping, and workspace APIs. It has no default success implementation.
Native owners preserve complete foreign task templates, resolved commands,
contexts, buffers, language objects, and locations instead of reconstructing
those objects from the few fields inspected by this source.

| Boundary | Required native behavior |
| --- | --- |
| `snapshot`, buffer and anchor methods | Return a consistent multi-buffer/display snapshot, preserve excerpt identity and bias, and map display, multi-buffer, and underlying buffer rows in their respective coordinate spaces. `selected_location` performs the source's adjusted-selection and cross-buffer range checks. |
| `refresh_location` | Resolve the stored LSP location against its current buffer snapshot, retaining its original native anchors and complete representation. An error represents failure of the surrounding native context update. |
| `syntax_cursor` | Return a live cursor for the syntax layer at the selected offset. Child, sibling, and parent operations have tree-sitter's exact byte-boundary behavior. Dropping the cursor releases any retained native tree. |
| `scan_runnables` | Own the supplied snapshot, scan the supplied anchor range with the imported runnable query, and return the complete range, language, tags, and named captures, including names beginning with `_`. |
| `lsp_tasks`, `list_tasks` | Execute the imported asynchronous inventory operations. LSP source availability reflects language, context-provider, and source settings. A missing task location remains missing. |
| `compare_sources`, `source_id_base` | Preserve complete imported `TaskSourceKind` equality, derived ordering, and `to_id_base`. Variant order is UserInput, Worktree, AbsPath, Language, Lsp; same-variant fields also participate, so sorting only by variant is insufficient. |
| `resolve_template` | Resolve the complete native task template with the source's generated ID base and task context. An unresolvable template returns `none`. |
| Context builders | Build native task contexts using `VariableName::Custom` for each collected capture key. Later matching rows overwrite an earlier capture with the same key. Context failures and absent contexts are represented separately from a pending operation. |
| `timer`, task scheduling | Use the supplied delay and native executor wakeups. `RefreshJob` creates the pinned editor's 50 ms `UPDATE_DEBOUNCE` timer on its first poll. Scheduled and detached jobs are polled until completion or cancellation, without busy waiting. |
| `schedule_resolved_task` | Schedule the complete resolved native task with the supplied reveal strategy and completion callback. `omit_from_history` is false in this source. |
| UI methods | Realize the run-indicator descriptor as the corresponding square, extra-small icon button. Keyboard, touch, and left-mouse clicks quick-launch; other mouse clicks open the menu without quick launch. Focus precedes the code-action action. Right clicks forward the breakpoint and screen position. |

All native future polling operations register an executor wake before returning
pending. Their owned handles cancel and release the native operation when
dropped. `ScheduledTask` cancellation must be safe when the job is currently
being polled: invalidation can clear its own scheduled handle while applying
the update, just as the source replaces its own GPUI task handle. Defer actual
destruction of an executing job until its poll returns. Notification schedules
an update; it must not synchronously reenter the editor while a write guard is
held.

## Ownership

Native resources have required owning Arc handles and release through their
`NativeResource.drop` adapter. Cloning a handle increments the actual Arc
count; weak handles expire when the final strong owner disappears. Shared
editor state uses an Arc-owned native read/write lock. Only live guards permit
access, and references returned by guards carry explicit apostrophe lifetimes.
Small `unsafe` blocks are restricted to lock-protected interior mutation.

`RunnableData.runnables`, `RunnableIterator`, and `ResolvedIterator` expose
borrowed views with explicit lifetimes. Their inputs must outlive those views.
Resolved results and selected-task snapshots own their native values. The
refresh and spawn jobs capture the editor weakly, so detached work does not
keep an editor alive. The editor owns its buffer and project and stores only
weak workspace handles, matching the source's WeakEntity relationship.
Deferred callbacks upgrade only for the duration of an update. Replacing a
refresh handle cancels the previous job and releases its captured native
futures.

## Validation and integration

The exact source/function/comment audit passes with 26 functions and 11
comments. Reproduce the complete production build, behavior tests, and
positive and negative ownership fixtures with:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch5.py --module editorrunnables
```

The gate uses the latest unmodified upstream V compiler with `-ownership`,
`-gc none`, and `-no-skip-unused` for all production declarations. Its receipt
is `build/top400_batch5/editorrunnables/validation.json`; it records the actual
compiler revision and individual results. Native editor, LSP, task inventory,
and UI services still require integration adapters. These local checks do not
claim that the complete Zed application or an actual workspace task executor
is connected.
