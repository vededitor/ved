// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// Complete source-indexed comment preservation; inline test-module comments excluded.
// Adapted explanations also accompany the translated implementation.

// git_store.rs:L130:C001
// /// Git matches every pathspec against every index entry, so the cost of a

// git_store.rs:L131:C002
// /// scoped `git status`/`git diff` grows with the number of paths. On large

// git_store.rs:L132:C003
// /// repositories a scan of the whole repository is cheaper than this many paths.

// git_store.rs:L176:C004
// /// These operation counts are used to ensure that head and index text

// git_store.rs:L177:C005
// /// values read from the git repository are up-to-date with any hunk staging

// git_store.rs:L178:C006
// /// operations that have been performed on the BufferDiff.

// git_store.rs:L179:C007
// ///

// git_store.rs:L180:C008
// /// The operation count is incremented immediately when the user initiates a

// git_store.rs:L181:C009
// /// hunk stage/unstage operation. Then, upon finishing writing the new index

// git_store.rs:L182:C010
// /// text do disk, the `operation count as of write` is updated to reflect

// git_store.rs:L183:C011
// /// the operation count that prompted the write.

// git_store.rs:L189:C012
// /// The optimistic, in-flight index state: the sole input to the index write,

// git_store.rs:L190:C013
// /// expressed relative to the currently-loaded index text (`I0`). Never shown

// git_store.rs:L191:C014
// /// to any view (views use per-diff pending hunks). Cleared when a

// git_store.rs:L192:C015
// /// recalculation settles.

// git_store.rs:L193:C016
// ///

// git_store.rs:L194:C017
// /// `I0` is immutable for the lifetime of any pending edit (the index text

// git_store.rs:L195:C018
// /// buffer is only fast-forwarded when a recalculation settles, which clears

// git_store.rs:L196:C019
// /// this state in the same update), so byte offsets stay valid for the whole

// git_store.rs:L197:C020
// /// window.

// git_store.rs:L233:C021
// /// HEAD and index text.

// git_store.rs:L235:C022
// /// Index text.

// git_store.rs:L248:C023
// /// Sends this load's result, given the result of loading its `revisions`.

// git_store.rs:L264:C024
// // Like `GitRepository::load_index_text`, treats an unreadable index entry as a

// git_store.rs:L265:C025
// // missing one, so the unstaged diff still opens.

// git_store.rs:L277:C026
// /// Loads all groups' revisions with one `git cat-file` process. One unreadable revision fails the

// git_store.rs:L278:C027
// /// whole batch, so after a failure each group is retried in its own process.

// git_store.rs:L283:C028
// // `git cat-file --batch` reads one revision per line, so `load_revisions` fails any batch with

// git_store.rs:L284:C029
// // a newline in a revision. Loading those groups on their own keeps them from sending every

// git_store.rs:L285:C030
// // other group to the retries below.

// git_store.rs:L324:C031
// // A batch can hold many texts, so decode them off the main thread.

// git_store.rs:L619:C032
// /// Either:

// git_store.rs:L620:C033
// /// - the user owns `.git`

// git_store.rs:L621:C034
// /// - the user doesn't own `.git`, but has both of:

// git_store.rs:L622:C035
// ///   - OS-level read permissions

// git_store.rs:L623:C036
// ///   - the directory is marked as safe (git config safe.directory)

// git_store.rs:L626:C037
// /// The user is not the owner of `.git`, and one of the following is true:

// git_store.rs:L627:C038
// /// - the directory is not marked as safe (git config safe.directory)

// git_store.rs:L628:C039
// /// - the user does not have OS-level read permissions to `.git`

// git_store.rs:L769:C040
// /// Absolute path to the directory holding this worktree's Git state.

// git_store.rs:L770:C041
// ///

// git_store.rs:L771:C042
// /// For a linked worktree this is the worktree-specific directory under the

// git_store.rs:L772:C043
// /// common Git directory, such as `<main>/.git/worktrees/<name>`.

// git_store.rs:L774:C044
// /// Absolute path to the repository's common Git directory.

