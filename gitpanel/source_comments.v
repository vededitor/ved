// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Complete source comment ledger for crates/git_ui/src/git_panel.rs.
// The executable translation has adapted explanations beside the corresponding
// logic. These indexed originals preserve every production-prefix comment.
// Test-only helper comments remain here for source traceability.

// git_panel.rs:L123:C001
// // TODO: We should revise this part. It seems the indentation width is not aligned with the one in project panel

// git_panel.rs:L126:C002
// // Horizontal offset that aligns the tree indent guides with the row icon column.

// git_panel.rs:L132:C003
// /// Closes the git panel.

// git_panel.rs:L134:C004
// /// Toggles the git panel.

// git_panel.rs:L136:C005
// /// Focuses on the commit message editor.

// git_panel.rs:L138:C006
// /// Focuses on the changes list.

// git_panel.rs:L140:C007
// /// Select next git panel menu item, and show it in the diff view

// git_panel.rs:L142:C008
// /// Select previous git panel menu item, and show it in the diff view

// git_panel.rs:L144:C009
// /// Select first git panel menu item, and show it in the diff view

// git_panel.rs:L146:C010
// /// Select last git panel menu item, and show it in the diff view

// git_panel.rs:L148:C011
// /// Toggles automatic co-author suggestions.

// git_panel.rs:L150:C012
// /// Sorts entries by path.

// git_panel.rs:L152:C013
// /// Sorts entries by name.

// git_panel.rs:L154:C014
// /// Disables grouping entries by status.

// git_panel.rs:L156:C015
// /// Groups entries by status.

// git_panel.rs:L158:C016
// /// Groups entries by staging state.

// git_panel.rs:L160:C017
// /// Toggles showing entries in tree vs flat view.

// git_panel.rs:L162:C018
// /// Expands the selected entry to show its children.

// git_panel.rs:L164:C019
// /// Collapses the selected entry to hide its children.

// git_panel.rs:L166:C020
// /// View unstaged changes

// git_panel.rs:L168:C021
// /// View staged changes

// git_panel.rs:L170:C022
// /// Activates the Changes tab.

// git_panel.rs:L172:C023
// /// Activates the History tab.

// git_panel.rs:L174:C024
// /// Shows the files changed on the current branch since its base branch.

// git_panel.rs:L176:C025
// /// Shows the uncommitted changes.

// git_panel.rs:L178:C026
// /// Picks a base branch and shows the files changed since it.

// git_panel.rs:L186:C027
// /// Shows the current git job queue debug state for the active repository.

// git_panel.rs:L243:C028
// /// Prompts for an optional stash name. Confirming with an empty editor stashes

// git_panel.rs:L244:C029
// /// without `--message`, letting git generate its usual "WIP on ..." description.

// git_panel.rs:L380:C030
// // Offer the stash variant that matches how the list is currently grouped,

// git_panel.rs:L381:C031
// // so the menu mirrors the sections the user can actually see.

// git_panel.rs:L548:C032
// // We only allow a single remote operation at a time to avoid concurrent

// git_panel.rs:L549:C033
// // credential prompts and competing ref/working-tree updates.

// git_panel.rs:L632:C034
// /// `None` means the user never toggled it, so the setting decides.

// git_panel.rs:L656:C035
// /// A non-empty list can still grow on later fetches.

// git_panel.rs:L657:C036
// /// An empty list means the repository has no commits.

// git_panel.rs:L662:C037
// /// Discarding only unstaged changes leaves the index alone, so such an op says

// git_panel.rs:L663:C038
// /// nothing about whether the file is staged.

// git_panel.rs:L707:C039
// /// Which changes discarding a file removes.

// git_panel.rs:L710:C040
// /// Unstage and restore from `HEAD`, dropping staged and unstaged changes.

// git_panel.rs:L712:C041
// /// Restore the working tree from the index, keeping staged changes.

// git_panel.rs:L716:C042
// /// A file to discard and which of its changes to drop.

// git_panel.rs:L732:C043
// /// Whether discarding leaves nothing to restore, so the file is trashed.

// git_panel.rs:L733:C044
// /// A newly added file still has its staged version when only unstaged

// git_panel.rs:L734:C045
// /// changes are discarded.

// git_panel.rs:L740:C046
// /// What clicking a staging control should do.

// git_panel.rs:L741:C047
// ///

