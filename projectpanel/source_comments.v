// SPDX-License-Identifier: GPL-3.0-or-later
// Exact comments from the pinned source; see docs/project_panel_upstream.json.
module projectpanel

// project_panel.rs:L104:C001
// /// Maps from leaf project entry ID to the currently selected ancestor.

// project_panel.rs:L105:C002
// /// Relevant only for auto-fold dirs, where a single project panel entry may actually consist of several

// project_panel.rs:L106:C003
// /// project entries (and all non-leaf nodes are guaranteed to be directories).

// project_panel.rs:L109:C004
// /// Directories known to show no rows when expanded, from the same snapshot as

// project_panel.rs:L110:C005
// /// `visible_entries`.

// project_panel.rs:L147:C006
// // An update loop that keeps incrementing/decrementing scroll offset while there is a dragged entry that's

// project_panel.rs:L148:C007
// // hovered over the start/end of a list.

// project_panel.rs:L163:C008
// // We keep track of the mouse down state on entries so we don't flash the UI

// project_panel.rs:L164:C009
// // in case a user clicks to open a file.

// project_panel.rs:L197:C010
// /// Where a context menu should appear when it is deployed.

// project_panel.rs:L200:C011
// /// Slightly offset from the given mouse position, e.g. for a right click.

// project_panel.rs:L202:C012
// /// Next to the row of the entry the menu is deployed for, e.g. when opened from the keyboard.

// project_panel.rs:L211:C013
// /// Which corner of the menu is placed at `position`, determining the direction the menu opens

// project_panel.rs:L212:C014
// /// in. When `None`, the menu is placed like any other anchored element.

// project_panel.rs:L218:C015
// /// Dragging on an entry

// project_panel.rs:L220:C016
// /// The entry currently under the mouse cursor during a drag operation

// project_panel.rs:L222:C017
// /// Highlight this entry along with all of its children

// project_panel.rs:L225:C018
// /// Dragging on background

// project_panel.rs:L233:C019
// /// Whether we are dragging over the delimiter rather than the component itself.

// project_panel.rs:L326:C020
// /// The glyph a row's diagnostic mark decorates, and the shape of that mark.

// project_panel.rs:L327:C021
// ///

// project_panel.rs:L328:C022
// /// A row has one indicator slot, so the mark decorates whichever glyph already fills

// project_panel.rs:L329:C023
// /// it rather than claiming a slot of its own. `Standalone` covers rows that draw no

// project_panel.rs:L330:C024
// /// glyph at all.

// project_panel.rs:L343:C025
// /// Permanently deletes the selected file or directory.

// project_panel.rs:L352:C026
// /// Moves the selected file or directory to the system trash.

// project_panel.rs:L361:C027
// /// Selects the next entry with diagnostics.

// project_panel.rs:L370:C028
// /// Selects the previous entry with diagnostics.

// project_panel.rs:L382:C029
// /// Expands the selected entry in the project tree.

// project_panel.rs:L384:C030
// /// Collapses the selected entry in the project tree.

// project_panel.rs:L386:C031
// /// Collapses the selected entry and its children in the project tree.

// project_panel.rs:L388:C032
// /// Expands the selected entry and its children in the project tree.

// project_panel.rs:L390:C033
// /// Collapses all entries in the project tree.

// project_panel.rs:L392:C034
// /// Expands all entries in the project tree.

// project_panel.rs:L394:C035
// /// Creates a new directory.

// project_panel.rs:L396:C036
// /// Creates a new file.

// project_panel.rs:L398:C037
// /// Copies the selected file or directory.

// project_panel.rs:L400:C038
// /// Duplicates the selected file or directory.

// project_panel.rs:L402:C039
// /// Reveals the selected item in the system file manager.

// project_panel.rs:L404:C040
// /// Removes the selected folder from the project.

// project_panel.rs:L406:C041
// /// Cuts the selected file or directory.

// project_panel.rs:L408:C042
// /// Pastes the previously cut or copied item.

// project_panel.rs:L410:C043
// /// Downloads the selected remote file

// project_panel.rs:L412:C044
// /// Renames the selected file or directory.

// project_panel.rs:L414:C045
// /// Opens the selected file in the editor.

// project_panel.rs:L416:C046
// /// Opens the selected file in a permanent tab.

// project_panel.rs:L418:C047
// /// Opens the selected file in a vertical split.

// project_panel.rs:L420:C048
// /// Opens the selected file in a horizontal split.

// project_panel.rs:L422:C049
// /// Toggles visibility of git-ignored files.

