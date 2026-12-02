// SPDX-License-Identifier: GPL-3.0-or-later
// Original project.rs comments retained with source coordinates.
module projectcore

// project.rs:L211:C001
// /// Semantics-aware entity that is relevant to one or more [`Worktree`] with the files.

// project.rs:L212:C002
// /// `Project` is responsible for tasks, LSP and collab queries, synchronizing worktree states accordingly.

// project.rs:L213:C003
// /// Maps [`Worktree`] entries with its own logic using [`ProjectEntryId`] and [`ProjectPath`] structs.

// project.rs:L214:C004
// ///

// project.rs:L215:C005
// /// Can be either local (for the project opened on the same host) or remote.(for collab projects, browsed by multiple remote users).

// project.rs:L231:C006
// // todo lw explain the client_state x remote_client matrix, its super confusing

// project.rs:L263:C007
// // Set when we receive the State message

// project.rs:L299:C008
// /// Message ordered with respect to buffer operations

// project.rs:L316:C009
// /// Single-player mode.

// project.rs:L318:C010
// /// Multi-player mode but still a local project.

// project.rs:L320:C011
// /// Multi-player mode but working on a remote project.

// project.rs:L330:C012
// /// A link to display in a toast notification, useful to point to documentation.

// project.rs:L344:C013
// // [`lsp::notification::DidOpenTextDocument`] was sent to this server using the buffer data.

// project.rs:L345:C014
// // Zed's buffer-related data is updated accordingly.

// project.rs:L361:C015
// /// Optional link to display as a button in the toast.

// project.rs:L441:C016
// /// The remote server's `~/.agents/skills` changed.

// project.rs:L506:C017
// // LSP

// project.rs:L541:C018
// /// The user's intent behind a given completion confirmation.

// project.rs:L544:C019
// /// The user intends to 'commit' this result, if possible.

// project.rs:L545:C020
// /// Completion confirmations should run side effects.

// project.rs:L546:C021
// ///

// project.rs:L547:C022
// /// For LSP completions, will respect the setting `completions.lsp_insert_mode`.

// project.rs:L549:C023
// /// Similar to [Self::Complete], but behaves like `lsp_insert_mode` is set to `insert`.

// project.rs:L551:C024
// /// Similar to [Self::Complete], but behaves like `lsp_insert_mode` is set to `replace`.

// project.rs:L553:C025
// /// The user intends to continue 'composing' this completion.

// project.rs:L554:C026
// /// Completion confirmations should not run side effects and

// project.rs:L555:C027
// /// let the user continue composing their action.

// project.rs:L569:C028
// /// Describes a visual group for a completion item in the menu.

// project.rs:L570:C029
// /// When the group changes between consecutive completions, the menu inserts a divider.

// project.rs:L571:C030
// /// If a label is provided, a non-selectable header row is also rendered.

// project.rs:L574:C031
// /// Identity of this group, used to detect transitions between consecutive items.

// project.rs:L576:C032
// /// When set, a non-selectable header with this text is rendered below the divider.

// project.rs:L580:C033
// /// Similar to `CoreCompletion`, but with extra metadata attached.

// project.rs:L583:C034
// /// The range of text that will be replaced by this completion.

// project.rs:L585:C035
// /// The new text that will be inserted.

// project.rs:L587:C036
// /// A label for this completion that is shown in the menu.

// project.rs:L589:C037
// /// The documentation for this completion.

// project.rs:L591:C038
// /// Completion data source which it was constructed from.

// project.rs:L593:C039
// /// A path to an icon for this completion that is shown in the menu.

// project.rs:L595:C040
// /// An optional color to tint this completion's icon with in the menu.

// project.rs:L596:C041
// /// When `None`, the menu's default muted color is used.

// project.rs:L598:C042
// /// Text starting here and ending at the cursor will be used as the query for filtering this completion.

// project.rs:L599:C043
// ///

// project.rs:L600:C044
// /// If None, the start of the surrounding word is used.

// project.rs:L602:C045
// /// Key used for de-duplicating snippets. If None, always considered unique.