// git_panel.rs:L742:C048
// /// In the "staged & unstaged" grouping, a partially staged file appears in both the

// git_panel.rs:L743:C049
// /// "Staged" and "Unstaged" sections at once, so a row's meaning comes from

// git_panel.rs:L744:C050
// /// the section it is rendered in rather than from the file's own state.

// git_panel.rs:L761:C051
// /// Resolves to a concrete direction (`true` = stage), consulting the

// git_panel.rs:L762:C052
// /// current stage status only when no section dictates one.

// git_panel.rs:L808:C053
// // Conflicted files render only under the Conflict section, so the

// git_panel.rs:L809:C054
// // Staged/Unstaged bulk operations must not sweep them up: "Unstage

// git_panel.rs:L810:C055
// // All" would silently un-resolve conflicts, and "Stage All" would

// git_panel.rs:L811:C056
// // silently mark them resolved.

// git_panel.rs:L860:C057
// /// Returns the tree indentation depth for this entry.

// git_panel.rs:L886:C058
// /// The identity a row contributes to the multi-selection: files select their

// git_panel.rs:L887:C059
// /// own row, directories select as a unit covering their descendants.

// git_panel.rs:L893:C060
// /// Identifies whether the current operation targets one file, one directory, or

// git_panel.rs:L894:C061
// /// multiple marked entries.

// git_panel.rs:L902:C062
// /// A live shift-range gesture. Marks are recomputed as the base set plus

// git_panel.rs:L903:C063
// /// everything between the anchor and the cursor on every extension, so

// git_panel.rs:L904:C064
// /// reversing direction shrinks the range instead of growing it.

// git_panel.rs:L911:C065
// /// Tracks, while walking `entries` in display order, whether the current row

// git_panel.rs:L912:C066
// /// sits inside a directory that is part of the multi-selection.

// git_panel.rs:L919:C067
// /// Feeds the next row in display order; returns whether that row is

// git_panel.rs:L920:C068
// /// inside a marked directory.

// git_panel.rs:L936:C069
// // Flat view has no directory rows.

// git_panel.rs:L986:C070
// // Maps visible index to actual entry index.

// git_panel.rs:L987:C071
// // Length equals the number of visible entries.

// git_panel.rs:L988:C072
// // This is needed because some entries (like collapsed directories) may be hidden.

// git_panel.rs:L1128:C073
// /// Identifies a row by section and path. A partially staged file has a row in

// git_panel.rs:L1129:C074
// /// both the "Staged" and "Unstaged" sections, so marks are keyed by both.

// git_panel.rs:L1141:C075
// // staged_state: ToggleState,

// git_panel.rs:L1281:C076
// /// The label for `repository`, disambiguated against every other repository in

// git_panel.rs:L1282:C077
// /// the project.

// git_panel.rs:L1304:C078
// /// Whether the commit editor should fill the vertical height of the panel.

// git_panel.rs:L1306:C079
// /// Whether the commit editor is hidden, leaving only the commit button row.

// git_panel.rs:L1308:C080
// /// Set once the user toggles the editor here, so an untouched workspace keeps

// git_panel.rs:L1309:C081
// /// following `git_panel.commit_editor` instead of pinning its first value.

// git_panel.rs:L1353:C082
// // Only read to compute collaborative co-authors, which requires the `call` feature.

// git_panel.rs:L1377:C083
// /// Uncommitted files, one per path. Staging, discarding and committing

// git_panel.rs:L1378:C084
// /// act on these regardless of which mode `entries` shows.

// git_panel.rs:L1380:C085
// /// Diff editors look up a file's entry for every header they draw.

// git_panel.rs:L1454:C086
// // Only the test-support constructors call this thin wrapper now; production

// git_panel.rs:L1455:C087
// // registration goes through `new_with_serialized_panel` directly. Gate it to

// git_panel.rs:L1456:C088
// // the same cfg as `new_test` so the non-test lib build doesn't see it as dead.

// git_panel.rs:L1500:C089
// // Seed the placeholder editor with the restored draft when the active

// git_panel.rs:L1501:C090
// // repository already matches the serialized one, so the message is

// git_panel.rs:L1502:C091
// // present immediately on restart instead of only after the commit

// git_panel.rs:L1503:C092
// // buffer finishes loading in `reopen_commit_buffer`. Sourced from the