// project_panel.rs:L424:C050
// /// Toggles visibility of hidden files.

// project_panel.rs:L426:C051
// /// Starts a new search in the selected directory.

// project_panel.rs:L428:C052
// /// Unfolds the selected directory.

// project_panel.rs:L430:C053
// /// Folds the selected directory.

// project_panel.rs:L432:C054
// /// Scroll half a page upwards

// project_panel.rs:L434:C055
// /// Scroll half a page downwards

// project_panel.rs:L436:C056
// /// Scroll until the cursor displays at the center

// project_panel.rs:L438:C057
// /// Scroll until the cursor displays at the top

// project_panel.rs:L440:C058
// /// Scroll until the cursor displays at the bottom

// project_panel.rs:L442:C059
// /// Selects the parent directory.

// project_panel.rs:L444:C060
// /// Selects the next entry with git changes.

// project_panel.rs:L446:C061
// /// Selects the previous entry with git changes.

// project_panel.rs:L448:C062
// /// Selects the next directory.

// project_panel.rs:L450:C063
// /// Selects the previous directory.

// project_panel.rs:L452:C064
// /// Opens a diff view to compare two marked files.

// project_panel.rs:L454:C065
// /// Undoes the last file operation.

// project_panel.rs:L456:C066
// /// Redoes the last undone file operation.

// project_panel.rs:L458:C067
// /// Opens a markdown preview for the selected file.

// project_panel.rs:L460:C068
// /// Opens the context menu for the selected entry.

// project_panel.rs:L462:C069
// /// Opens an SVG preview for the selected file.

// project_panel.rs:L478:C070
// /// Note: This returns None for last item in ancestors list

// project_panel.rs:L595:C071
// // Forwards `git::FileHistory` to the file history opener installed by

// project_panel.rs:L596:C072
// // `git_ui` when the project panel is the focused source of selection.

// project_panel.rs:L597:C073
// // Lives here (and not in `git_ui`) so that `git_ui` does not need to

// project_panel.rs:L598:C074
// // depend on `project_panel`, which would create a dependency cycle.

// project_panel.rs:L683:C075
// /// Entry was successfully trashed, returning the `Change` that can be

// project_panel.rs:L684:C076
// /// recorded to the undo stack.

// project_panel.rs:L686:C077
// /// Entry was successfully deleted, or there was nothing to delete.

// project_panel.rs:L688:C078
// /// Deleting or trashing the entry failed at the OS level.

// project_panel.rs:L692:C079
// /// Small wrapper around a pending task returned by either

// project_panel.rs:L693:C080
// /// [`Project::trash_entry`] or [`Project::delete_entry`].

// project_panel.rs:L694:C081
// ///

// project_panel.rs:L695:C082
// /// Since the two operations return different types, this enum lets

// project_panel.rs:L696:C083
// /// [`ProjectPanel::remove`] collect and resolve both uniformly, while carrying

// project_panel.rs:L697:C084
// /// the intention (trash vs delete).

// project_panel.rs:L979:C085
// // See note in worktree.rs where this error originates. Returning Some in this case prevents

// project_panel.rs:L980:C086
// // the error popup from saying "Try Again", which is a red herring in this case

// project_panel.rs:L987:C087
// // Always select and mark the entry, regardless of whether it is opened or not.

// project_panel.rs:L1115:C088
// /// Whether keyboard focus is within the panel, including a deployed context menu.

// project_panel.rs:L1116:C089
// ///

// project_panel.rs:L1117:C090
// /// `contains_focused` answers from the last rendered frame's element tree. On the frame a

// project_panel.rs:L1118:C091
// /// context menu is deployed, its focus node is not part of that tree yet, so the menu has

// project_panel.rs:L1119:C092
// /// to be checked directly against the window's current focus.

// project_panel.rs:L1120:C093
// ///

// project_panel.rs:L1121:C094
// /// TODO: We really really should fix context menu focus to not have to deal with

// project_panel.rs:L1122:C095
// /// this everywhere as this is not a proper fix here but a mere workaround. Yet

// project_panel.rs:L1123:C096
// /// a fix would require some more time and thought to not break other users of this

// project_panel.rs:L1374:C097
// /// Opens the menu downwards from the entry when the entry is in the upper half of the window

// project_panel.rs:L1375:C098
// /// and upwards otherwise, and always towards the center of the window from the side the panel

// project_panel.rs:L1376:C099
// /// is docked on, so that the menu has the most room to grow into.