// git_store.rs:L775:C045
// ///

// git_store.rs:L776:C046
// /// For a normal checkout this is `<work_directory>/.git`. For a linked

// git_store.rs:L777:C047
// /// worktree this is the common Git directory shared by all worktrees. If

// git_store.rs:L778:C048
// /// that common directory is a bare repository, there may be no main

// git_store.rs:L779:C049
// /// worktree path to derive from it.

// git_store.rs:L810:C050
// /// Represents the handler of a git cat-file --batch process within Zed

// git_store.rs:L811:C051
// /// It's used to lazily fetch commit data as needed (whatever a user is viewing)

// git_store.rs:L813:C052
// /// The handler is open and processing requests

// git_store.rs:L815:C053
// /// The handler closed because it didn't receive any requests in the last 10s

// git_store.rs:L816:C054
// /// or hasn't been open before

// git_store.rs:L855:C055
// // For a local repository, holds paths that have had worktree events since the last status scan completed,

// git_store.rs:L856:C056
// // and that should be examined during the next status scan.

// git_store.rs:L864:C057
// // The most recent diff base load job's loads, and `job_id` just after that job was queued.

// git_store.rs:L1039:C058
// /// Bool is true when the repository that's updated is the active repository

// git_store.rs:L1315:C059
// // The folder opened in Zed isn't necessarily the repo root; it may be

// git_store.rs:L1316:C060
// // a subdirectory of it, e.g. opening `~/code/myrepo/backend` when the

// git_store.rs:L1317:C061
// // repo lives at `~/code/myrepo`. So match any repo whose work directory

// git_store.rs:L1318:C062
// // contains the folder. Nested repos can produce multiple matches, e.g.

// git_store.rs:L1319:C063
// // opening `~/code/myrepo/vendor/lib` where `vendor/lib` is a submodule

// git_store.rs:L1320:C064
// // matches both `myrepo` and the submodule; `max_by_key` then picks the

// git_store.rs:L1321:C065
// // innermost match (the submodule), which the folder actually belongs to.

// git_store.rs:L1466:C066
// // If this unstaged diff was first opened as the uncommitted diff's

// git_store.rs:L1467:C067
// // secondary, its index text wasn't highlighted. Enable it now and

// git_store.rs:L1468:C068
// // recalc so the language gets applied to the deleted (base) side.

// git_store.rs:L1523:C069
// /// Opens the staged (HEAD-vs-index) diff for the given buffer, along with

// git_store.rs:L1524:C070
// /// the index text buffer that is the diff's main buffer.

// git_store.rs:L1585:C071
// /// Stages the worktree changes covered by `worktree_ranges`, acting on the

// git_store.rs:L1586:C072
// /// given unstaged (index-vs-worktree) diff. Used by both the unstaged-changes

// git_store.rs:L1587:C073
// /// view and the uncommitted (gutter) controls: "stage" means the same index

// git_store.rs:L1588:C074
// /// change regardless of which view it was invoked from, so callers holding an

// git_store.rs:L1589:C075
// /// uncommitted diff pass its unstaged secondary.

// git_store.rs:L1590:C076
// ///

// git_store.rs:L1591:C077
// /// Decomposes the worktree region into the unstaged hunks it covers, so no

// git_store.rs:L1592:C078
// /// worktree->index projection is needed. Optimistically suppresses the staged

// git_store.rs:L1593:C079
// /// hunks from the unstaged diff and, if the uncommitted diff happens to be

// git_store.rs:L1594:C080
// /// open, marks the corresponding uncommitted hunks as staging.

// git_store.rs:L1613:C081
// // Decompose: the unstaged hunks the worktree region covers carry the

// git_store.rs:L1614:C082
// // index range directly. Sorting by buffer offset also sorts by index

// git_store.rs:L1615:C083
// // offset, since the hunks are non-overlapping. We read the raw hunks

// git_store.rs:L1616:C084
// // (ignoring optimistic suppression) so that re-staging a hunk that was

// git_store.rs:L1617:C085
// // optimistically staged and then unstaged still finds it. The footprints