// project.rs:L604:C046
// /// Whether to adjust indentation (the default) or not.

// project.rs:L606:C047
// /// An optional callback to invoke when this completion is confirmed.

// project.rs:L607:C048
// /// Returns whether new completions should be retriggered after the current one.

// project.rs:L608:C049
// /// If `true` is returned, the editor will show a new completion menu after this completion is confirmed.

// project.rs:L609:C050
// /// if no confirmation is provided or `false` is returned, the completion will be committed.

// project.rs:L611:C051
// /// An optional group for this completion. When the group changes between consecutive

// project.rs:L612:C052
// /// items, the completion menu inserts a divider. If the group also carries a label,

// project.rs:L613:C053
// /// a non-selectable header row is rendered below the divider.

// project.rs:L620:C054
// /// The alternate `insert` range, if provided by the LSP server.

// project.rs:L622:C055
// /// The id of the language server that produced this completion.

// project.rs:L624:C056
// /// The raw completion provided by the language server.

// project.rs:L626:C057
// /// A set of defaults for this completion item.

// project.rs:L628:C058
// /// Whether this completion has been resolved, to ensure it happens once per completion.

// project.rs:L632:C059
// /// The sort text for this completion.

// project.rs:L748:C060
// /// Response from a source of completions.

// project.rs:L752:C061
// /// When false, indicates that the list is complete and does not need to be re-queried if it

// project.rs:L753:C062
// /// can be filtered instead.

// project.rs:L768:C063
// /// Response from language server completion request.

// project.rs:L772:C064
// /// When false, indicates that the list is complete and does not need to be re-queried if it

// project.rs:L773:C065
// /// can be filtered instead.

// project.rs:L777:C066
// /// A generic completion that can come from different sources.

// project.rs:L785:C067
// /// A code action provided by a language server.

// project.rs:L788:C068
// /// The id of the language server that produced this code action.

// project.rs:L790:C069
// /// The range of the buffer where this code action is applicable.

// project.rs:L792:C070
// /// The raw code action provided by the language server.

// project.rs:L793:C071
// /// Can be either an action or a command.

// project.rs:L795:C072
// /// Whether the action needs to be resolved using the language server.

// project.rs:L799:C073
// /// An action sent back by a language server.

// project.rs:L802:C074
// /// An action with the full data, may have a command or may not.

// project.rs:L803:C075
// /// May require resolving.

// project.rs:L805:C076
// /// A command data to run as an action.

// project.rs:L807:C077
// /// A code lens data to run as an action.

// project.rs:L1175:C078
// // A local lister browses this machine's file system, even for a remote project.

// project.rs:L1190:C079
// /// An LSP diagnostics associated with a certain language server.

// project.rs:L1196:C080
// /// The id of the language server that produced diagnostics.

// project.rs:L1198:C081
// /// URI of the resource,

// project.rs:L1200:C082
// /// The ID provided by the dynamic registration that produced diagnostics.

// project.rs:L1202:C083
// /// The diagnostics produced by this language server.

// project.rs:L1210:C084
// /// An ID the current pulled batch for this file.

// project.rs:L1211:C085
// /// If given, can be used to query workspace diagnostics partially.

// project.rs:L1220:C086
// /// Whether to disable all AI features in Zed.

// project.rs:L1221:C087
// ///

// project.rs:L1222:C088
// /// Default: false

// project.rs:L1237:C089
// /// Returns whether AI is disabled for the given file.

// project.rs:L1238:C090
// ///

// project.rs:L1239:C091
// /// This checks the project-level settings for the file's worktree,

// project.rs:L1240:C092
// /// allowing `disable_ai` to be configured per-project in `.zed/settings.json`.

// project.rs:L1735:C093
// // remote server -> local machine handlers

// project.rs:L1903:C094
// // In this remote case we pass None for the environment

// project.rs:L2236:C095
// /// Transitions a local test project into the `Collab` client state so that

// project.rs:L2237:C096
// /// `is_via_collab()` returns `true`. Use only in tests.

// project.rs:L2318:C097
// /// Returns a future that resolves when all visible worktrees have completed

