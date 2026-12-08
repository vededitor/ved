module gitbranchmode

// Complete pinned Rust comment inventory; corresponding V logic is in branch.v.
/// `None` until a base is known. The list only exists in branch mode, so
/// the panel runs no tree diffs otherwise.
/// A failed reload keeps the files from the last base that loaded, so
/// they're hidden to show the error instead.
/// Picked in the panel, or adopted from the active branch diff tab while
/// in branch mode. Cleared on leaving branch mode.
/// Looked up only when needed, because the branch list changes on every
/// commit, fetch and push.
/// Requests waiting on the default branch await clones of this, so
/// dropping one of them leaves the lookup running.
/// Bumped by every lookup and reset. A lookup only writes while the count
/// is still its own, since a cancelled request's clone can keep it running.
/// A request to show branch changes that waits for the default branch to
/// know between switching modes and opening the base picker.
/// The active branch diff tab. Branch mode adopts its base and follows base
/// changes made in the tab's own picker.
/// The empty state's button, which also opens the diff. It uses the
/// default branch, or the picked base when there is none.
/// Whether showing branch changes has to wait for a lookup to know
/// between switching modes and opening the base picker.
// A request waiting on the lookup usually leaves the panel in
// uncommitted mode, so this drops it before the early return.
// The next switch to branch mode starts again from the active tab or
// the default branch, rather than from a base picked long ago.
/// Rows from the previous base would open the new base's diff with their
/// old statuses, so they can't wait for the update debounce.
// The empty state's button opens the default branch's diff, as it
// did before branch mode existed.
// A pending request means a lookup is already running, so this one
// replaces it rather than acting on a default that's being refreshed
// and then having the stale request run on top of it.
// Sync now rather than after the update debounce, so the new base
// starts loading right away.
// Otherwise the pending request could open its own picker once the
// lookup finishes, which toggles this one closed.
// Workspace actions call this while the workspace is being updated, so
// the modal opens once that update has finished.
/// A request waiting on the default branch lookup runs once the lookup
/// finishes, so anything the user does in the meantime that it would undo
/// has to drop it. The lookup itself keeps running.
// A request can adopt the active tab's base before it waits, and
// outside branch mode that base would outlive it.
// This task is the pending one, and dropping a task's handle
// while it runs would cancel it.
/// Branch names don't carry over between repositories, so switching
/// repositories starts again from the new one's default branch.
// The active tab may have become active before the repository switch,
// when it didn't belong to the active repository yet.
// A request left on the old lookup would decide before this one answers.
/// Runs at the start of every entries update, so changes to the mode,
/// repository or base only need to schedule one.
// Uncommitted mode only watches the tab, so a tab looked at long ago
// doesn't decide the base the next time branch mode opens.
/// Reads the watched tab rather than the workspace, because the panel's
/// actions run while the workspace is being updated.
/// The active branch diff tab, if it's at the panel's base and already
/// showing this entry.
/// `DeployBranchDiff` only reuses a tab that holds the display diff's
/// list, so a new tab at the same base shares it. It's only read here:
/// `ensure_display_diff` would move the gutter to the panel's base.
// The check goes at the end so "Uncommitted" lines up with the
// submenu trigger, which has no check slot.
// The user is choosing the base now, so a waiting request shouldn't.
// Only the first load for a base shows this, so refreshes after
// every status change don't flicker.
// Per-file stats against the merge base aren't computed yet.