// project_panel.rs:L1383:C100
// // The menu's anchored corner sits on the diagonally opposite corner of the entry.

// project_panel.rs:L1392:C101
// /// The height of a single row in the entries list, as measured by the list during its last layout.

// project_panel.rs:L1408:C102
// /// Scrolls the entries list the minimal amount needed for the selected entry to be fully

// project_panel.rs:L1409:C103
// /// visible, and returns the bounds of the entry's row in window coordinates.

// project_panel.rs:L1419:C104
// // Sticky entries are drawn over the top rows of the list, so a row underneath them is not

// project_panel.rs:L1420:C105
// // actually visible.

// project_panel.rs:L1945:C106
// // Mark the entry the selection started from too, so that extending a selection

// project_panel.rs:L1946:C107
// // with the keyboard includes it, the same as a shift-click range does.

// project_panel.rs:L1956:C108
// // A vertical selection gesture says nothing about which segment of a folded

// project_panel.rs:L1957:C109
// // directory is meant, so select the whole folded directory.

// project_panel.rs:L2121:C110
// // We skip the collision check for worktree roots as the

// project_panel.rs:L2122:C111
// // lookup resolves paths relative to the root itself,

// project_panel.rs:L2123:C112
// // whereas renaming the root should resolve it against its

// project_panel.rs:L2124:C113
// // parent directory. Otherwise, renaming `bar/` to `foo/`

// project_panel.rs:L2125:C114
// // would report a false collision with `bar/foo/`.

// project_panel.rs:L2159:C115
// // on windows, trailing dots are ignored in paths

// project_panel.rs:L2160:C116
// // this can cause project panel to create a new entry with a trailing dot

// project_panel.rs:L2161:C117
// // while the actual one without the dot gets populated by the file watcher

// project_panel.rs:L2213:C118
// // We skip the collision check for worktree roots as the lookup

// project_panel.rs:L2214:C119
// // resolves paths relative to the root itself, whereas renaming the

// project_panel.rs:L2215:C120
// // root should resolve it against its parent directory. Otherwise,

// project_panel.rs:L2216:C121
// // renaming `bar/` to `foo/` would report a false collision with

// project_panel.rs:L2217:C122
// // `bar/foo/`.

// project_panel.rs:L2229:C123
// // Before renaming, keep track of which directories will need to be

// project_panel.rs:L2230:C124
// // created, so we can remove these when undoing.

// project_panel.rs:L2241:C125
// // Record the directory creations shallowest-first, then the rename,

// project_panel.rs:L2242:C126
// // so undoing reverses them in the right order.

// project_panel.rs:L2279:C127
// // Only recording changes in included files as otherwise

// project_panel.rs:L2280:C128
// // undoing some operations would fail, as

// project_panel.rs:L2281:C129
// // `Worktree::entry_for_path` would return `None` for

// project_panel.rs:L2282:C130
// // excluded paths.

// project_panel.rs:L2283:C131
// // In the future we can look into adding support for recording

// project_panel.rs:L2284:C132
// // changes in excluded paths, but that would mean updating

// project_panel.rs:L2285:C133
// // methods that rely on `EntryId` to now rely on the actual

// project_panel.rs:L2286:C134
// // paths.

// project_panel.rs:L2362:C135
// // If there's no task to be awaited on, it means that the entry, or

// project_panel.rs:L2363:C136
// // worktree, were likely already deleted.

// project_panel.rs:L2605:C137
// // Folders have no extension, so select the whole name. Only

// project_panel.rs:L2606:C138
// // files keep their extension unselected for quick renames.

// project_panel.rs:L2832:C139
// /// Builds the confirmation prompt shared by direct removal and undo/redo.

// project_panel.rs:L2833:C140
// ///

// project_panel.rs:L2834:C141
// /// The `names` slice must contain every path being removed, and this

// project_panel.rs:L2835:C142
// /// function will apply markdown formatting and display truncation. The

// project_panel.rs:L2836:C143
// /// `dirty_buffers` parameter should be the number of those paths that have

// project_panel.rs:L2837:C144
// /// unsaved changes.

// project_panel.rs:L2900:C145
// // TODO(yara|dino): trashing and deleting are conceptually distinct, even

// project_panel.rs:L2901:C146
// // more so with the fact that trashing can now be undone, whereas deleting

// project_panel.rs:L2902:C147
// // cannot.

// project_panel.rs:L2903:C148
// // Worth splitting them, and exploring dropping the trash confirmation now

// project_panel.rs:L2904:C149
// // that trash is undoable.