// project.rs:L2319:C098
// /// their initial scan.

// project.rs:L2438:C099
// /// Reveals the given path in the system file manager.

// project.rs:L2439:C100
// ///

// project.rs:L2440:C101
// /// On Windows with a WSL remote connection, this converts the POSIX path

// project.rs:L2441:C102
// /// to a Windows UNC path before revealing.

// project.rs:L2511:C103
// /// Collect all worktrees, including ones that don't appear in the project panel

// project.rs:L2520:C104
// /// Collect all user-visible worktrees, the ones that appear in the project panel.

// project.rs:L2605:C105
// /// Checks if the entry is the root of a worktree.

// project.rs:L2656:C106
// // Don't exclude the worktree root itself, only actual subdirectories

// project.rs:L2658:C107
// // Gitignored subtrees aren't scanned, so their contents don't

// project.rs:L2659:C108
// // meaningfully belong to this project (e.g. nested checkouts

// project.rs:L2660:C109
// // in an ignored directory). Treat such paths as not contained

// project.rs:L2661:C110
// // so opening them behaves like opening an unrelated path.

// project.rs:L2726:C111
// /// Renames the project entry with given `entry_id`.

// project.rs:L2727:C112
// ///

// project.rs:L2728:C113
// /// `new_path` is a relative path to worktree root.

// project.rs:L2729:C114
// /// If root entry is renamed then its new root name is used instead.

// project.rs:L3164:C115
// /// Whether this project is a remote server (not counting collab).

// project.rs:L3175:C116
// /// Whether this project is from collab (not counting remote servers).

// project.rs:L3184:C117
// /// `!self.is_local()`

// project.rs:L3207:C118
// /// Whether this project is served by a WSL distribution.

// project.rs:L3314:C119
// // For SSH remote projects, use REMOTE_SERVER_PROJECT_ID instead of remote_id()

// project.rs:L3315:C120
// // because SSH projects have client_state: Local but still need to communicate with remote server

// project.rs:L3323:C121
// // Register BEFORE sending request to avoid race condition

// project.rs:L3356:C122
// // The file_id is set from the State message, we just confirm the request succeeded

// project.rs:L3414:C123
// /// Opens the staged (HEAD-vs-index) diff for the given buffer, along with

// project.rs:L3415:C124
// /// the index text buffer that is the diff's main buffer.

// project.rs:L3443:C125
// /// Stages the worktree changes covered by `worktree_ranges` (in the worktree

// project.rs:L3444:C126
// /// buffer's coordinates), acting on the given unstaged diff. Used by both the

// project.rs:L3445:C127
// /// unstaged-changes view and the uncommitted (gutter) controls.

// project.rs:L3461:C128
// /// Unstages the worktree changes covered by `worktree_ranges` (in the worktree

// project.rs:L3462:C129
// /// buffer's coordinates), acting on the given uncommitted diff. Used by the

// project.rs:L3463:C130
// /// uncommitted (gutter) controls.

// project.rs:L3479:C131
// /// Unstages the staged changes covered by `index_ranges` (in the index

// project.rs:L3480:C132
// /// buffer's coordinates), acting on the given staged diff. Used by the

// project.rs:L3481:C133
// /// staged-changes view.

// project.rs:L3595:C134
// // Check if metadata already exists (e.g., for remote images)

// project.rs:L4089:C135
// // Listen to the GitStore instead.

// project.rs:L4176:C136
// // TODO: handle image events from remote

// project.rs:L4740:C137
// // The frame's source has already been resolved to a buffer. Its reported path

// project.rs:L4741:C138
// // may differ from the local path, for example when debugging a relocated build.

// project.rs:L5025:C139
// /// Move a worktree to a new position in the worktree order.

// project.rs:L5026:C140
// ///

// project.rs:L5027:C141
// /// The worktree will moved to the opposite side of the destination worktree.

// project.rs:L5028:C142
// ///

// project.rs:L5029:C143
// /// # Example

// project.rs:L5030:C144
// ///