// git_store.rs:L1618:C086
// // let the patch drop earlier edits the region covers even where the raw

// git_store.rs:L1619:C087
// // diff is empty (re-staging a hunk that is staged on disk but

// git_store.rs:L1620:C088
// // optimistically unstaged).

// git_store.rs:L1634:C089
// // The uncommitted hunks the region covers get the optimistic

// git_store.rs:L1635:C090
// // "staging" secondary status (free cross-view update).

// git_store.rs:L1655:C091
// // The worktree file is gone: staging removes it from the index.

// git_store.rs:L1706:C092
// /// Unstages the worktree changes covered by `worktree_ranges`, acting on the

// git_store.rs:L1707:C093
// /// given uncommitted (HEAD-vs-worktree) diff, invoked from the uncommitted

// git_store.rs:L1708:C094
// /// (gutter) controls. Uses the worktree->index projection (the hard part)

// git_store.rs:L1709:C095
// /// because the acted-on hunks are HEAD-vs-worktree.

// git_store.rs:L1766:C096
// /// Unstages staged (HEAD-vs-index) hunks covered by `index_ranges` (in the

// git_store.rs:L1767:C097
// /// index text buffer's coordinates), acting on the given staged diff,

// git_store.rs:L1768:C098
// /// invoked from the staged-changes view. The acted-on hunks already carry

// git_store.rs:L1769:C099
// /// an index range, so no projection is needed; optimistically suppresses

// git_store.rs:L1770:C100
// /// them from the staged diff.

// git_store.rs:L1822:C101
// /// Derives the desired index text from the buffer's optimistic patch and

// git_store.rs:L1823:C102
// /// schedules the write.

// git_store.rs:L1930:C103
// // Remove the entry on failure too, so the next call retries the load.

// git_store.rs:L1944:C104
// /// Opens the diff that editors display in the gutter: the uncommitted diff

// git_store.rs:L1945:C105
// /// when the diff base is HEAD, otherwise a diff against the base blob.

// git_store.rs:L1961:C106
// // The inner `None` means the file was added since the base and

// git_store.rs:L1962:C107
// // diffs against empty content.

// git_store.rs:L2024:C108
// // todo(lw): hot foreground spawn

// git_store.rs:L2160:C109
// // The deleted (base) side of a standalone unstaged diff

// git_store.rs:L2161:C110
// // is the index, so highlight it. The recalc kicked off by

// git_store.rs:L2162:C111
// // `diff_bases_changed` below applies the language.

// git_store.rs:L2240:C112
// /// Whether this buffer's index text is known to match its committed text

// git_store.rs:L2241:C113
// /// without comparing contents, i.e. whether the texts share one allocation.

// git_store.rs:L2242:C114
// /// In a downstream project, this can only be true if the upstream sent

// git_store.rs:L2243:C115
// /// `Mode::IndexMatchesHead`.

// git_store.rs:L2314:C116
// /// Blames a buffer.

// git_store.rs:L2390:C117
// // If we're not in a Git repo, check whether this is a Rust source

// git_store.rs:L2391:C118
// // file in the Cargo registry (presumably opened with go-to-definition

// git_store.rs:L2392:C119
// // from a normal Rust file). If so, we can put together a permalink

// git_store.rs:L2393:C120
// // using crate metadata.

// git_store.rs:L2699:C121
// /// Update our list of repositories and schedule git scans in response to a notification from a worktree,

// git_store.rs:L3035:C122
// // trigger an empty `UpdateRepository` to ensure remote active_repo_id is set correctly

// git_store.rs:L3172:C123
// // Whenever a buffer's file path changes, it's possible that the

// git_store.rs:L3173:C124
// // new path is actually a path that is being tracked by a git

// git_store.rs:L3174:C125
// // repository. In that case, we'll want to update the buffer's

// git_store.rs:L3175:C126
// // `BufferDiffState`, in case it already has one.

// git_store.rs:L3321:C127
// /// The label to show for each repository, disambiguated against every other

