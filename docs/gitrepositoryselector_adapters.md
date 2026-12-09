# Repository selector (rank 937)

This module translates the sixteen production functions and all thirty original
comments from `crates/git_ui/src/repository_selector.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`. The commented-out alternative filter
is preserved as a comment; it is not enabled as executable behavior.

`RepositoryHandle` owns an Arc native repository resource. Cloning keeps the
same native allocation alive, and its final owner runs the supplied release
callback. Repository names and status are read through `Host` each time, so the
selector observes native changes without storing stale repository snapshots.
Display-name overrides are owned by the delegate. A stable, case-insensitive
sort preserves the source ordering for equal names. Unicode lowercasing reuses
the repository's generated Rust-compatible tables from `filterlanguages`, with
their MIT notice and provenance retained, including expanding mappings and
contextual final sigma.

The constructor copies the sorted references into the original/filtered lists
and selects the active repository. `update_matches` consumes its query and
creates an owned `MatchTask` containing the captured name/reference snapshots.
An executor may run `compute` in the background and call `apply_matches` on the
UI thread. Completion upgrades a weak selector lifetime, re-sorts against live
names, restores active selection and notifies. Expired-target results are
ignored. The source does not cancel older requests; this port also leaves task
ordering to the caller's executor.

Ownership boundaries explicitly destroy the original host repository list,
completed task, applied/discarded result and temporary upgraded selector owners.
This is necessary because the current unmodified compiler can retain some
heap-promoted by-value parameters after a borrow. These `drop_owned` calls act
on the original local aggregates, never on a mutable receiver's field (which
can clone a projection). Generated C was inspected to confirm direct Arc
destruction. A release-counter regression covers an orphaned result and a live
update: entity strong counts progress from two selector owners, to four during
capture, to three after computation, and back to two after application; all four
native resources are released after the last owner. Selector upgrades return to
one strong owner after application and dismissal.

Selection clamping, empty results, confirmation, dismissal, list layout, active
checks and status priority (conflict, deleted, modified, added) execute locally.
The returned status retains the exact tracked/unmerged status codes consumed by
the external `git_status_icon` renderer.

`Host` supplies workspace action registration/project lookup/modal attachment,
GitStore data, native entity reads, picker focus, activation and dismissal.
`ModalFactory` constructs the translated selector at the original 34 rem width.
`MissingHost` fails explicitly. Native picker painting and scheduling still
require attachment; no fake repository or native activation is fabricated.

Tests cover fallback/display names, stable sorting, Unicode queries, async task
completion, active selection, empty selection, current native status, status
priority and expired selector results. Imported ownership controls verify Arc
sharing and reject reuse of a consumed repository handle.
