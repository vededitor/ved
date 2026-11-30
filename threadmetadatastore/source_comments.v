// SPDX-License-Identifier: GPL-3.0-or-later
// Every comment from the pinned rank-54 production span.
// Source documentary discrepancies are preserved; executable V follows Rust logic.
module threadmetadatastore

// thread_metadata_store.rs:L41:C001
// /// Stable, hyphenated string form suitable for use as a key.

// thread_metadata_store.rs:L63:C002
// /// List all sidebar thread metadata from an arbitrary SQLite connection.

// thread_metadata_store.rs:L64:C003
// ///

// thread_metadata_store.rs:L65:C004
// /// This is used to read thread metadata from another release channel's

// thread_metadata_store.rs:L66:C005
// /// database without opening a full `ThreadSafeConnection`.

// thread_metadata_store.rs:L72:C006
// // Thread import reads the database of another release channel, whose migrations may not have added `delta_clones` yet.

// thread_metadata_store.rs:L79:C007
// /// Run the `ThreadMetadataDb` migrations on a raw connection.

// thread_metadata_store.rs:L80:C008
// ///

// thread_metadata_store.rs:L81:C009
// /// This is used in tests to set up the sidebar_threads schema in a

// thread_metadata_store.rs:L82:C010
// /// temporary database.

// thread_metadata_store.rs:L101:C011
// /// Migrate existing thread metadata from native agent thread store to the new metadata storage.

// thread_metadata_store.rs:L102:C012
// /// We skip migrating threads that do not have a project.

// thread_metadata_store.rs:L103:C013
// ///

// thread_metadata_store.rs:L104:C014
// /// TODO: Remove this after N weeks of shipping the sidebar

// thread_metadata_store.rs:L112:C015
// // Wait for `ThreadStore`'s initial reload to complete. Without this,

// thread_metadata_store.rs:L113:C016
// // reading `entries()` races with the store's async population from

// thread_metadata_store.rs:L114:C017
// // disk and usually observes an empty iterator, silently skipping the

// thread_metadata_store.rs:L115:C018
// // migration on every launch. The regression test

// thread_metadata_store.rs:L116:C019
// // `test_migration_awaits_thread_store_reload` pins this behavior.

// thread_metadata_store.rs:L160:C020
// // For each batch of newly-migrated threads, keep the 5 most recent

// thread_metadata_store.rs:L161:C021
// // per project unarchived. Previously this was gated on

// thread_metadata_store.rs:L162:C022
// // `is_first_migration` (an empty `sidebar_threads`), which meant any

// thread_metadata_store.rs:L163:C023
// // subsequent batch of newly-discovered legacy threads got migrated as

// thread_metadata_store.rs:L164:C024
// // fully archived. Running the rescue per-batch keeps the behavior

// thread_metadata_store.rs:L165:C025
// // idempotent across partial migrations and re-runs.

// thread_metadata_store.rs:L185:C026
// // Manually save each entry to the database and call reload, otherwise

// thread_metadata_store.rs:L186:C027
// // we'll end up triggering lots of reloads after each save

// thread_metadata_store.rs:L347:C028
// /// Lightweight metadata for any thread (native or ACP), enough to populate

// thread_metadata_store.rs:L348:C029
// /// the sidebar list and route to the correct load path when clicked.

// thread_metadata_store.rs:L355:C030
// /// User-supplied title that takes precedence over `title`. Set when the

// thread_metadata_store.rs:L356:C031
// /// user renames a thread, so that subsequent agent-driven title updates

// thread_metadata_store.rs:L357:C032
// /// (e.g. from `SessionInfoUpdate`) don't clobber the user's choice.

// thread_metadata_store.rs:L361:C033
// /// When a user last interacted to send a message (including queueing).

// thread_metadata_store.rs:L362:C034
// /// Doesn't include the time when a queued message is fired.

// thread_metadata_store.rs:L370:C035
// /// A thread is a draft until its first message is sent, at which point

// thread_metadata_store.rs:L371:C036
// /// it gets an ACP `session_id`.

// thread_metadata_store.rs:L408:C037
// /// Derives worktree display info from a thread's stored path list.

// thread_metadata_store.rs:L409:C038
// ///

// thread_metadata_store.rs:L410:C039
// /// For each path in the thread's `folder_paths`, produces a

// thread_metadata_store.rs:L411:C040
// /// [`ThreadItemWorktreeInfo`] with a short display name, full path, and whether

// thread_metadata_store.rs:L412:C041
// /// the worktree is the main checkout or a linked git worktree. When

// thread_metadata_store.rs:L413:C042
// /// multiple main paths exist and a linked worktree's short name alone

// thread_metadata_store.rs:L414:C043
// /// wouldn't identify which main project it belongs to, the main project

// thread_metadata_store.rs:L415:C044
// /// name is prefixed for disambiguation (e.g. `project:feature`).

// thread_metadata_store.rs:L460:C045
// // When the group has multiple main worktree paths and the thread's