// project.rs:L5031:C145
// /// Given the worktree order `[11, 22, 33]` and a call to move worktree `22` to `33`,

// project.rs:L5032:C146
// /// worktree_order will be updated to produce the indexes `[11, 33, 22]`.

// project.rs:L5033:C147
// ///

// project.rs:L5034:C148
// /// Given the worktree order `[11, 22, 33]` and a call to move worktree `22` to `11`,

// project.rs:L5035:C149
// /// worktree_order will be updated to produce the indexes `[22, 11, 33]`.

// project.rs:L5036:C150
// ///

// project.rs:L5037:C151
// /// # Errors

// project.rs:L5038:C152
// ///

// project.rs:L5039:C153
// /// An error will be returned if the worktree or destination worktree are not found.

// project.rs:L5051:C154
// /// Attempts to convert the input path to a WSL path if this is a wsl remote project and the input path is a host windows path.

// project.rs:L5103:C155
// /// Returns the resolved version of `path`, that was found in `buffer`, if it exists.

// project.rs:L5281:C156
// /// Like [`Self::resolve_abs_path`], but reports errors. Returns `None` for collab guests,

// project.rs:L5282:C157
// /// who can't check the host.

// project.rs:L5435:C158
// /// Returns a task that resolves when the given worktree's `Entity` is

// project.rs:L5436:C159
// /// fully dropped (all strong references released), not merely when

// project.rs:L5437:C160
// /// `remove_worktree` is called. `remove_worktree` drops the store's

// project.rs:L5438:C161
// /// reference and emits `WorktreeRemoved`, but other code may still

// project.rs:L5439:C162
// /// hold a strong handle — the worktree isn't safe to delete from

// project.rs:L5440:C163
// /// disk until every handle is gone.

// project.rs:L5441:C164
// ///

// project.rs:L5442:C165
// /// We use `observe_release` on the specific entity rather than

// project.rs:L5443:C166
// /// listening for `WorktreeReleased` events because it's simpler at

// project.rs:L5444:C167
// /// the call site (one awaitable task, no subscription / channel /

// project.rs:L5445:C168
// /// ID filtering).

// project.rs:L5515:C169
// /// Returns a summary of the diagnostics for the provided project path only.

// project.rs:L5556:C170
// /// Attempts to find a `ProjectPath` corresponding to the given path. If the path

// project.rs:L5557:C171
// /// is a *full path*, meaning it starts with the root name of a worktree, we'll locate

// project.rs:L5558:C172
// /// it in that worktree. Otherwise, we'll attempt to find it as a relative path in

// project.rs:L5559:C173
// /// the first visible worktree that has an entry for that relative path.

// project.rs:L5560:C174
// ///

// project.rs:L5561:C175
// /// We use this to resolve edit steps, when there's a chance an LLM may omit the workree

// project.rs:L5562:C176
// /// root name from paths.

// project.rs:L5563:C177
// ///

// project.rs:L5564:C178
// /// # Arguments

// project.rs:L5565:C179
// ///

// project.rs:L5566:C180
// /// * `path` - An absolute path, or a full path that starts with a worktree root name, or a

// project.rs:L5567:C181
// ///   relative path within a visible worktree.

// project.rs:L5568:C182
// /// * `cx` - A reference to the `AppContext`.

// project.rs:L5569:C183
// ///

// project.rs:L5570:C184
// /// # Returns

// project.rs:L5571:C185
// ///

// project.rs:L5572:C186
// /// Returns `Some(ProjectPath)` if a matching worktree is found, otherwise `None`.

// project.rs:L5592:C187
// // First pass: for each worktree, try two interpretations of the path and

// project.rs:L5593:C188
// // return whichever finds an existing entry first:

// project.rs:L5594:C189
// //   (a) Strip the worktree root name as a prefix.

// project.rs:L5595:C190
// //   (b) Treat the path as a literal worktree-relative path.

// project.rs:L5617:C191
// // Second pass: strip the worktree root name prefix without requiring the

// project.rs:L5618:C192
// // entry to exist, to allow resolving paths that don't exist yet.

