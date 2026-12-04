// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

// Exact production Rust comment ledger; lines 1–957.

// Rust source line 21
/// The plan for archiving a single git worktree root.

// Rust source line 22
///

// Rust source line 23
/// A thread can have multiple folder paths open, so there may be multiple

// Rust source line 24
/// `RootPlan`s per archival operation. Each one captures everything needed to

// Rust source line 25
/// persist the worktree's git state and then remove it from disk.

// Rust source line 26
///

// Rust source line 27
/// All fields are gathered synchronously by [`build_root_plan`] while the

// Rust source line 28
/// worktree is still loaded in open projects. This is important because

// Rust source line 29
/// workspace removal tears down project and repository entities, making

// Rust source line 30
/// them unavailable for the later async persist/remove steps.

// Rust source line 33
/// Absolute path of the git worktree on disk.

// Rust source line 35
/// Absolute path to the main git repository this worktree is linked to.

// Rust source line 36
/// Used both for creating a git ref to prevent GC of WIP commits during

// Rust source line 37
/// [`persist_worktree_state`], and for `git worktree remove` during

// Rust source line 38
/// [`remove_root`].

// Rust source line 40
/// Every open `Project` that has this worktree loaded, so they can all

// Rust source line 41
/// call `remove_worktree` and release it during [`remove_root`].

// Rust source line 42
/// Multiple projects can reference the same path when the user has the

// Rust source line 43
/// worktree open in more than one workspace.

// Rust source line 45
/// The `Repository` entity for this linked worktree, used to run git

// Rust source line 46
/// commands (create WIP commits, stage files, reset) during

// Rust source line 47
/// [`persist_worktree_state`].

// Rust source line 49
/// The branch the worktree was on, so it can be restored later.

// Rust source line 50
/// `None` if the worktree was in detached HEAD state.

// Rust source line 52
/// Remote connection options for the project that owns this worktree,

// Rust source line 53
/// used to create temporary remote projects when the main repo isn't

// Rust source line 54
/// loaded in any open workspace.

// Rust source line 56
/// The creation time of the worktree's git metadata directory that was

// Rust source line 57
/// recorded when Zed created the worktree. [`remove_root`] re-stats the

// Rust source line 58
/// directory and refuses to delete anything if the time has changed,

// Rust source line 59
/// which means the worktree was recreated outside Zed.

// Rust source line 63
/// A `Project` that references a worktree being archived, paired with the

// Rust source line 64
/// `WorktreeId` it uses for that worktree.

// Rust source line 65
///

// Rust source line 66
/// The same worktree path can appear in multiple open workspaces/projects

// Rust source line 67
/// (e.g. when the user has two windows open that both include the same

// Rust source line 68
/// linked worktree). Each one needs to call `remove_worktree` and wait for

// Rust source line 69
/// the release during [`remove_root`], otherwise the project would still

// Rust source line 70
/// hold a reference to the directory and `git worktree remove` would fail.

// Rust source line 81
/// Resolves the Zed-managed worktrees base directory for a given repo.

// Rust source line 82
///

// Rust source line 83
/// This intentionally reads the *global* `git.worktree_directory` setting

// Rust source line 84
/// rather than any project-local override, because Zed always uses the

// Rust source line 85
/// global value when creating worktrees and the archive check must match.

// Rust source line 95
/// Builds a [`RootPlan`] for archiving the git worktree at `path`.

// Rust source line 96
///

// Rust source line 97
/// This is a synchronous planning step that must run *before* any workspace

// Rust source line 98
/// removal, because it needs live project and repository entities that are

// Rust source line 99
/// torn down when a workspace is removed. It does three things:

// Rust source line 100
///

// Rust source line 101
/// 1. Finds every `Project` across all open workspaces that has this

// Rust source line 102
///    worktree loaded (`affected_projects`).

// Rust source line 103
/// 2. Looks for a `Repository` entity whose snapshot identifies this path

// Rust source line 104
///    as a linked worktree (`worktree_repo`), which is needed for the git

// Rust source line 105
///    operations in [`persist_worktree_state`].

// Rust source line 106
/// 3. Determines the `main_repo_path` — the parent repo that owns this

// Rust source line 107
///    linked worktree — needed for both git ref creation and

// Rust source line 108
///    `git worktree remove`.

// Rust source line 109
///

// Rust source line 110
/// Returns `None` if the path is not a linked worktree (main worktrees

// Rust source line 111
/// cannot be archived to disk) or if no open project has it loaded.

// Rust source line 172
// Only linked worktrees can be archived to disk via `git worktree remove`.

// Rust source line 173
// Main worktrees must be left alone — git refuses to remove them.

// Rust source line 177
// Only archive worktrees that live inside the Zed-managed worktrees

// Rust source line 178
// directory (configured via `git.worktree_directory`). Worktrees the