// git_panel.rs:L1504:C093
// // serialized draft rather than a live buffer snapshot and scoped to the

// git_panel.rs:L1505:C094
// // matching repository, so it neither replays cleared text nor leaks a

// git_panel.rs:L1506:C095
// // draft across repositories. `reopen_commit_buffer` still performs the

// git_panel.rs:L1507:C096
// // one-shot restore into the loaded buffer; applying the same draft

// git_panel.rs:L1508:C097
// // there is idempotent.

// git_panel.rs:L1553:C098
// // Changing the setting is an explicit request, so it wins over

// git_panel.rs:L1554:C099
// // whatever this workspace last persisted.

// git_panel.rs:L1610:C100
// // just to let us render a placeholder editor.

// git_panel.rs:L1611:C101
// // Once the active git repo is set, this buffer will be replaced.

// git_panel.rs:L1807:C102
// /// Branch mode lists files added since the base as created, but once

// git_panel.rs:L1808:C103
// /// committed they have history. Only uncommitted new files don't.

// git_panel.rs:L1932:C104
// /// Every file in the multi-selection, in display order: files marked

// git_panel.rs:L1933:C105
// /// directly plus the descendants of marked directories.

// git_panel.rs:L1969:C106
// /// Returns whether activating the staging function for the current target

// git_panel.rs:L1970:C107
// /// should unstage its affected entries.

// git_panel.rs:L2025:C108
// /// Determines whether file operations should use the currently selected

// git_panel.rs:L2026:C109
// /// entry or the marked entries.

// git_panel.rs:L2040:C110
// /// Checks whether the entry at `index` is explicitly marked.

// git_panel.rs:L2049:C111
// /// Builds the drag payload for the status entry at `index`, reusing the

// git_panel.rs:L2050:C112
// /// project panel's so terminals and panes accept it. A marked row drags

// git_panel.rs:L2051:C113
// /// every marked row. Deleted files have no project entry and are skipped.

// git_panel.rs:L2085:C114
// /// The entries a file operation should act on: the marked set when a

// git_panel.rs:L2086:C115
// /// multi-selection exists, the selected entry otherwise. A single mark on

// git_panel.rs:L2087:C116
// /// another row does not override the selection, matching the project panel.

// git_panel.rs:L2096:C117
// // If using the selected entry and it is a directory, we'll want to

// git_panel.rs:L2097:C118
// // return the directory's descendants instead.

// git_panel.rs:L2107:C119
// // Using `unique_by` allows us to deduplicate entries by `RepoPath`

// git_panel.rs:L2108:C120
// // ensuring that if a file is partially staged, meaning it shows up on

// git_panel.rs:L2109:C121
// // both "Staged" and "Unstaged" sections, we still report it as a single

// git_panel.rs:L2110:C122
// // entry and not two different ones.

// git_panel.rs:L2160:C123
// /// Extends or shrinks the live shift-range: marks become the gesture's

// git_panel.rs:L2161:C124
// /// base set plus everything between the gesture's anchor and `target_ix`.

// git_panel.rs:L2162:C125
// /// `origin_ix` anchors a new gesture when none is active.

// git_panel.rs:L2196:C126
// // Rows know their section even inside collapsed directories, and

// git_panel.rs:L2197:C127
// // branch mode rows have no uncommitted status to derive it from.

// git_panel.rs:L2396:C128
// // Preserve the panel's list context while a context menu is open.

// git_panel.rs:L2397:C129
// // Its focus handle may not appear as a descendant of the panel

// git_panel.rs:L2398:C130
// // until the next frame, so `FocusHandle::contains_focused` would

// git_panel.rs:L2399:C131
// // return `false`.

// git_panel.rs:L2418:C132
// // Clicking into the panel also focuses it, and that shouldn't show the

// git_panel.rs:L2419:C133
// // keyboard focus border.

// git_panel.rs:L2472:C134
// /// Finds the nearest expanded directory at or above the given path.

// git_panel.rs:L2497:C135
// /// Collapses the selected directory or its nearest expanded ancestor.

// git_panel.rs:L2498:C136
// ///

// git_panel.rs:L2499:C137
// /// If a file or collapsed directory is selected, walks up the tree to find,

// git_panel.rs:L2500:C138
// /// collapse, and select the nearest expanded directory.

// git_panel.rs:L2501:C139
// /// For other entry types, selects the previous entry.

