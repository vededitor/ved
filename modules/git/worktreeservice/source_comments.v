module worktreeservice

// Production comment ledger, retained verbatim from pinned Rust source.
// Rust 34: A remote-tracking branch reference parsed into its remote and branch parts,
// Rust 35: e.g. `origin/main` -> remote `origin`, branch `main`.
// Rust 60: A "create new worktree" option offered to the user. The set of targets is
// Rust 61: derived from repository state by [`worktree_create_targets`] so that the
// Rust 62: worktree picker and the sidebar's new-thread menu stay in sync.
// Rust 100: Determines which "create new worktree" options to surface for the given
// Rust 101: repository state: prefer the remote default branch when it differs from the
// Rust 102: current branch, and otherwise offer the current branch.
// Rust 123: Whether a worktree operation is creating a new one or switching to an
// Rust 124: existing one. Controls whether the source workspace's state (dock layout,
// Rust 125: open files, agent panel draft) is inherited by the destination.
// Rust 278: User-initiated retry of a foreground create.
// Rust 313: Classifies the project's visible worktrees into git-managed repositories
// Rust 314: and non-git paths. Each unique repository is returned only once.
// Rust 357: Resolves a branch target into the ref the new worktree should be based on.
// Rust 358: Returns `None` for `CurrentBranch`, meaning "use the current HEAD".
// Rust 451: Kicks off an async git-worktree creation for each repository. Returns:
// Rust 452: 
// Rust 453: - `creation_infos`: a vec of `(repo, new_path, receiver)` tuples.
// Rust 454: - `path_remapping`: `(old_work_dir, new_worktree_path)` pairs for remapping editor tabs.
// Rust 455: 
// Rust 456: Multiple entries in `git_repos` can be linked worktrees of the *same*
// Rust 457: underlying repository (e.g. a project that has both the main checkout and
// Rust 458: one of its linked worktrees open as separate Zed worktrees). Those entries
// Rust 459: resolve to the same target path via [`project::git_store::RepositorySnapshot::path_for_new_linked_worktree`],
// Rust 460: so we create the new worktree only once and remap every contributing
// Rust 461: work directory onto it. Without this dedup, the second `git worktree add`
// Rust 462: fails with "already exists".
// Rust 498: Only the first repo that resolves to a given target path
// Rust 499: actually creates the worktree; subsequent linked worktrees of
// Rust 500: the same repository just contribute a path remapping.
// Rust 521: Waits for every in-flight worktree creation to complete. If any
// Rust 522: creation fails, all successfully-created worktrees are rolled back
// Rust 523: (removed) so the project isn't left in a half-migrated state.
// Rust 560: Rollback all attempted worktrees
// Rust 629: Propagates worktree trust from the source workspace to the new workspace.
// Rust 630: If the source project's worktrees are all trusted, the new worktree paths
// Rust 631: will also be trusted automatically.
// Rust 676: After trust propagation, refresh the security modal on the new workspace
// Rust 677: so it dismisses itself if there are no more restricted worktrees.
// Rust 686: Handles the `CreateWorktree` action generically, without any agent panel involvement.
// Rust 687: Creates a new git worktree, opens the workspace, restores layout and files.
// Rust 688: Errors are surfaced to the user via toasts; the new workspace handle is
// Rust 689: discarded. Use [`create_worktree_workspace`] when you need the resulting
// Rust 690: workspace (e.g., the `create_thread` agent tool spawns a thread in it).
// Rust 704: The user explicitly asked to create a worktree, so foreground it.
// Rust 711: Outcome of [`create_worktree_workspace`].
// Rust 713: The newly opened workspace.
// Rust 715: True when the project contained more than one Zed worktree backed by
// Rust 716: the same underlying git repository, so they were consolidated into a
// Rust 717: single new worktree (they resolve to the same target path). Callers
// Rust 718: that care — like the `create_thread` agent tool — can use this to warn
// Rust 719: that the result may not reflect every source worktree's state.
// Rust 723: Same as [`handle_create_worktree`], but returns a `Task` that resolves to
// Rust 724: the new workspace once worktree creation and post-open setup are
// Rust 725: complete. The caller receives errors as `Result`s and is expected to
// Rust 726: handle them. Note that a small set of early failures (no git repositories,
// Rust 727: disconnected remote, mid-creation `git fetch` failure) still surface a
// Rust 728: toast on the source workspace so the user understands why the action
// Rust 729: didn't take effect; the same error is also returned to the caller.
// Rust 730: 
// Rust 731: Used by the `create_thread` agent tool to spawn a sibling thread inside
// Rust 732: the newly-opened workspace.
// Rust 733: 
// Rust 734: The new workspace is opened in the **background** (added as a retained
// Rust 735: tab without switching to it or moving focus), and it's a clean checkout
// Rust 736: rather than inheriting the source workspace's open files and dock layout.
// Rust 737: This mirrors how the agent's non-worktree threads are created in the
// Rust 738: background rather than yanking the user away from what they're doing.
// Rust 752: Agent-created worktree workspaces open in the background.
// Rust 780: Guard against concurrent creation. We treat a concurrent creation as
// Rust 781: a hard error here so the caller can surface it; the user-facing
// Rust 782: wrapper [`handle_create_worktree`] swallows the error via
// Rust 783: `detach_and_log_err`, matching the pre-existing silent return.
// Rust 918: Guard against concurrent creation
// Rust 984: List existing worktrees from all repos to detect name collisions
// Rust 1070: Record each created worktree so thread archival can later verify that
// Rust 1071: Zed created it before deleting it from disk. Failures are non-fatal:
// Rust 1072: the worktree just won't be eligible for automatic archival.
// Rust 1083: `path_remapping` has one entry per source git repo, while `created_paths`
// Rust 1084: has one per *unique* target worktree. When the former is larger, two or
// Rust 1085: more source repos were linked worktrees of the same underlying
// Rust 1086: repository and `start_worktree_creations` consolidated them.
// Rust 1151: Switching is always an explicit, foreground user action.
// Rust 1158: Core workspace opening logic shared by both create and switch flows.
// Rust 1159: Returns the newly opened workspace entity so callers can do post-open
// Rust 1160: work (e.g., the `create_thread` agent tool spawns a thread inside it).
// Rust 1181: When `activate` is false the new workspace is opened in the background
// Rust 1182: (e.g. the agent's `create_thread` tool), so it should be a clean
// Rust 1183: checkout rather than inheriting the source workspace's open files and
// Rust 1184: dock layout. The state transfer only applies when we're foregrounding
// Rust 1185: a freshly-created worktree for the user.
// Rust 1291: Remap every previously-open file path into the new worktree.
// Rust 1364: Clear the creation status on the SOURCE workspace so its title bar
// Rust 1365: stops showing the loading indicator immediately.
// Rust 1376: Background open: register the new workspace as a retained tab
// Rust 1377: but leave the user where they are.
// Rust 1383: Run create-worktree setup hooks regardless of foreground vs
// Rust 1384: background — the worktree was created either way.
