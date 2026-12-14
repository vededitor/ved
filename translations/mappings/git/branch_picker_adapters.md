# Branch picker translation

`branchpicker` translates rank 77, `crates/git_ui/src/branch_picker.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`. The production prefix ends at line 2187.
All 67 production bodies, their callbacks/macros, and 31 comments are mapped. Two
explicitly test-only inspection helpers and the trailing inline test module are
excluded under `top 200.txt`'s existing scope policy.

The implementation contains tracked-upstream collapse, stable ordering, selection
priorities, local/remote grouping, fuzzy-result assembly, filtering, creation and
remote-naming states, Git-operation sequencing, force-delete retry, restoration,
dismissal and every render branch. External dependencies have typed contracts.

## Ownership

Use an unmodified V compiler with `-ownership`. There are no unsafe blocks, checker
bypasses, compiler patches or substitute reference counters in the implementation.

`BranchList`, `BranchListDelegate`, `MatchJob`, `MatchResult`, `Task` and
`Subscription` are unique owners. Arrays, strings and maps keep inferred owning
destruction. Read-only accesses borrow via `&`; `Entry.as_branch` borrows its receiver
and returns an independent owning Branch snapshot. The pinned compiler accepted a
returned optional reference escaping its local entry despite an explicit lifetime,
so that unsafe public API was removed. The historical probe and observed limitation
are recorded in [branch_picker_ownership_gap.md](branch_picker_ownership_gap.md).
The replacement snapshot remains valid after its source entry drops. Owned snapshots
also cross async/render boundaries; scoped predicates do not consume their input.

`Host` and `Entity` use real `sync.arc.Arc`. An Entity clone shares one native lease
without copying native state. Acquisition calls `retain_entity` once; the final
Arc releases it once. All retained owners also keep their Host alive. A selection
callback is an Arc-backed Entity, and `select_branch` consumes an owned Branch.
Rendered bindings own cloned picker/focus leases rather than borrowed pointers.

`WeakEntity` owns a native weak token identifying an allocation and generation.
Downgrading must not retain the native object. Upgrade checks liveness atomically
and returns an already-retained identity, adopted without a second retain. Reusing
a numeric ID must not revive an old weak token. Native weak tokens are needed
because separate V wrappers may refer to the same native GPUI allocation.

## Native construction and cleanup

`NativeApi` callbacks name operations in sibling modules or native libraries.
They must be capture-free functions: store callback state in the native host context
identified by the first argument, with its lifetime owned by `Host`/`release_host`.
The current V compiler does not destroy owning captures in stored FnType fields;
resetting a callback table cannot make such captured closures safe. The source's
retained branch-selection callback instead has an explicit Arc-backed callback
Entity whose native payload is released with its last owner.
Uninstalled operations return explicit errors; missing infallible release hooks
panic rather than invent successful cleanup. Host ID zero may omit `release_host`
when no native allocation exists.

`active_repository` returns zero or one already-retained identity. `create_picker`
returns already-retained picker and focus identities. Constructors adopt them.
Other Entity inputs are acquired with `retain_entity` or cloned from existing
owners. `repository_snapshot` returns independent branch/current-branch/error data.
The global-filter getter returns All when GPUI has no saved global value.

Subscriptions are unique owners. The host delivers repository events to
`repository_changed`, picker events to `on_picker_dismiss`, and tooltip observations
to its rendering notification path. Delivery begins only after registration returns
and uses a generation-safe weak target ID. Dropping a subscription unregisters it.

## Async boundaries

`start_operation` borrows the live repository while starting real native work and
returns a unique receiver ticket. Its request preserves operation kind,
remote/force flags, name/URL and optional base. The receiver owns its request data
and the dependencies required by that external operation; the adapter must not
add an unconditional GPUI repository retain. The selected Rust file has two
different capture lifetimes, preserved explicitly in V:

| Operation | Selected-file repository capture |
|---|---|
| Create branch, change branch, delete branch | An Entity Arc remains owned by the task through its await or cancellation. |
| Create remote, load default branch, load remote URLs | Only the returned receiver is retained. The initiating Entity is borrowed while starting the request. |

An independently owned receiver may therefore outlive the initiating repository
entity when the underlying external operation does not itself need that entity.
The list and deletion continuation retain their own repository owners separately,
just as the Rust delegate and deletion future do.

`await_operation` resolves the actual receiver. Its outer `!` is an entity/update/
receiver failure; `OperationReply.error_text` is the inner Git failure. Only the
latter participates in force-delete retry. Drop cancels unjoined work and releases
the ticket once; completed work is released without cancellation. Completion also
releases the task's selected-file repository captures. `detach_task` receives an
owning `DetachedTaskCaptures` containing the Host and the exact zero-or-one Entity
capture set. On success it consumes the native ticket, handles the provided
error-title/detail policy, and owns eventual ticket/capture cleanup. The retained
Host keeps its callback context alive until detached work finishes, even for
receiver-only tasks. The attempted transfer receives cloned shared captures;
failure must dispose that attempted transfer without consuming the ticket, so
the original Task remains owned and cancellable. No borrowed V references may
be retained by the detached executor.