// git_store.rs:L3322:C128
// /// repository in the workspace. See [`disambiguated_display_names`].

// git_store.rs:L3338:C129
// /// Returns the main repository working directory for the given worktree.

// git_store.rs:L3339:C130
// /// For normal checkouts this equals the worktree's own path. For linked

// git_store.rs:L3340:C131
// /// worktrees it points back to the main worktree, if one exists. Linked

// git_store.rs:L3341:C132
// /// worktrees attached to a bare repository have no main worktree path.

// git_store.rs:L3479:C133
// // Prevent running git config commands for collab.

// git_store.rs:L3486:C134
// // TODO: Implement this for remote repositories.

// git_store.rs:L4146:C135
// // todo(git_graph) this could happen if the request fails, we should encode an error case

// git_store.rs:L4751:C136
// // In fact, we don't quite know what we're doing here, as we're sending askpass password unencrypted, but..

// git_store.rs:L5333:C137
// // Find all repository paths that belong to this repo

// git_store.rs:L5340:C138
// // All paths prefixed by a given repo will constitute a continuous range.

// git_store.rs:L5358:C139
// // Now, let's filter out the "duplicate" entries that were processed by multiple distinct repos.

// git_store.rs:L5361:C140
// // Process tasks from the back: iterating backwards allows us to see more-specific paths first.

// git_store.rs:L5362:C141
// // We always want to assign a path to it's innermost repository.

// git_store.rs:L5533:C142
// /// Whether the index text is known to match the committed text, without

// git_store.rs:L5534:C143
// /// comparing their contents. Always true when both texts were set by a

// git_store.rs:L5535:C144
// /// single `DiffBasesChange::SetBoth`, which shares one allocation between

// git_store.rs:L5536:C145
// /// them. May be false even when the contents are equal, if the texts were

// git_store.rs:L5537:C146
// /// loaded separately.

// git_store.rs:L5866:C147
// // Dropping BufferDiff can be expensive, so yield back to the event loop

// git_store.rs:L5867:C148
// // for a bit

// git_store.rs:L5939:C149
// // Dropping BufferDiff can be expensive, so yield back to the event loop

// git_store.rs:L5940:C150
// // for a bit

// git_store.rs:L5969:C151
// // This checks whether all pending stage/unstage operations

// git_store.rs:L5970:C152
// // have quiesced (i.e. both the corresponding write and the

// git_store.rs:L5971:C153
// // read of that write have completed). If not, then we cancel

// git_store.rs:L5972:C154
// // this recalculation attempt to avoid invalidating pending

// git_store.rs:L5973:C155
// // state too quickly; another recalculation will come along

// git_store.rs:L5974:C156
// // later and clear the pending state once the state of the index has settled.

// git_store.rs:L6327:C157
// /// Returns the main worktree path for this repository, if one exists.

// git_store.rs:L6328:C158
// ///

// git_store.rs:L6329:C159
// /// Linked worktrees attached to bare repositories do not have a main

// git_store.rs:L6330:C160
// /// worktree. For linked worktrees attached to a non-bare repository, the

// git_store.rs:L6331:C161
// /// common Git directory is the main worktree's `.git` directory.

// git_store.rs:L6346:C162
// /// The path that anchors a linked worktree's location: the main worktree

// git_store.rs:L6347:C163
// /// when one exists, otherwise the repository's identity path (relevant for

// git_store.rs:L6348:C164
// /// bare repositories).

// git_store.rs:L6354:C165
// /// Computes the path where a new linked worktree for this repository

// git_store.rs:L6355:C166
// /// would be created, based on the `git.worktree_directory` setting.

// git_store.rs:L6389:C167
// /// Returns true if this repository is a linked worktree, that is, one that

// git_store.rs:L6390:C168
// /// was created from another worktree.

// git_store.rs:L6391:C169
// ///

// git_store.rs:L6392:C170
// /// Returns `false` for both the main worktree and submodules.

// git_store.rs:L6461:C171
// /// This is the name that will be displayed in the repository selector for this repository.

// git_store.rs:L6472:C172
// /// Computes the label to show for each of the given repositories: the leaf