// thread_metadata_store.rs:L461:C046
// // folder paths don't all share the same short name, prefix each

// thread_metadata_store.rs:L462:C047
// // linked worktree chip with its main project name so the user knows

// thread_metadata_store.rs:L463:C048
// // which project it belongs to.

// thread_metadata_store.rs:L501:C049
// /// Record of a git worktree that was archived (deleted from disk) when its

// thread_metadata_store.rs:L502:C050
// /// last thread was archived.

// thread_metadata_store.rs:L504:C051
// /// Auto-incrementing primary key.

// thread_metadata_store.rs:L506:C052
// /// Absolute path to the directory of the worktree before it was deleted.

// thread_metadata_store.rs:L507:C053
// /// Used when restoring, to put the recreated worktree back where it was.

// thread_metadata_store.rs:L508:C054
// /// If the path already exists on disk, the worktree is assumed to be

// thread_metadata_store.rs:L509:C055
// /// already restored and is used as-is.

// thread_metadata_store.rs:L511:C056
// /// Absolute path of the main repository ("main worktree") that owned this worktree.

// thread_metadata_store.rs:L512:C057
// /// Used when restoring, to reattach the recreated worktree to the correct main repo.

// thread_metadata_store.rs:L513:C058
// /// If the main repo isn't found on disk, unarchiving fails because we only store

// thread_metadata_store.rs:L514:C059
// /// commit hashes, and without the actual git repo being available, we can't restore

// thread_metadata_store.rs:L515:C060
// /// the files.

// thread_metadata_store.rs:L517:C061
// /// Branch that was checked out in the worktree at archive time. `None` if

// thread_metadata_store.rs:L518:C062
// /// the worktree was in detached HEAD state, which isn't supported in Zed, but

// thread_metadata_store.rs:L519:C063
// /// could happen if the user made a detached one outside of Zed.

// thread_metadata_store.rs:L520:C064
// /// On restore, we try to switch to this branch. If that fails (e.g. it's

// thread_metadata_store.rs:L521:C065
// /// checked out elsewhere), we auto-generate a new one.

// thread_metadata_store.rs:L523:C066
// /// SHA of the WIP commit that captures files that were staged (but not yet

// thread_metadata_store.rs:L524:C067
// /// committed) at the time of archiving. This commit can be empty if the

// thread_metadata_store.rs:L525:C068
// /// user had no staged files at the time. It sits directly on top of whatever

// thread_metadata_store.rs:L526:C069
// /// the user's last actual commit was.

// thread_metadata_store.rs:L528:C070
// /// SHA of the WIP commit that captures files that were unstaged (including

// thread_metadata_store.rs:L529:C071
// /// untracked) at the time of archiving. This commit can be empty if the user

// thread_metadata_store.rs:L530:C072
// /// had no unstaged files at the time. It sits on top of `staged_commit_hash`.

// thread_metadata_store.rs:L531:C073
// /// After doing `git reset` past both of these commits, we're back in the state

// thread_metadata_store.rs:L532:C074
// /// we had before archiving, including what was staged, what was unstaged, and

// thread_metadata_store.rs:L533:C075
// /// what was committed.

// thread_metadata_store.rs:L535:C076
// /// SHA of the commit that HEAD pointed at before we created the two WIP

// thread_metadata_store.rs:L536:C077
// /// commits during archival. After resetting past the WIP commits during

// thread_metadata_store.rs:L537:C078
// /// restore, HEAD should land back on this commit. It also serves as a

// thread_metadata_store.rs:L538:C079
// /// pre-restore sanity check (abort if this commit no longer exists in the

// thread_metadata_store.rs:L539:C080
// /// repo) and as a fallback target if the WIP resets fail.

// thread_metadata_store.rs:L543:C081
// /// The store holds all metadata needed to show threads in the sidebar/the archive.

// thread_metadata_store.rs:L544:C082
// ///

// thread_metadata_store.rs:L545:C083
// /// Listens to ConversationView events and updates metadata when the root thread changes.

// thread_metadata_store.rs:L575:C084
// /// Override for the test DB name used by `ThreadMetadataStore::init_global`.

// thread_metadata_store.rs:L576:C085
// /// When set as a GPUI global, `init_global` uses this name instead of

// thread_metadata_store.rs:L577:C086
// /// deriving one from the thread name. This prevents data from leaking

// thread_metadata_store.rs:L578:C087
// /// across proptest cases that share a thread name.

// thread_metadata_store.rs:L630:C088
// /// Returns all thread IDs.

// thread_metadata_store.rs:L635:C089
// /// Returns the metadata for a specific thread, if it exists.

// thread_metadata_store.rs:L640:C090
// /// Returns the metadata for a thread identified by its ACP session ID.

// thread_metadata_store.rs:L646:C091
// /// Returns all threads.

// thread_metadata_store.rs:L661:C092
// /// Returns all archived threads.