// Rust source line 179
// user created outside that directory should be left untouched.

// Rust source line 185
// Only archive worktrees that Zed explicitly created. The directory

// Rust source line 186
// check above constrains paths, but the database record is what

// Rust source line 187
// distinguishes a Zed-created worktree from one the user manually

// Rust source line 188
// created under the same directory layout. The recorded creation time

// Rust source line 189
// is re-verified against the filesystem in [`remove_root`] before

// Rust source line 190
// anything is deleted.

// Rust source line 210
/// Removes a worktree from all affected projects and deletes it from disk

// Rust source line 211
/// via `git worktree remove`.

// Rust source line 212
///

// Rust source line 213
/// This is the destructive counterpart to [`persist_worktree_state`]. It

// Rust source line 214
/// first detaches the worktree from every [`AffectedProject`], waits for

// Rust source line 215
/// each project to fully release it, then asks the main repository to

// Rust source line 216
/// delete the worktree directory. If the git removal fails, the worktree

// Rust source line 217
/// is re-added to each project via [`rollback_root`].

// Rust source line 240
// The worktree is gone, so its registry record is now stale. If the

// Rust source line 241
// user later creates a new worktree at the same path outside Zed, a

// Rust source line 242
// leftover record would only be saved by the creation time check, so

// Rust source line 243
// remove it eagerly.

// Rust source line 257
/// Confirms that the worktree on disk is still the one Zed created, by

// Rust source line 258
/// comparing the creation time of its git metadata directory against the

// Rust source line 259
/// time recorded when Zed created it.

// Rust source line 260
///

// Rust source line 261
/// Outcomes:

// Rust source line 262
/// - Creation time matches the recorded one: proceed.

// Rust source line 263
/// - Worktree directory no longer exists: proceed — there is nothing on

// Rust source line 264
///   disk to protect, and removal will only clean up git metadata.

// Rust source line 265
/// - Creation time differs: the worktree was removed and recreated outside

// Rust source line 266
///   Zed. The registry record is removed (so subsequent archival attempts

// Rust source line 267
///   skip the worktree entirely) and an error is returned so the caller

// Rust source line 268
///   leaves the directory untouched.

// Rust source line 269
/// - Creation time cannot be read: return an error but keep the record,

// Rust source line 270
///   since the failure may be transient (e.g. a disconnected remote).

// Rust source line 322
// `Repository::remove_worktree` with `force = true` deletes the working

// Rust source line 323
// directory before running `git worktree remove --force`, so there's no

// Rust source line 324
// need to touch the filesystem here. For remote projects that cleanup

// Rust source line 325
// runs on the headless server via the `GitRemoveWorktree` RPC, which is

// Rust source line 326
// the only code path with access to the remote machine's filesystem.

// Rust source line 333
// `project` may be a live workspace project or a temporary one created

// Rust source line 334
// by `find_or_create_repository`. In the temporary case we must keep it

// Rust source line 335
// alive until the repo removes the worktree

// Rust source line 341
/// Finds a live `Repository` entity for the given path, or creates a temporary

// Rust source line 342
/// project to obtain one.

// Rust source line 343
///

// Rust source line 344
/// `Repository` entities can only be obtained through a `Project` because

// Rust source line 345
/// `GitStore` (which creates and manages `Repository` entities) is owned by

// Rust source line 346
/// `Project`. When no open workspace contains the repo we need, we spin up a

// Rust source line 347
/// headless project just to get a `Repository` handle. For local paths this is

// Rust source line 348
/// a `Project::local`; for remote paths we build a `Project::remote` through

// Rust source line 349
/// the connection pool (reusing the existing SSH transport), which requires

// Rust source line 350
/// the caller to pass the matching `RemoteConnectionOptions` so we only match

// Rust source line 351
/// and fall back onto projects that share the same remote identity. The

// Rust source line 352
/// caller keeps the returned `Entity<Project>` alive for the duration of the

// Rust source line 353
/// git operations, then drops it.

// Rust source line 354
///

// Rust source line 355
/// Future improvement: decoupling `GitStore` from `Project` so that

// Rust source line 356
/// `Repository` entities can be created standalone would eliminate this

// Rust source line 357
/// temporary-project workaround.

// Rust source line 366
// First, try to find a live repository in any open workspace whose

// Rust source line 367
// remote connection matches (so a local `/project` and a remote

// Rust source line 368
// `/project` are not confused).

// Rust source line 403
// For remote paths, create a fresh RemoteClient through the connection

// Rust source line 404
// pool (reusing the existing SSH transport) and build a temporary

// Rust source line 405
// remote project. Each RemoteClient gets its own server-side headless

// Rust source line 406
// project, so there are no RPC routing conflicts with other projects.

// Rust source line 474
/// Re-adds the worktree to every affected project after a failed

// Rust source line 475
/// [`remove_root`].