V exposes mutable one-shot `wait`/`detach` methods rather than Rust's consuming task
methods. Both reject an already completed/detached state before a native call.
The Task value itself is move-only. Default-branch and remote-URL tasks start
independently, and `finish_loader` applies them. Default-branch errors become
absence; remote-URL errors are logged.

Convenience methods resolve waits while holding a mutable list borrow. Hosts must
serialize callback delivery and never reenter the same list while it is borrowed.
Nonblocking hosts may split at the typed continuation boundaries: `begin_update`
owns the branch/filter/selection snapshot, `MatchJob.evaluate` awaits fuzzy results,
and `finish_update` reads the live state and restore-selection slot before applying
them. Discarding a job destroys its snapshot without retaining a list.

`fuzzy_match` implements `fuzzy_nucleo::match_strings_async` with default options and
a 10,000-result cap. It returns candidate IDs and highlight positions in matcher
order. V filters and constructs candidates, validates IDs, groups results stably
and appends creation choices. `normalize_branch_name`, URL parsing, Git-provider
parsing/icons and Git timestamp formatting remain explicit sibling primitives.
URL parsing receives the normalized text with every leading `git@` removed.
V calls the typed Unix-timestamp conversion, catches conversion failure and calls
the UTC clock locally. The formatting adapter receives that valid timestamp and
returns the configured Git date and enhanced absolute timestamp. Test doubles verify boundary inputs; no new matching
algorithm or URL parser is claimed to replace those dependencies.

## Rendering and callbacks

`UiNode` owns layout, labels, style roles, children and bindings. Tokens correspond
to source GPUI/UI calls, including flex/gap/spacing, palette roles, truncation,
popover anchors, section borders and icon sizes. A host renderer supplies those
external primitives and retains/consumes complete nodes if they outlive rendering.
The V plan contains warning banners, filter menus, exact text, metadata, tooltips,
local/remote headers, conditional affordances and all footer cases.

`render_match`, `render_header` and `render_footer` return a unique `RenderPlan`
containing zero or one root node. A native frame takes ownership of this plan and
drops it after its final use, destroying all nested owner payloads. Standalone
`UiNode.drop` also releases every owned field. The explicit plan owner avoids
conservative ownership inference around arrays returned from borrowed receivers.
Unique aggregate destructors reset their arrays/maps to empty storage and drop
nested native owners explicitly; empty replacements allocate no backing storage.
Scoped tasks and upgraded weak leases use explicit deferred drops, keeping native
lifetime balance independent of conservative inference around returned results. `RenderSettings` snapshots the relevant project settings.
`render_editor` takes the retained concrete editor expected by Rust's downcast.

The host routes Binding values to `dispatch_binding`. Its boolean carries Alt for
modifier events and hover state for hover events. Delete clicks read current Alt;
remote-tracking tooltips never offer separate force delete. A
`delete_branch_tooltip` node is instantiated through `new_delete_tooltip`, which
observes a weak picker and retains focus. `picker_hover` snapshots its live state.
Menu actions focus their handle before dispatch. Open deferred filter menus suppress
outside cancellation and guarded dismissal. Embedded selectors hide their filter
and reset only their local filter to All, leaving the global saved filter intact.

The remote-URL confirmation path preserves its modal and defers placeholder
refresh, clearing the query and notification until the current picker update
returns. Clearing triggers matching the empty query. No dismiss is emitted until
the remote name is confirmed. Creation emits its own dismiss followed by confirm's
dismiss, retaining the original observable sequence.

## Reproduction

```sh
python3 scripts/record_branch_picker_translation.py /path/to/pinned/zed
python3 scripts/audit_ranks_77_87_99.py /path/to/pinned/zed --module branchpicker
V_COMPILER=/path/to/v scripts/test_branch_picker.sh
V_COMPILER=/path/to/v scripts/check_branch_picker_ownership.sh
```

The audit checks exact source SHA-256/Git blob identity, all production mappings,
macros, closures, async blocks, derives and both exact and adapted comments. Behavior
tests cover decisions and native resource balance. Real Git processes, native GPUI
painting and the original fuzzy matcher remain host integration work.

The standalone behavior script first builds every production declaration as a shared
library with `-no-skip-unused -ownership -gc none`, then builds and runs the behavior
fixture. The ownership script checks four intended rejections: reusing a moved
delegate, task or returned Branch snapshot, and moving an entry while a live borrow
still needs it. Its positive control verifies an owning snapshot after its original
entry has dropped, independent cloning and a unique-owner transfer. The accepted
historical borrow-escape probe is not counted as a successful rejection.
