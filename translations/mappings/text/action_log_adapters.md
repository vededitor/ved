# Action log adapter and ownership contracts

This module translates the production scope of `crates/action_log/src/action_log.rs`
(rank 71 in `top 200.txt`) at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. It implements all 43 production
functions. The inline test module and the test-support-only `TrackedBuffer::diff`
accessor are excluded by the ranking file's scope rule.

## Implemented logic

`actionlog` owns ordered buffer trackers, each review base, unreviewed row patches,
agent-read versions, local file read times, and the most recent rejection's undo.
It implements creation/overwrite/deletion transitions, linked-log forwarding,
user-edit rebasing, acceptance of matching committed changes, selective or complete
keep/reject operations, anchored undo, statistics, stale-buffer selection, and
accepted/rejected-edit telemetry fields. `edits.v` performs the selected source's
point-to-row conversion, edit merging, nonconflicting rebase and committed-hunk
matching directly in V. Byte columns retain Rope's UTF-8 semantics.

## Entity and snapshot ownership

Build with the unmodified `v -ownership` compiler. `Host`, `Entity`, `Snapshot`
and native weak-token handles use real `sync.arc.Arc` allocations. Cloning these
handles retains allocation identity rather than cloning a native buffer or project.
An entity's final owner releases one native strong reference; a snapshot's final
owner releases its native CRDT snapshot token and its owned data.

Buffer-taking methods accept `&Entity` for a scoped borrow and clone the handle
only when a tracker or returned collection retains it. `new_action_log` consumes
the project's strong lease, and `with_linked_action_log` consumes both its log
receiver and the linked log lease. A native task started by `save_buffer` or
`delete_entry` must retain every native object it needs until completion or
cancellation.

The public `project()` accessor returns another strong lease to the same project.
`Snapshot.data()` returns an independently owned copy of its text, version and file
metadata. Likewise, `changed_buffers()` and `stale_buffers()` return ordered arrays
of retained entities. These are deliberate safe ownership adaptations of borrowed
Rust accessors/iterators. They allow callers to retain a result after the original
log or snapshot is dropped. Internal `data_ref()` and `host()` references remain
private, scoped borrows. The compiler revision used for this port did not reject
all lifetime violations through exported receiver-returned references, so those
references are not part of the public API.

Optional internal owners use zero-or-one owned arrays. This represents the same
absence/presence states as Rust `Option`, while avoiding an observed compiler
cleanup defect for boxed optional owning fields. Optional telemetry inputs borrow
the event metadata for the duration of the call. Explicit scoped snapshot drops
and final-owner cleanup release native resources on every local exit; retention
sites clone before cleanup. No `unsafe` block, disabled ownership checker, or
compiler patch is used.

## Native weak entity tokens

`NativeApi.downgrade_entity` creates a weak token for the **native entity
allocation and generation**, not just the particular V `Entity` wrapper. It must
not retain the native value strongly. `upgrade_entity` atomically checks that
allocation and returns an already-retained `EntityIdentity`, or `none` after the
last native strong owner is gone. The V upgrade adopts that reference without
calling `retain_entity` a second time. `release_weak` releases the token metadata
when its final shared V owner is dropped.

This contract preserves undo even when the original V wrapper was dropped but a
separately acquired wrapper or native editor still owns the buffer. Reusing a
numeric native entity ID must not revive a token for its previous generation.

## Diff worker scheduling

`start_maintainer` and `subscribe_buffer` register callbacks addressed by `log_id`.
They must schedule delivery after registration returns, rather than reenter a
partially constructed tracker. `wake_maintainer` schedules
`ActionLog.maintain_diff(buffer_id, maintainer_resource_id)` on the serialized log
executor. The resource ID fences callbacks from a removed/replaced tracker.

The V worker owns queued snapshots, prioritizes all buffer updates over coalesced
Git-base notifications, and opens the optional Git diff once. An unavailable Git
diff is tolerated just as upstream's `.await.ok()` is. A failure while tracking
edits or updating a diff ends that worker and closes its queue; later sends do not
silently restart it. Removing the tracker cancels its registrations and releases
queued snapshots. `git_base_changed` models the watched base-text notification.

Native callbacks returning `!` resolve the corresponding operation and return its
actual result/error. In particular, `set_diff_base` must await completion before
returning actual diff hunks. It cannot report a pending operation as completed.
The current adapter interface resolves these waits synchronously from the worker;
it is not a drop-in implementation of GPUI's event loop. A host must drive native
work without reentering the same mutably borrowed log. CPU rebase/matching logic
executes locally in V.

Save/delete callbacks start work and return owned task tickets immediately.
`Task.wait()` joins all tickets. Reject-all logs each task error and continues the
join; undo-all waits for all saves and intentionally ignores their errors, matching
the source. A failed save retains the already-created undo information. Dropping
an unjoined task cancels its native work and releases the tickets.

## Missing dependency contracts

The function fields in `NativeApi` are the explicit placeholders for unported
external operations:

| Dependency | Adapter responsibility |
| --- | --- |
| GPUI entities | Native strong/weak retention, generations, serialized callback delivery, notification and resource cancellation. |
| Buffer / text CRDT | Owned snapshots, vector versions, edits since a version, stable anchors, anchor resolution, editing and text replacement. |
| BufferDiff | Construction, RestoreDiffOperations, actual diff-base updates and hunk/count snapshots. |
| Project / LSP | LSP registration, opening uncommitted diffs, owned save tasks and deletion tasks. |
| Language | The original line-diff result for agent-base versus Git-base matching. |
| Filesystem | Accurate local file paths, existence/deletion state, mtimes and entry IDs in snapshots. |
| Telemetry | Delivery of the exact named event and agent/session/language/line-count fields. |

An absent required adapter returns an explicit missing-adapter error. Void release,
notification and telemetry hooks have inert placeholders; installing native
allocating callbacks requires installing their corresponding release callbacks.
The native CRDT snapshot token in a copied `SnapshotData` is provenance, not an
extra retained native snapshot: retaining it again must go through `new_snapshot`
and the host's validation/retention callback while that native token remains valid.

`forward_buffer` must route to the linked log's translated `buffer_read_impl`,
`buffer_created_impl`, `buffer_edited_impl`, or `will_delete_buffer`. Forwarded
read/create/edit calls receive `record_file_read_time=false`. For deletion, the
parent's buffer clearing completes before the child captures its own deletion
snapshot. All selected-source branching remains in the V module; the adapter only
crosses the GPUI entity boundary.

## Reproduce coverage and checks

```sh
python3 scripts/record_action_log_translation.py /path/to/zed/crates/action_log/src/action_log.rs
V_COMPILER=/path/to/v_ownership bash scripts/test_actionlog.sh
V_COMPILER=/path/to/v_ownership python3 scripts/check_action_log_ownership.py
```

The provenance, full function map and exact/adapted comment ledger are recorded in
`docs/action_log_upstream.json`, `docs/action_log_translation_map.json` and
`docs/action_log_comment_preservation.json`. These inventories establish traceability;
the behavior and ownership checks supply separate evidence. Native GUI/runtime
integration still requires the adapters above.