// git_panel.rs:L2760:C140
// /// Show diff view at selected entry, only if the diff view is open

// git_panel.rs:L2837:C141
// // Branch mode can list files while there are no uncommitted changes.

// git_panel.rs:L2883:C142
// /// Returns the list of entries that are children of the directory where the

// git_panel.rs:L2884:C143
// /// context menu is deployed, if deployed.

// git_panel.rs:L2988:C144
// // A file diff shows uncommitted changes, so branch rows open the

// git_panel.rs:L2989:C145
// // branch diff instead.

// git_panel.rs:L3150:C146
// /// The files a discard acts on, mirroring `effective_status_entries`.

// git_panel.rs:L3151:C147
// ///

// git_panel.rs:L3152:C148
// /// A partially staged file has a row in both the "Staged" and "Unstaged"

// git_panel.rs:L3153:C149
// /// sections; discarding through its "Unstaged" row keeps the staged half.

// git_panel.rs:L3191:C150
// // A file selected in both sections loses its whole diff.

// git_panel.rs:L3210:C151
// /// Returns the repo path and whether it represents a directory for the

// git_panel.rs:L3211:C152
// /// currently selected entry, provided the entry can be added to an ignore

// git_panel.rs:L3212:C153
// /// file.

// git_panel.rs:L3213:C154
// ///

// git_panel.rs:L3214:C155
// /// A file is eligible when its status reports it as newly created. A

// git_panel.rs:L3215:C156
// /// directory is eligible only when all of its descendants are newly created.

// git_panel.rs:L3429:C157
// // Resolve paths NOW, before entering async context.

// git_panel.rs:L3534:C158
// // Dropping a checkout task cancels it and leaves its pending op

// git_panel.rs:L3535:C159
// // running, so wait for both before reporting the first error.

// git_panel.rs:L3635:C160
// // Files added to the index are not untracked; trashing them would also

// git_panel.rs:L3636:C161
// // discard their staged contents.

// git_panel.rs:L3740:C162
// // Checking for current staged/unstaged file status is a chained operation:

// git_panel.rs:L3741:C163
// // 1. first, we check for any pending operation recorded in repository

// git_panel.rs:L3742:C164
// // 2. if there are no pending ops either running or finished, we then ask the repository

// git_panel.rs:L3743:C165
// //    for the most up-to-date file status read from disk - we do this since `entry` arg to this function `render_entry`

// git_panel.rs:L3744:C166
// //    is likely to be staled, and may lead to weird artifacts in the form of subsecond auto-uncheck/check on

// git_panel.rs:L3745:C167
// //    the checkbox's state (or flickering) which is undesirable.

// git_panel.rs:L3746:C168
// // 3. finally, if there is no info about this `entry` in the repo, we fall back to whatever status is encoded

// git_panel.rs:L3747:C169
// //    in `entry` arg.

// git_panel.rs:L3750:C170
// // In case the last operation in the list of pending operations

// git_panel.rs:L3751:C171
// // failed, we can't assume the stage status for this entry and

// git_panel.rs:L3752:C172
// // need to fallback to the actual state in the repo.

// git_panel.rs:L4032:C173
// // `git::StashAll` is also registered on the workspace, which dispatches it while

// git_panel.rs:L4033:C174
// // `Workspace` is leased, so opening the modal inline would re-enter that update.

// git_panel.rs:L4198:C175
// /// Commits staged changes with the current commit message.

// git_panel.rs:L4199:C176
// /// When `amend_pending` is true, performs an amend commit instead.

// git_panel.rs:L4200:C177
// ///

// git_panel.rs:L4201:C178
// /// Returns `true` if the commit was executed, `false` otherwise.

// git_panel.rs:L4224:C179
// /// Enters the amend state on first invocation, loading the last commit

// git_panel.rs:L4225:C180
// /// message for editing. On second invocation, performs the amend commit

// git_panel.rs:L4226:C181
// /// by delegating to [`Self::commit`]. Returns `true` if a commit was

// git_panel.rs:L4227:C182
// /// executed.

// git_panel.rs:L4381:C183
// // Repository serializes all git operations, so we can just send a commit immediately

// git_panel.rs:L4519:C184
// /// Suggests a commit message based on the changed files and their statuses

// git_panel.rs:L4761:C185
// /// Generates a commit message using an LLM.