// Rust source line 485
/// Saves the worktree's full git state so it can be restored later.

// Rust source line 486
///

// Rust source line 487
/// This creates two detached commits (via [`create_archive_checkpoint`] on

// Rust source line 488
/// the `GitRepository` trait) that capture the staged and unstaged state

// Rust source line 489
/// without moving any branch ref. The commits are:

// Rust source line 490
///   - "WIP staged": a tree matching the current index, parented on HEAD

// Rust source line 491
///   - "WIP unstaged": a tree with all files (including untracked),

// Rust source line 492
///     parented on the staged commit

// Rust source line 493
///

// Rust source line 494
/// After creating the commits, this function:

// Rust source line 495
///   1. Records the commit SHAs, branch name, and paths in a DB record.

// Rust source line 496
///   2. Links every thread referencing this worktree to that record.

// Rust source line 497
///   3. Creates a git ref on the main repo to prevent GC of the commits.

// Rust source line 498
///

// Rust source line 499
/// On success, returns the archived worktree DB row ID for rollback.

// Rust source line 510
// Create two detached WIP commits without moving the branch.

// Rust source line 517
// Create DB record

// Rust source line 551
// Link all threads on this worktree to the archived record

// Rust source line 588
// Create git ref on main repo to prevent GC of the detached commits.

// Rust source line 589
// This is fatal: without the ref, git gc will eventually collect the

// Rust source line 590
// WIP commits and a later restore will silently fail.

// Rust source line 603
// See note in `remove_root_after_worktree_removal`: this may be a live

// Rust source line 604
// or temporary project; dropping only matters in the temporary case.

// Rust source line 610
/// Undoes a successful [`persist_worktree_state`] by deleting the git ref

// Rust source line 611
/// on the main repo and removing the DB record. Since the WIP commits are

// Rust source line 612
/// detached (they don't move any branch), no git reset is needed — the

// Rust source line 613
/// commits will be garbage-collected once the ref is removed.

// Rust source line 615
// Delete the git ref on main repo

// Rust source line 622
// See note in `remove_root_after_worktree_removal`: this may be a

// Rust source line 623
// live or temporary project; dropping only matters in the temporary

// Rust source line 624
// case.

// Rust source line 628
// Delete the DB record

// Rust source line 640
/// Restores a previously archived worktree back to disk from its DB record.

// Rust source line 641
///

// Rust source line 642
/// Creates the git worktree at the original commit (the branch never moved

// Rust source line 643
/// during archival since WIP commits are detached), switches to the branch,

// Rust source line 644
/// then uses [`restore_archive_checkpoint`] to reconstruct the staged/

// Rust source line 645
/// unstaged state from the WIP commit trees.

// Rust source line 672
// Create worktree at the original commit — the branch still points

// Rust source line 673
// here because archival used detached commits.

// Rust source line 694
// Attempt to check out the branch the worktree was previously on.

// Rust source line 701
// Branch checkout succeeded. Check whether the branch has moved since

// Rust source line 702
// we archived the worktree, by comparing HEAD to the expected SHA.

// Rust source line 711
// Branch still points at the original commit; we're all done!

// Rust source line 714
// The branch has moved. We don't want to restore the worktree to

// Rust source line 715
// a different filesystem state, so checkout the original commit

// Rust source line 716
// in detached HEAD state.

// Rust source line 753
// We weren't able to check out the branch, most likely because it was deleted.

// Rust source line 754
// This is fine; users will often delete old branches! We'll try to recreate it.

// Rust source line 774
// Restore the staged/unstaged state from the WIP commit trees.

// Rust source line 775
// read-tree --reset -u applies the unstaged tree (including deletions)

// Rust source line 776
// to the working directory, then a bare read-tree sets the index to

// Rust source line 777
// the staged tree without touching the working directory.

// Rust source line 794
// Re-register the restored worktree as Zed-created so it can be

// Rust source line 795
// archived again later.

// Rust source line 822
/// Deletes the git ref and DB records for a single archived worktree.

// Rust source line 823
/// Used when an archived worktree is no longer referenced by any thread.

// Rust source line 829
// Delete the git ref from the main repo

// Rust source line 840
// See note in `remove_root_after_worktree_removal`: this may be a

// Rust source line 841
// live or temporary project; dropping only matters in the temporary

// Rust source line 842
// case.

// Rust source line 846
// Delete the DB records

// Rust source line 854
/// Cleans up all archived worktree data associated with a thread being deleted.

// Rust source line 855
///

// Rust source line 856
/// This unlinks the thread from all its archived worktrees and, for any

// Rust source line 857
/// archived worktree that is no longer referenced by any other thread,

// Rust source line 858
/// deletes the git ref and DB records.

// Rust source line 915
/// Collects every `Workspace` entity across all open `MultiWorkspace` windows.