// git_store.rs:L6473:C173
// /// directory name on its own where that already identifies the repository, and

// git_store.rs:L6474:C174
// /// as many parent components as it takes to tell colliding names apart where it

// git_store.rs:L6475:C175
// /// does not.

// git_store.rs:L6476:C176
// ///

// git_store.rs:L6477:C177
// /// A workspace that checks every project out into a directory of the same name

// git_store.rs:L6478:C178
// /// would otherwise render as a list of identical rows — git submodules parked

// git_store.rs:L6479:C179
// /// under `<service>/src`, or worktrees under `<project>/<worktree>`.

// git_store.rs:L6484:C180
// // Leaf first, so a depth counts back from the directory name. `Path` would split

// git_store.rs:L6485:C181
// // by the host's rules, but a remote project's paths follow the remote's style,

// git_store.rs:L6486:C182
// // so split on the project's own separators instead.

// git_store.rs:L6493:C183
// // `.` and `..` are not names a label can be built from, and the

// git_store.rs:L6494:C184
// // `Path::components` this replaces dropped them too.

// git_store.rs:L6498:C185
// // A label is a suffix of the path, never the whole of it, which the root

// git_store.rs:L6499:C186
// // is already excluded from; drop a Windows drive prefix for the same

// git_store.rs:L6500:C187
// // reason, so a label is never capped at `C:`.

// git_store.rs:L6578:C188
// // Record the merge state for newly conflicted paths

// git_store.rs:L6587:C189
// // Clear state for paths that are no longer conflicted and for which the merge heads have changed

// git_store.rs:L6605:C190
// // The worker awaits its own shared state. Poll this wrapper too, so

// git_store.rs:L6606:C191
// // auto-fetch does not depend on a manual operation initializing it first.

// git_store.rs:L6657:C192
// // Loads queued on the old worker are canceled with it, so later loads need a new job.

// git_store.rs:L6808:C193
// // scan id greater than 2 means the initial snapshot was calculated,

// git_store.rs:L6809:C194
// // otherwise we don't need to refresh the graph state

// git_store.rs:L6816:C195
// // Tags are only changed by explicit user actions, never during the initial scan.

// git_store.rs:L6920:C196
// // A buffer whose texts fail to load keeps its current diff bases.

// git_store.rs:L7238:C197
// /// Restores `paths` in the working tree.

// git_store.rs:L7239:C198
// ///

// git_store.rs:L7240:C199
// /// With `Some(commit)`, the index and working tree are reset to that commit,

// git_store.rs:L7241:C200
// /// discarding staged and unstaged changes. With `None`, only the working tree

// git_store.rs:L7242:C201
// /// is restored from the index, so staged changes are kept.

// git_store.rs:L8428:C202
// // `is_created` rather than `is_untracked`, so that staging a new file does not

// git_store.rs:L8429:C203
// // move it out of the untracked set: `git add` makes it `Tracked { Added }`, but

// git_store.rs:L8430:C204
// // the panel still lists it under "Untracked" and the user expects it left alone.

// git_store.rs:L8437:C205
// // An empty pathspec would make `git stash push` stash everything.

// git_store.rs:L8700:C206
// // TODO would be nice to not have to do this manually

// git_store.rs:L8734:C207
// // Kept for wire compatibility: older remote clients run the pre-commit hook explicitly

// git_store.rs:L8735:C208
// // via `proto::RunGitHook` before committing. New code lets `git commit` run hooks itself.

// git_store.rs:L8736:C209
// //

// git_store.rs:L8737:C210
// // TODO: remove together with `proto::RunGitHook` once all supported peers commit without

// git_store.rs:L8738:C211
// // sending it (see the deprecation note on the message in git.proto).

// git_store.rs:L8879:C212
// // Re-checked every tick rather than once up front, because a

// git_store.rs:L8880:C213
// // repository can be trusted (or restricted) at any point in the

// git_store.rs:L8881:C214
// // session.

// git_store.rs:L9099:C215
// // TODO would be nice to not have to do this manually