// project.rs:L5635:C193
// /// If there's only one visible worktree, returns the given worktree-relative path with no prefix.

// project.rs:L5636:C194
// ///

// project.rs:L5637:C195
// /// Otherwise, returns the full path for the project path (obtained by prefixing the worktree-relative path with the name of the worktree).

// project.rs:L5695:C196
// // RPC message handlers

// project.rs:L5818:C197
// // Don't handle messages that were sent before the response to us joining the project

// project.rs:L5872:C198
// // The remote connection type, OS, version, and architecture are all

// project.rs:L5873:C199
// // already known from connection setup, so they don't need to be sent

// project.rs:L5874:C200
// // with each event.

// project.rs:L5930:C201
// // We drop `this` to avoid holding a reference in this future for too

// project.rs:L5931:C202
// // long.

// project.rs:L5932:C203
// // If we keep the reference, we might not drop the `Project` early

// project.rs:L5933:C204
// // enough when closing a window and it will only get releases on the

// project.rs:L5934:C205
// // next `flush_effects()` call.

// project.rs:L6006:C206
// // Collab sends UpdateWorktree protos as messages

// project.rs:L6094:C207
// // Goes from host to client.

// project.rs:L6104:C208
// // Goes from client to host.

// project.rs:L6220:C209
// // Goes from client to host.

// project.rs:L6407:C210
// // Extract worktree_id and path from the File field

// project.rs:L6437:C211
// // No chunks will arrive for an empty file; write it now.

// project.rs:L6471:C212
// // Extract data while holding the lock, then release it before await

// project.rs:L6501:C213
// // MutexGuard is dropped here

// project.rs:L6503:C214
// // Perform the async write outside the lock

// project.rs:L6522:C215
// // Remove the completed entry

// project.rs:L6606:C216
// // Any incomplete buffers have open requests waiting. Request that the host sends

// project.rs:L6607:C217
// // creates these buffers for us again to unblock any waiting futures.

// project.rs:L6627:C218
// /// Iterator of all open buffers that have unsaved changes

// project.rs:L6876:C219
// /// Identifies a project group by a set of paths the workspaces in this group

// project.rs:L6877:C220
// /// have.

// project.rs:L6878:C221
// ///

// project.rs:L6879:C222
// /// Paths are mapped to their main worktree path first so we can group

// project.rs:L6880:C223
// /// workspaces by main repos.

// project.rs:L6883:C224
// /// The paths of the main worktrees for this project group.

// project.rs:L6889:C225
// /// Creates a new `ProjectGroupKey` with the given path list.

// project.rs:L6890:C226
// ///

// project.rs:L6891:C227
// /// The path list should point to the git main worktree paths for a project.

// project.rs:L6926:C228
// // Strip a `.git` extension for display (bare clones like `foo.git`

// project.rs:L6927:C229
// // should display as `foo`, matching the titlebar).

// project.rs:L6977:C230
// /// Only consider directories.

// project.rs:L6979:C231
// /// Only consider files.

// project.rs:L6981:C232
// /// Consider directories and files.

// project.rs:L7156:C233
// /// ResolvedPath is a path that has been resolved to either a ProjectPath

// project.rs:L7157:C234
// /// or an AbsPath and that *exists*.

// project.rs:L7234:C235
// // `lsp::CompletionListItemDefaults` has no `kind` field

// project.rs:L7251:C236
// /// A key that can be used to sort completions when displaying

// project.rs:L7252:C237
// /// them to the user.

// project.rs:L7268:C238
// /// Whether this completion is a snippet.

// project.rs:L7277:C239
// /// Whether this completion is a snippet or snippet-style LSP completion.

// project.rs:L7280:C240
// // `lsp::CompletionListItemDefaults` has `insert_text_format` field

// project.rs:L7287:C241
// /// Returns the corresponding color for this completion.

// project.rs:L7288:C242
// ///

// project.rs:L7289:C243
// /// Will return `None` if this completion's kind is not [`CompletionItemKind::COLOR`].

// project.rs:L7291:C244
// // `lsp::CompletionListItemDefaults` has no `kind` field