// thread_metadata_store.rs:L666:C093
// /// Returns all threads for the given path list and remote connection,

// thread_metadata_store.rs:L667:C094
// /// excluding archived threads.

// thread_metadata_store.rs:L668:C095
// ///

// thread_metadata_store.rs:L669:C096
// /// When `remote_connection` is `Some`, only threads whose persisted

// thread_metadata_store.rs:L670:C097
// /// `remote_connection` matches by normalized identity are returned.

// thread_metadata_store.rs:L671:C098
// /// When `None`, only local (non-remote) threads are returned.

// thread_metadata_store.rs:L686:C099
// /// Returns threads whose `main_worktree_paths` matches the given path list

// thread_metadata_store.rs:L687:C100
// /// and remote connection, excluding archived threads. This finds threads

// thread_metadata_store.rs:L688:C101
// /// that were opened in a linked worktree but are associated with the given

// thread_metadata_store.rs:L689:C102
// /// main worktree.

// thread_metadata_store.rs:L690:C103
// ///

// thread_metadata_store.rs:L691:C104
// /// When `remote_connection` is `Some`, only threads whose persisted

// thread_metadata_store.rs:L692:C105
// /// `remote_connection` matches by normalized identity are returned.

// thread_metadata_store.rs:L693:C106
// /// When `None`, only local (non-remote) threads are returned.

// thread_metadata_store.rs:L753:C107
// /// Set or clear the user-supplied title for a thread.

// thread_metadata_store.rs:L819:C108
// // Drafts may not have a session_id yet; only index by session

// thread_metadata_store.rs:L820:C109
// // when one is present.

// thread_metadata_store.rs:L879:C110
// // Don't overwrite paths for archived threads — the

// thread_metadata_store.rs:L880:C111
// // project may no longer include the worktree that was

// thread_metadata_store.rs:L881:C112
// // removed during the archive flow.

// thread_metadata_store.rs:L928:C113
// // Dropping the Sender triggers cancellation in the background task.

// thread_metadata_store.rs:L952:C114
// /// Updates a thread's `folder_paths` after an archived worktree has been

// thread_metadata_store.rs:L953:C115
// /// restored to disk. The restored worktree may land at a different path

// thread_metadata_store.rs:L954:C116
// /// than it had before archival, so each `(old_path, new_path)` pair in

// thread_metadata_store.rs:L955:C117
// /// `path_replacements` is applied to the thread's stored folder paths.

// thread_metadata_store.rs:L1012:C118
// /// Apply a mutation to the worktree paths of all threads whose current

// thread_metadata_store.rs:L1013:C119
// /// `folder_paths` matches `current_folder_paths`, then re-index.

// thread_metadata_store.rs:L1014:C120
// /// When `remote_connection` is provided, only threads with a matching

// thread_metadata_store.rs:L1015:C121
// /// remote connection are affected.

// thread_metadata_store.rs:L1323:C122
// // Collab-hosted threads don't own their metadata locally.

// thread_metadata_store.rs:L1330:C123
// // Draft session IDs may change on reload, so let's not save them until they're valid

// thread_metadata_store.rs:L1351:C124
// // Preserve project-dependent fields for archived threads.

// thread_metadata_store.rs:L1352:C125
// // The worktree may already have been removed from the

// thread_metadata_store.rs:L1353:C126
// // project as part of the archive flow, so re-evaluating

// thread_metadata_store.rs:L1354:C127
// // these from the current project state would yield

// thread_metadata_store.rs:L1355:C128
// // empty/incorrect results.

// thread_metadata_store.rs:L1370:C129
// // Threads without a folder path (e.g. started in an empty

// thread_metadata_store.rs:L1371:C130
// // window) are archived by default so they don't get lost,

// thread_metadata_store.rs:L1372:C131
// // because they won't show up in the sidebar. Users can reload

// thread_metadata_store.rs:L1373:C132
// // them from the archive.

// thread_metadata_store.rs:L1380:C133
// // Draft has been promoted: drop its persisted prompt since the

// thread_metadata_store.rs:L1381:C134
// // promoted thread now owns its prompt state via the native

// thread_metadata_store.rs:L1382:C135
// // agent's thread database.

// thread_metadata_store.rs:L1539:C136
// /// List all sidebar thread metadata, ordered by updated_at descending.

// thread_metadata_store.rs:L1540:C137
// ///

// thread_metadata_store.rs:L1541:C138
// /// Only returns threads that have a `session_id`.

// thread_metadata_store.rs:L1546:C139
// /// Upsert metadata for a thread.

// thread_metadata_store.rs:L1547:C140
// ///

// thread_metadata_store.rs:L1548:C141
// /// Drafts are persisted with `session_id = None`. They get a real

// thread_metadata_store.rs:L1549:C142
// /// session_id on promotion (when the first message is sent) and

// thread_metadata_store.rs:L1550:C143
// /// then flow through this same upsert path.

// thread_metadata_store.rs:L1629:C144
// /// Delete metadata for a single thread.
