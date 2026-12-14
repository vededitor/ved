# Worktree picker translation and native contracts

This module translates all 67 production function bodies in rank 41,
`crates/git_ui_core/src/worktree_picker.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The production section ends at
line 2820. Its eight comments are preserved in `source_comments.v` and adapted
beside the corresponding V decisions. The trailing upstream test module is
excluded under `top 200.txt`; the behavior example is a new integration harness.

## Owning values and borrowed calls

Build with `v -ownership`. `Host` and `Entity` wrap real `sync.arc.Arc` allocations.
Cloning these handles retains the same allocation; it never clones native state.
`WeakEntity` uses `sync.arc.Weak`; upgrading it after its last strong owner dies
returns `none`. `new_entity(host, id)` **adopts one already-retained native lease**.
Do not call it twice on a borrowed native ID. Use `Host.retain_entity(id)` to
acquire a fresh lease from a snapshot ID; the deletion continuation does this
before removal and retains that repository throughout its force-confirmation
prompt and retry. The final strong owner invokes
`NativeApi.release_entity` once. A native window lease releases the handle, not
an application-owned window.

`NativeApi.create_remote_project` borrows an owned session lease and must obtain
whatever native session retention the new project needs. It returns a new project
lease. `open_remote_window` similarly borrows the project and returns a window
handle lease. `RemoteTask` holds all three owners across subsequent requests and
releases them on completion and errors. Integer IDs in requests route calls while
those owners remain alive.

Rust `String`, `PathBuf`, `Vec`, and cloned worktree snapshots are owning V strings,
arrays, and aggregates. `Text` distinguishes `None` from `Some("")`. Read-only
operations use `&` parameters; changes use `mut` receivers. `MatchRows` is an
explicit owning transfer container for replacing the visible rows. Mutable task
records, subscriptions, and pending operations are unique and cannot be cloned.

The pinned V compiler accepted an imported explicit-lifetime borrowed-field
probe that reassigned a worktree array while a returned path view was live. The
production API therefore returns an **owned selected-path snapshot** (`PathAnchor`)
and an owned `WorktreeRows` snapshot, and exposes read-only picker methods instead
of a borrowed delegate accessor. The Rust callers use the anchor synchronously
for naming, so selecting and copying the same path preserves their behavior.
There is no unsafe code or disabled ownership checking. `anchor_move.v.txt`
verifies that the replacement anchor is an owner; `positive.v.txt` also replaces
the original array and verifies that its owned anchor remains valid.

## Native services

`NativeApi` supplies individual primitives from missing Fs, Git, project,
worktree-service, fuzzy, GPUI, and workspace modules. `start` borrows a typed
`Request` and returns a unique, nonzero task lease. The adapter must retain its own
arguments if it uses them after `start` returns. `poll` returns an independently
owned `Reply`; `ready == false` leaves the task pending. `failed` represents an
operation error, and `cancelled` represents an interrupted request/receiver.

The request kind determines which payload is active:

| Operation | Inputs | Successful reply |
| --- | --- | --- |
| `worktrees` | Repository ID | `worktrees` |
| `default_branch` | Repository ID, `force = true` | Optional branch text |
| `git_binary` | Active project/repository | Optional binary path |
| `discover_checkouts` | Source common directory, listed common directory | `checkouts` |
| `canonicalize`, `load_file` | Path | Owned text |
| `is_dir`, `is_file` | Path | Boolean |
| `git_command` | Binary, directory, argument array | Output text |
| `fuzzy` | Candidate IDs/text, query, both matching flags, full candidate limit | Ranked matches and byte positions |
| `remove_worktree` | Repository, path, force | No payload |
| `warning_prompt` | Warning text and `Force Delete`/`Cancel` choices | Selected index |
| `remove_workspace` | Target workspace; close-project removal intent | Whether it was removed |
| `open_local` | Paths and `OpenMode.add` plus root `entity_id`, or `OpenMode.new_window` plus source workspace | Adoptable workspace handle for Add |
| `connect_remote` | Connection options and source workspace | Adoptable session lease, or zero when dismissed |
| `remote_position` | Connection options and paths | Display, window bounds, centered layout |
| `open_remote_project` | Connection, owned project/window routing IDs and paths | No payload |

A `connect_remote` adapter creates/reads the remote connection prompt, invokes the
external connect primitive with a setup connection identifier, and reports its
result; V performs the later modal-finish, project, position, window and open
phases. The native project constructor uses the retained app state's client,
runtime, user store, languages and Fs. The window constructor applies all returned
bounds/centered-layout fields and creates the Workspace/MultiWorkspace wrappers.
These constructors are external module calls in the Rust source.

`NativeApi.multi_workspace` returns a cloned `WeakEntity` for the current window's
root. The window owns its canonical strong `Entity`; its lifetime must be
independent of the source workspace. A primary closed-checkout open captures this
weak handle before checking the checkout, upgrades it to start the Add operation,
and upgrades it again to activate the resulting workspace. Losing the source
workspace while filesystem checks await only suppresses its progress/error UI.
The `open_local` Add request identifies this root through `entity_id`; its returned
workspace is an adopted native lease. Activation carries both the root identity
and the opened workspace identity.

`query` obtains immutable environment/repository/workspace snapshots, path naming,
remote branch labels, worktree creation targets, native focus, and subscriptions.
`switch_paths` and `workspace_for_paths` delegate the external worktree-service and
`PathList` normalization/remote-host identity rules. They are deliberately distinct
from the V picker logic that groups, excludes and orders those workspaces. An
`initial` snapshot includes the source-common-directory mapping for visible
worktrees in a delta clone. Snapshot IDs are weak routing identities; actions must
revalidate target availability.

`action` applies GPUI/project/workspace side effects. A deferred workspace
activation with `require_membership` must run on the foreground queue and recheck
that the target still belongs to the window before activating it. All create,
switch, close, notify, dismissal, setup-task and error-toast decisions are made
in V. Missing operational callbacks fail explicitly. Release callbacks default to
no-ops for hosts with no native resources; real native bindings must provide them.

## Async scheduling, dismissal and cleanup

The foreground executor calls `WorktreePicker.poll(now_ms)` after task wakeups and
timer ticks. `now_ms` must be monotonic. The module runs at most 16 branch lookups
concurrently, waits up to 500 ms for a source checkout after the delta list is
ready, and merges a late source checkout independently. Each branch-completion
wakeup immediately fills the available slots from pending checkouts, so a new
wave cannot stall waiting for an unrelated timer. A pending group load
requires a wakeup at that deadline even if its source task has not completed.

Replacing a fuzzy task or dropping the group loader cancels its unique native
future. Detached work uses `cancel_on_drop = false`: releasing its task lease does
not cancel the native operation. Completed task leases are explicitly and
idempotently released before transitioning phases, also covering the pinned
compiler's popped-owning-value loop cleanup gap.

Native dismissal must be queued until the current borrowed model call returns.
**Before removing a picker from its native view, call `picker.take_detached()`
and move the returned `DetachedWork` to the foreground executor.** Once all
borrows have ended, consume the removed picker with `drop_owned(picker)` in the
native teardown path. Poll the detached work until `is_finished()`. This owns the
remaining open/remote/delete/close continuations
independently of the picker. Open and remote phases continue after picker
destruction. A delete or close already in progress finishes its native request,
then discards its dead-picker update, matching the original weak update failure.
The behavior example explicitly consumes the picker and original workspace with
`drop_owned`, asserts their native releases, and only then polls the executor.
The pinned compiler omitted dropping temporary strong handles in the direct-return
`environment()` and `workspace_id()` helpers after upgrading a weak source
workspace. Those helpers now explicitly drop the temporary strong handle before
returning. The lifecycle harness also uses explicit consuming teardown, so it
does not claim to verify arbitrary native scope-exit behavior. After explicit destruction the harness verifies
remote creation/opening and all session/project/window lease releases. It also
keeps a separate window root alive and verifies that a local checkout still opens
and activates after the original source workspace has been destroyed.

## Rendering and callbacks

`Ui` is an owned native-render plan: row labels, byte highlights, branch and SHA,
icons/colors, separators, tooltips, loading state, buttons, selection, truncation,
focus and static layout styles are resolved by V. The native UI renderer realizes
those records using its equivalent of the original GPUI/UI components. Loading
worktree rows show `Deleting…` with a small rotating load-circle icon; the footer
uses 12 px key bindings and the original border/padding/gaps.

Route row callbacks through `click_open_new_window(path)`, `hover_delete(index,
hovered)`, `click_delete(path)` and `remove_from_window(path)`. The first and third
look up the live row by its captured owned path, preventing stale indices from
acting on another row. Modifier events update the Alt force-delete state and
notify the tooltip. `DeleteWorktreeTooltip` owns its observation subscription and
retains only a weak picker entity. Outer mouse-down dismisses the picker; the
setup action dismisses and propagates. Footer buttons dispatch their original
confirm/secondary-confirm/delete/setup actions.

## Verification

Run:

```sh
python3 scripts/record_worktree_picker_translation.py /path/to/pinned/zed
V_COMPILER=/path/to/v_ownership python3 scripts/check_worktree_picker_ownership.py
```

The check builds every declaration with `-ownership -no-skip-unused -shared`,
executes the behavior example, verifies Arc identity and Weak expiry, and requires
use-after-move failures for host, entity, entry, path snapshot and task owners at
the intended source lines. Owned HEAD parsing uses pure return helpers to avoid
duplicate cleanup emitted by the pinned compiler for a nested tuple-return
continuation; the twenty-checkout case exercises the `.invalid` fallback without
any double-free diagnostics. The source records cover every production function,
macro, closure, async block and derive site; their inventory alone does not prove
semantic equivalence. Native primitives are test doubles in these checks; a live
native Zed integration still needs the supplied adapter contracts implemented.