// git_panel.rs:L5339:C186
// /// Updates git's configuration, adding the directory of the current

// git_panel.rs:L5340:C187
// /// worktree to the `safe.directory` config, ensuring that, even if the user

// git_panel.rs:L5341:C188
// /// that's running the application is not the owner of `.git/`, it can still

// git_panel.rs:L5342:C189
// /// read the repository's contents.

// git_panel.rs:L5380:C190
// /// Builds the URL for creating a pull request for the current branch using

// git_panel.rs:L5381:C191
// /// the repository's git hosting provider. Used both by the

// git_panel.rs:L5382:C192
// /// `CreatePullRequest` action and the post-push toast.

// git_panel.rs:L5852:C193
// // Leaving a repository with a pending amend: undo it so the amend

// git_panel.rs:L5853:C194
// // state doesn't carry over to the newly active repository. The

// git_panel.rs:L5854:C195
// // commit editor still holds the previous repository's buffer here

// git_panel.rs:L5855:C196
// // (`reopen_commit_buffer` swaps it asynchronously below), so this

// git_panel.rs:L5856:C197
// // restores the pre-amend draft into that repository's buffer.

// git_panel.rs:L5914:C198
// // Set up the buffer before awaiting the commit template as the

// git_panel.rs:L5915:C199
// // request may never resolve (for example, a collab host that

// git_panel.rs:L5916:C200
// // doesn't know about `LoadCommitTemplate`) and must not block the

// git_panel.rs:L5917:C201
// // commit editor from attaching to the shared buffer.

// git_panel.rs:L5941:C202
// // Create subscription such that, any edit on the commit

// git_panel.rs:L5942:C203
// // editor's buffer will be serialized and saved to the database

// git_panel.rs:L5943:C204
// // in order to be able to restore it in case there's a

// git_panel.rs:L5944:C205
// // disconnect.

// git_panel.rs:L5953:C206
// // Check whether there's a pending commit message for this

// git_panel.rs:L5954:C207
// // repository and, if that's the case, update the buffer's

// git_panel.rs:L5955:C208
// // text.

// git_panel.rs:L5976:C209
// // Only apply the template if it's non-empty and the buffer has no

// git_panel.rs:L5977:C210
// // content, so we never override a commit message that was already

// git_panel.rs:L5978:C211
// // in progress.

// git_panel.rs:L6050:C212
// // When the user does not own the `.git` folder, the

// git_panel.rs:L6051:C213
// // `GitStore.spawn_local_git_worker` will fail to create the

// git_panel.rs:L6052:C214
// // receiver for Git jobs, so this access check will be

// git_panel.rs:L6053:C215
// // cancelled.

// git_panel.rs:L6054:C216
// //

// git_panel.rs:L6055:C217
// // We assume `GitAccess::No` on cancellation. I believe this is

// git_panel.rs:L6056:C218
// // imprecise, other failures could also cause cancellation, but

// git_panel.rs:L6057:C219
// // the consequence is just showing the "unsafe repo" UI, which

// git_panel.rs:L6058:C220
// // seems acceptable for this edge case.

// git_panel.rs:L6085:C221
// // Just clear entries if no repository is active.

// git_panel.rs:L6109:C222
// // Hide discarded changes until the next status scan confirms them.

// git_panel.rs:L6254:C223
// // Picks each file's first row in section order, matching which row a

// git_panel.rs:L6255:C224
// // grouping that projects one file into several rows lists first.

// git_panel.rs:L6279:C225
// // Keep Staged/Unstaged headers pinned even when empty (as long as there's

// git_panel.rs:L6280:C226
// // anything to show at all) so the layout stays stable while staging.

// git_panel.rs:L6300:C227
// // This is just to get around the borrow checker

// git_panel.rs:L6301:C228
// // because push_entry mutably borrows self

// git_panel.rs:L6419:C229
// // The rebuild may have reordered rows, invalidating the anchor index.

// git_panel.rs:L6505:C230
// // A conflict that has been marked resolved (fully staged) is locked

// git_panel.rs:L6506:C231
// // against toggling: unstaging would rebuild the index entry from HEAD,

// git_panel.rs:L6507:C232
// // silently discarding the unmerged (base/ours/theirs) stages — a

// git_panel.rs:L6508:C233
// // round-trip git can't actually perform. The explicit git::UnstageFile

// git_panel.rs:L6509:C234
// // action remains as an escape hatch.