// project_panel.rs:L3030:C150
// /// Displays a toast notification, informing that the application was not

// project_panel.rs:L3031:C151
// /// able to delete/trash some of the files the user intended to

// project_panel.rs:L3032:C152
// /// delete/trash.

// project_panel.rs:L3102:C153
// // Remove all siblings that are being deleted except the last marked entry

// project_panel.rs:L3143:C154
// // No neighbour sibling found, fall back to parent

// project_panel.rs:L3615:C155
// // If we're pasting into a file, or a directory into itself, go up one level.

// project_panel.rs:L3705:C156
// // Convert the clipboard cut entry to a copy entry after the first paste.

// project_panel.rs:L3801:C157
// // update selection

// project_panel.rs:L3811:C158
// // open entry if not dir, setting is enabled, and only focus if rename is not pending

// project_panel.rs:L3856:C159
// // Collect file entries with their worktree_id, path, and relative path for destination

// project_panel.rs:L3857:C160
// // For directories, we collect all files under them recursively

// project_panel.rs:L3870:C161
// // Single file: use just the filename

// project_panel.rs:L3882:C162
// // Directory: collect all files recursively, preserving relative paths

// project_panel.rs:L3890:C163
// // Use traverse_from_path to iterate all entries under this directory

// project_panel.rs:L3893:C164
// // Stop when we're no longer under the directory

// project_panel.rs:L3899:C165
// // Calculate relative path from the directory root

// project_panel.rs:L3944:C166
// // Show initial toast

// project_panel.rs:L3960:C167
// // Update progress toast

// project_panel.rs:L3979:C168
// // Create parent directories if needed

// project_panel.rs:L3995:C169
// // Show completion toast

// project_panel.rs:L4246:C170
// // entry is a file, use its parent directory

// project_panel.rs:L4250:C171
// // File at root, open search with empty filter

// project_panel.rs:L4422:C172
// // Default to using just the selected item when nothing is marked.

// project_panel.rs:L4427:C173
// // Allow operating on the selected item even when something else is marked,

// project_panel.rs:L4428:C174
// // making it easier to perform one-off actions without clearing a mark.

// project_panel.rs:L4434:C175
// // Return only marked entries since we've already handled special cases where

// project_panel.rs:L4435:C176
// // only selection should take precedence. At this point, marked entries may or

// project_panel.rs:L4436:C177
// // may not include the current selection, which is intentional.

// project_panel.rs:L4446:C178
// /// Finds the currently selected subentry for a given leaf entry id. If a given entry

// project_panel.rs:L4447:C179
// /// has no ancestors, the project entry ID that's passed in is returned as-is.

// project_panel.rs:L4469:C180
// /// Compared to selected_entry, this function resolves to the currently

// project_panel.rs:L4470:C181
// /// selected subentry if dir auto-folding is enabled.

// project_panel.rs:L4748:C182
// // A remote host sends a directory it has not loaded yet as `Dir`,

// project_panel.rs:L4749:C183
// // so only a local one counts.

// project_panel.rs:L4751:C184
// // A missing chevron reads as "empty", so a directory keeps it until

// project_panel.rs:L4752:C185
// // it is loaded.

// project_panel.rs:L4847:C186
// // The first time a worktree's root entry becomes available,

// project_panel.rs:L4848:C187
// // mark that root entry as expanded.

// project_panel.rs:L5327:C188
// // update selection

// project_panel.rs:L5335:C189
// // if only one entry was dragged and it was disambiguated, open the rename editor

// project_panel.rs:L5354:C190
// // For folded selections, track the leaf suffix relative to the resolved

// project_panel.rs:L5355:C191
// // entry so we can refresh it after the move completes.

// project_panel.rs:L5388:C192
// // Capture old paths before moving so we can record undo operations.

// project_panel.rs:L5460:C193
// // Await all move tasks and collect successful results

// project_panel.rs:L5491:C194
// // For folded selections, we need to refresh the leaf paths (with suffixes)

// project_panel.rs:L5492:C195
// // because they may not be indexed yet after the parent directory was moved.

// project_panel.rs:L5493:C196
// // First collect the paths to refresh, then refresh them.

// project_panel.rs:L5997:C197
// // Skip the entry itself

// project_panel.rs:L6023:C198
// // Always highlight directory or parent directory if it's file

// project_panel.rs:L6044:C199
// // In case of single item drag, we do not highlight existing

// project_panel.rs:L6045:C200
// // directory which item belongs too