// git_store.rs:L9449:C216
// /// If this is a linked worktree (*NOT* the main checkout of a repository),

// git_store.rs:L9450:C217
// /// returns the path for the linked worktree.

// git_store.rs:L9451:C218
// ///

// git_store.rs:L9452:C219
// /// Returns None if this is the main checkout.

// git_store.rs:L9546:C220
// /// Returns the creation time of a linked worktree's git metadata

// git_store.rs:L9547:C221
// /// directory. See [`GitRepository::worktree_created_at`]. For remote

// git_store.rs:L9548:C222
// /// projects the stat runs on the remote host, where the worktree's

// git_store.rs:L9549:C223
// /// filesystem lives.

// git_store.rs:L9809:C224
// // When forcing, delete the worktree directory ourselves before

// git_store.rs:L9810:C225
// // invoking git. `git worktree remove` can remove the admin

// git_store.rs:L9811:C226
// // metadata in `.git/worktrees/<name>` but fail to delete the

// git_store.rs:L9812:C227
// // working directory (it continues past directory-removal errors),

// git_store.rs:L9813:C228
// // leaving an orphaned folder on disk. Deleting first guarantees

// git_store.rs:L9814:C229
// // the directory is gone, and `git worktree remove --force`

// git_store.rs:L9815:C230
// // tolerates a missing working tree while cleaning up the admin

// git_store.rs:L9816:C231
// // entry. We keep this inside the `Local` arm so that for remote

// git_store.rs:L9817:C232
// // projects the deletion runs on the remote machine (where the

// git_store.rs:L9818:C233
// // `GitRemoveWorktree` RPC is handled against the local repo on

// git_store.rs:L9819:C234
// // the headless server) using its own filesystem.

// git_store.rs:L9820:C235
// //

// git_store.rs:L9821:C236
// // After a successful removal, also delete any empty ancestor

// git_store.rs:L9822:C237
// // directories between the worktree path and the configured

// git_store.rs:L9823:C238
// // base directory used when creating linked worktrees.

// git_store.rs:L9824:C239
// //

// git_store.rs:L9825:C240
// // Non-force removals are left untouched before git runs:

// git_store.rs:L9826:C241
// // `git worktree remove` must see the dirty working tree to

// git_store.rs:L9827:C242
// // refuse the operation.

// git_store.rs:L9952:C243
// // Older servers ignore `includes_worktree` and use the existing fields,

// git_store.rs:L9953:C244
// // so HEAD keeps this request valid as a committed-only fallback.

// git_store.rs:L10237:C245
// // We don't store any merge head state for downstream projects; the upstream

// git_store.rs:L10238:C246
// // will track it and we will just get the updated conflicts

// git_store.rs:L10493:C247
// // Joining only the most recently queued job keeps loads ordered with other git jobs.

// git_store.rs:L10501:C248
// // The job owns the only `Rc`, so its loads are canceled if it's dropped without running,

// git_store.rs:L10502:C249
// // and no load can join once it starts.

// git_store.rs:L10597:C250
// /// Bypasses the serial git job queue: blobs are content-addressed, so this read

// git_store.rs:L10598:C251
// /// doesn't depend on the status snapshot, and a diff issues one per changed file.

// git_store.rs:L10771:C252
// /// currently running git command and when it started

// git_store.rs:L10853:C253
// // TODO: Correctly handle remote repositories, where the user

// git_store.rs:L10854:C254
// // that's running the Zed remote may not own the `.git/`

// git_store.rs:L10855:C255
// // directory. For now we just return `GitAccess::Yes` so that

// git_store.rs:L10856:C256
// // remoting continues working as expected.

// git_store.rs:L10891:C257
// /// If `path` is a git linked worktree checkout, resolves it to the main

// git_store.rs:L10892:C258
// /// repository's identity path. For regular linked worktrees this is the main

// git_store.rs:L10893:C259
// /// repository's working directory; for linked worktrees backed by a bare repo

// git_store.rs:L10894:C260
// /// such as `.bare`, this is the parent project directory users think of as the