// git_panel.rs:L6653:C235
// // Best-effort: gather runtime diagnostics off the main thread.

// git_panel.rs:L6654:C236
// // Any failure inside `gather` is logged and produces an empty

// git_panel.rs:L6655:C237
// // section; this `.await` itself cannot meaningfully fail and

// git_panel.rs:L6656:C238
// // must never prevent us from showing the queue dump.

// git_panel.rs:L6753:C239
// // Prefer the URL built from the git hosting provider,

// git_panel.rs:L6754:C240
// // matching the `CreatePullRequest` action, and only

// git_panel.rs:L6755:C241
// // fall back to the link printed by the remote.

// git_panel.rs:L6766:C242
// // If we were not able to parse a valid URL from the

// git_panel.rs:L6767:C243
// // output of a push command, we'll simply dispatch the

// git_panel.rs:L6768:C244
// // generic `CreatePullRequest` action when the toast

// git_panel.rs:L6769:C245
// // button is pressed.

// git_panel.rs:L6807:C246
// /// Computes tree indentation depths for visible entries in the given range.

// git_panel.rs:L6808:C247
// /// Used by indent guides to render vertical connector lines in tree view.

// git_panel.rs:L6871:C248
// // The branch list has a single section, so grouping doesn't apply.

// git_panel.rs:L7166:C249
// // Filling the panel and being hidden are mutually exclusive states, so

// git_panel.rs:L7167:C250
// // collapsing has to undo the fill rather than leave it dangling.

// git_panel.rs:L8076:C251
// // Kick off the git log fetch so data is ready when the user switches to History.

// git_panel.rs:L8077:C252
// // graph_data() is idempotent — if already loading/loaded, this is a no-op.

// git_panel.rs:L8117:C253
// // No HEAD commit at all (unborn/empty repository).

// git_panel.rs:L8139:C254
// // Keep the focused entry within range as the history grows or clears,

// git_panel.rs:L8140:C255
// // starting from the active commit when nothing is focused yet.

// git_panel.rs:L8597:C256
// // `git init` can't run inside a worktree whose root is a single file.

// git_panel.rs:L8705:C257
// // prevent the list item active state triggering when toggling checkbox

// git_panel.rs:L9019:C258
// // It is possible for the `target_kind` to be `Multiple` but

// git_panel.rs:L9020:C259
// // `file_count` to be 1, for example, in the case where a marked

// git_panel.rs:L9021:C260
// // directory and its only single descendant are marked. In that case,

// git_panel.rs:L9022:C261
// // even though there's two rows marked, there's a single file that is

// git_panel.rs:L9023:C262
// // being affected.

// git_panel.rs:L9024:C263
// // As such, we need to ensure we show the correct label, depending on

// git_panel.rs:L9025:C264
// // the actual `file_count`.

// git_panel.rs:L9168:C265
// // Every action in this menu acts on uncommitted changes, which the

// git_panel.rs:L9169:C266
// // branch list doesn't show.

// git_panel.rs:L9282:C267
// // We don't want a bunch of red labels in the list

// git_panel.rs:L9524:C268
// // why isn't this happening automatically? we are passing MouseButton::Right to `on_mouse_down`?

// git_panel.rs:L9795:C269
// /// Sets the pending amend state, ensuring that the original commit message

// git_panel.rs:L9796:C270
// /// is either saved, when `value` is `true` and there's no pending amend, or

// git_panel.rs:L9797:C271
// /// restored, when `value` is `false` and there's a pending amend.

// git_panel.rs:L9895:C272
// // Only a staged anchor survives the next entries refresh, so there's no

// git_panel.rs:L9896:C273
// // point re-anchoring on the entry we're about to unstage.

// git_panel.rs:L9910:C274
// // Conflicts only change staging via their own explicit controls; a

// git_panel.rs:L9911:C275
// // range sweep must neither mark them resolved nor un-resolve them.

// git_panel.rs:L10073:C276
// // Branch rows are read-only, so actions on the selected rows only

// git_panel.rs:L10074:C277
// // apply to the uncommitted list.

// git_panel.rs:L10425:C278
// // Getting a GitPanel in previews will be difficult.

// git_panel.rs:L10426:C279
// //

// git_panel.rs:L10427:C280
// // For now just take an option here, and we won't bind handlers to buttons in previews.
