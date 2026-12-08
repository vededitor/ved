# Git panel branch mode adapters and ownership

Rank 433 translates all 45 production functions and 66 comment tokens from
`crates/git_ui/src/git_panel/branch_mode.rs` at revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Lookup, cancellation and entity ownership

`Panel` owns its state, project, git store, focus and menu handles. Native entity
handles are real `Arc[Identity]` owners with a final native release callback.
Workspace links, picker callbacks and followed diff lists use `Weak`. The public
`branch_list` accessor returns a cloned Arc, an owning read handle, instead of
exposing a raw reference whose lifetime could escape the panel.

The default branch future is represented by an `Arc[Lease]`. A pending request
clones that Arc and separately owns its cancellable wait lease. Dropping or
replacing the wait releases only that request's lookup owner; the panel keeps the
lookup running. Every lookup and reset increments the generation. A completion
can change the default only when its weak panel resolves to the supplied live
panel and its generation still matches. A refresh keeps an existing Found or
Missing state visible while the lookup runs. An executing wait detaches its own
native task handle before it re-enters the show-branch-changes state machine.

The native scheduler implements `start_default_branch`, `start_lookup_wait` and
`defer_base_picker`. It must preserve GPUI's non-reentrant scheduling: a newly
created wait, including one awaiting the ready initial task, runs after its owner
has been installed. A dropped lease cancels the native operation; a detached
lease transfers responsibility to the scheduler. `WaitRequest` carries a weak
lookup link while `PendingShow` retains the strong lookup owner. The scheduler
invokes `complete_default_lookup` after flattening neither error layer itself,
and invokes `complete_lookup_wait` only when that lookup is ready. The translated
completion logs repository errors, ignores outer task errors, and applies the
same generation guard as the source. Wait IDs must uniquely identify live tasks.

Optional owned resources use zero-or-one arrays so each replacement is an
explicit ownership transfer. Mode changes release staging tasks, context menus,
branch lists and subscriptions, clear marks and selection, and update rows.
Entering uncommitted mode cancels a waiting request before its early return.

## Local branch and diff behavior

Default-state predicates, picked-base precedence, request replacement, empty-state
button behavior and cancellation all execute locally. Normal requests adopt the
watched branch diff's base; the empty-state button uses the default or chosen
base and also opens the diff. Manual base selection cancels an older waiting
request before deferring its native picker, preventing that request from toggling
the picker closed afterward.

`sync_branch_list` creates a list only in branch mode with an active repository
and an effective base. Existing lists receive a repository update and change
their merge base only when necessary. A failed tree reload hides old file rows.
Status entries retain path, status and staging, with no per-file diff statistics,
matching the source. `update_visible_entries_now` runs this synchronization before
calling the missing remainder of the GitPanel entries update. Debounced scheduling
remains native; an effective-base change performs the immediate update needed to
avoid opening a new base with old status rows.

Following a tab retains only its weak list plus an owned subscription. The code
adopts only merge bases belonging to the active repository. Uncommitted mode
watches without adopting; file-list events do not change a followed base. The
watched-list read avoids a reentrant workspace read while workspace actions run.

Opening a diff first reuses the first matching existing branch tab. Otherwise it
reads the existing display diff only when the git-store setting is DefaultBranch
and that list has the matching merge base. It never ensures or creates a display
diff as a side effect, preserving the gutter base. Active-tab matching also checks
repository identity and the translated project-to-repository path. Selected-entry
navigation rejects missing/non-file/out-of-range rows before delegating movement.

## UI and sibling boundaries

`Host` supplies native entity snapshots and operations, repository futures,
DiffBufferList creation and mutations, GitPanel row scheduling, workspace tab
enumeration/deployment, branch picker construction, status-to-staging conversion,
and pluralized context-menu titles. These are missing sibling/native services;
the decisions around them are translated V code. Snapshots own their strings and
arrays, and returned native handles own a strong Arc.

`Node` and `Menu` preserve the popover's IDs, small label, muted extra-small down
chevron, tooltip, TopLeft anchor, end-positioned check mark, action bindings and
context-menu entry order. The native renderer wires those typed actions to the
translated callback entry points. It resolves weak panel identities before
supplying mutable panel state; the translated entry points verify that identity
again. A dead menu callback uses the source's uncommitted default.

The embedded picker uses a shared Arc-backed picked flag protected by a lock,
preserving the source's atomic boolean behavior. Selection sets it before the weak
panel update. Its detached native dismissal subscription hides the parent menu
after a selection and selects the submenu parent after cancellation. The adapter
binds that subscription to the native menu/picker lifetime. The resulting Menu
owns the embedded picker and its focus handle.

## Verification

Ten behavior groups cover the default-state truth table, request cancellation and
resource release, lookup generations and rebinding, error layers, active-tab
adoption versus the empty-state button, deferred manual pickers, list reuse and
failed reloads, followed-tab events and repository reset, existing/display diff
selection, menu/dismissal behavior, empty-state precedence, context-menu variants,
and retained read-handle lifetimes. The running-wait test uses a cancellation
callback that fails if its own handle is dropped without detaching.

The imported positive fixture exercises shared lookup ownership and predicates;
the negative fixture checks that a consumed BranchBase cannot be read again.
Normal and ASAN/UBSAN runs use the current unmodified upstream V compiler with
`-ownership`. The batch sanitizer environment uses `ASAN_OPTIONS=detect_leaks=0`;
targeted weak-expiration and strong-count assertions separately check cancellation
and native-owner release.