// git_store.rs:L10895:C261
// /// repository root. Returns `None` if `path` is a normal repository, not a git

// git_store.rs:L10896:C262
// /// repo, or if resolution fails.

// git_store.rs:L10897:C263
// ///

// git_store.rs:L10898:C264
// /// Resolution works by:

// git_store.rs:L10899:C265
// /// 1. Reading the `.git` file to get the `gitdir:` pointer

// git_store.rs:L10900:C266
// /// 2. Following that to the worktree-specific git directory

// git_store.rs:L10901:C267
// /// 3. Reading the `commondir` file to find the shared `.git` directory

// git_store.rs:L10902:C268
// /// 4. Deriving the main repo's identity path from the common dir

// git_store.rs:L10907:C269
// // Normal repo, not a linked worktree

// git_store.rs:L10909:C270
// // It's a .git file — parse the gitdir: pointer

// git_store.rs:L10913:C271
// // Submodules also use a `.git` file, but they are independent projects whose

// git_store.rs:L10914:C272
// // identity is their own working directory (`path`), not the superproject's

// git_store.rs:L10915:C273
// // `.git/modules/<name>` git dir. Leave them unresolved.

// git_store.rs:L10919:C274
// // Read commondir to find the main .git directory

// git_store.rs:L10928:C275
// /// Validates that the resolved worktree directory is acceptable:

// git_store.rs:L10929:C276
// /// - The setting must not be an absolute path.

// git_store.rs:L10930:C277
// /// - The resolved path must be either a subdirectory of the working

// git_store.rs:L10931:C278
// ///   directory or a subdirectory of its parent (i.e., a sibling).

// git_store.rs:L10932:C279
// ///

// git_store.rs:L10933:C280
// /// Returns `Ok(resolved_path)` or an error with a user-facing message.

// git_store.rs:L10939:C281
// // Check the original setting before trimming, since a path like "///"

// git_store.rs:L10940:C282
// // is absolute but becomes "" after stripping trailing separators.

// git_store.rs:L10941:C283
// // Use `has_root` here because `/tmp/worktrees` is also not a relative path

// git_store.rs:L11021:C284
// /// Returns the repository's identity path given its common Git directory.

// git_store.rs:L11022:C285
// ///

// git_store.rs:L11023:C286
// /// This is the canonical, on-disk path used for project grouping and as the

// git_store.rs:L11024:C287
// /// basis for display names. The goal is to return the directory the user

// git_store.rs:L11025:C288
// /// thinks of as "the project":

// git_store.rs:L11026:C289
// ///

// git_store.rs:L11027:C290
// /// - If `common_dir`'s last component starts with `.` (e.g. `.git` for a

// git_store.rs:L11028:C291
// ///   normal checkout, or `.bare` for a bare clone), the parent directory is

// git_store.rs:L11029:C292
// ///   returned. Both of these are internal Git directories; the parent is the

// git_store.rs:L11030:C293
// ///   meaningful project root.

// git_store.rs:L11031:C294
// /// - Otherwise (e.g. `zed.git` for a bare clone), `common_dir` itself is

// git_store.rs:L11032:C295
// ///   returned — it is already a meaningful on-disk path.

// git_store.rs:L11044:C296
// /// Returns a short name for a linked worktree suitable for UI display

// git_store.rs:L11045:C297
// ///

// git_store.rs:L11046:C298
// /// Uses the main worktree path to come up with a short name that disambiguates

// git_store.rs:L11047:C299
// /// the linked worktree from the main worktree.

// git_store.rs:L11110:C300
// // Delta appends `-2`, `-3`, … to a mount path that is taken, so that suffix tells two checkouts of one namespace apart.

// git_store.rs:L13865:C301
// /// This snapshot computes the repository state on the foreground thread while

// git_store.rs:L13866:C302
// /// running the git commands on the background thread. We update branch, head,

// git_store.rs:L13867:C303
// /// remotes, and worktrees first so the UI can react sooner, then compute file

// git_store.rs:L13868:C304
// /// state and emit those events immediately after.