// project_panel.rs:L6055:C201
// // Do not highlight active entry parent

// project_panel.rs:L6060:C202
// // Do not highlight active entry sibling files

// project_panel.rs:L6067:C203
// // Always highlight directory or parent directory if it's file

// project_panel.rs:L6083:C204
// // Always highlight for multiple entries

// project_panel.rs:L6088:C205
// // Since root will always have empty relative path

// project_panel.rs:L6101:C206
// // If parent is empty, check if different worktree

// project_panel.rs:L6225:C207
// // Highlight if same entry or it's children

// project_panel.rs:L6323:C208
// // Entry responsible for setting drag target is also responsible to

// project_panel.rs:L6324:C209
// // clear it up after drag is out of bounds

// project_panel.rs:L6382:C210
// // Entry responsible for setting drag target is also responsible to

// project_panel.rs:L6383:C211
// // clear it up after drag is out of bounds

// project_panel.rs:L6603:C212
// // move down by 1px so that clicked item

// project_panel.rs:L6604:C213
// // don't count as sticky anymore

// project_panel.rs:L6756:C214
// // The chevron already fills this slot; a spacer would double its width.

// project_panel.rs:L6835:C215
// // Stop propagation to prevent the catch-all context menu for the project

// project_panel.rs:L6836:C216
// // panel from being deployed.

// project_panel.rs:L6838:C217
// // Some context menu actions apply to all marked entries. If the user

// project_panel.rs:L6839:C218
// // right-clicks on an entry that is not marked, they may not realize the

// project_panel.rs:L6840:C219
// // action applies to multiple entries. To avoid inadvertent changes, all

// project_panel.rs:L6841:C220
// // entries are unmarked.

// project_panel.rs:L6861:C221
// // Used px over rem so that it doesn't change with font size

// project_panel.rs:L7157:C222
// // Without a folder icon, the chevron is all that tells a folder from a file.

// project_panel.rs:L7214:C223
// // Only `both` makes a directory two glyphs wide, leaving file icons under the

// project_panel.rs:L7215:C224
// // folder chevrons unless files hold that width open too.

// project_panel.rs:L7332:C225
// // Find the parent entry of the indent guide, this will either be the

// project_panel.rs:L7333:C226
// // expanded folder we have selected, or the parent of the currently

// project_panel.rs:L7334:C227
// // selected file/collapsed directory

// project_panel.rs:L7374:C228
// // Calculate the actual depth of the entry, taking into account that directories can be auto-folded.

// project_panel.rs:L7385:C229
// // Find matches that are either an exact match, partially on screen, or inside the enclosing indent

// project_panel.rs:L7463:C230
// // already checked if non empty above

// project_panel.rs:L7528:C231
// /// A single-file worktree's root entry has an empty path, so its name is the worktree's root name.

// project_panel.rs:L7571:C232
// // Trashing, undo, and redo rely on the `TrashProjectEntry` and

// project_panel.rs:L7572:C233
// // `RestoreProjectEntry` messages, which older collab hosts can't

// project_panel.rs:L7573:C234
// // decode, with the operation silently never completing. As such, we

// project_panel.rs:L7574:C235
// // keep all three disabled for collab guests. Trashing is already

// project_panel.rs:L7575:C236
// // disabled in collab today, so existing users will not lose any

// project_panel.rs:L7576:C237
// // functionality and the plan is to eventually remove this check, once a

// project_panel.rs:L7577:C238
// // considerable portion of collab hosts had the chance to upgrade to a

// project_panel.rs:L7578:C239
// // version that understands these messages.

// project_panel.rs:L7597:C240
// // Refresh cursor only when an actual drag happens,

// project_panel.rs:L7598:C241
// // because modifiers are not updated when the cursor is not moved.

// project_panel.rs:L7616:C242
// // How far along in the project panel is our cursor? (0. is the top of a list, 1. is the bottom)

// project_panel.rs:L7619:C243
// // We want the scrolling to be a bit faster when the cursor is closer to the edge of a list.

// project_panel.rs:L7620:C244
// // These pixels offsets were picked arbitrarily.

// project_panel.rs:L7984:C245
// // `block_mouse_except_scroll` prevents the dock's own

// project_panel.rs:L7985:C246
// // focus-follows-mouse hover handler from seeing this area,

// project_panel.rs:L7986:C247
// // so handle it here directly.

// project_panel.rs:L8100:C248
// // When deploying the context menu anywhere below the last project entry,

// project_panel.rs:L8101:C249
// // act as if the user clicked the root of the last worktree.
