// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments, verbatim.
module workspacepane

// Complete indexed ledger for crates/workspace/src/pane.rs.
// Adapted explanations also accompany the V implementations.

// pane.rs:L58:C001
// /// A selected entry in e.g. project panel.

// pane.rs:L65:C002
// /// A group of selected entries from project panel.

// pane.rs:L85:C003
// /// write all files (even if unchanged)

// pane.rs:L86:C004
// /// prompt before overwriting on-disk changes

// pane.rs:L88:C005
// /// same as Save, but always formats regardless of the format_on_save setting

// pane.rs:L90:C006
// /// same as Save, but without auto formatting

// pane.rs:L92:C007
// /// write any files that have local changes

// pane.rs:L93:C008
// /// prompt before overwriting on-disk changes

// pane.rs:L95:C009
// /// always prompt for a new path

// pane.rs:L97:C010
// /// prompt "you have unsaved changes" before writing

// pane.rs:L99:C011
// /// write all dirty files, don't prompt on conflict

// pane.rs:L101:C012
// /// skip all save-related behavior

// pane.rs:L105:C013
// /// Activates a specific item in the pane by its index.

// pane.rs:L110:C014
// /// Closes the currently active item in the pane.

// pane.rs:L121:C015
// /// Closes all inactive items in the pane.

// pane.rs:L133:C016
// /// Closes all multibuffers in the pane.

// pane.rs:L144:C017
// /// Closes all items in the pane.

// pane.rs:L155:C018
// /// Closes all items that have no unsaved changes.

// pane.rs:L164:C019
// /// Closes all items to the right of the current item.

// pane.rs:L173:C020
// /// Closes all items to the left of the current item.

// pane.rs:L182:C021
// /// Reveals the current item in the project panel.

// pane.rs:L191:C022
// /// Opens the search interface with the specified configuration.

// pane.rs:L217:C023
// /// Clone the current pane.

// pane.rs:L220:C024
// /// Create an empty new pane.

// pane.rs:L222:C025
// /// Move the item into a new pane. This will map to nop if only one pane exists.

// pane.rs:L249:C026
// /// Activates the previous item in the pane.

// pane.rs:L254:C027
// /// Whether to wrap from the first item to the last item.

// pane.rs:L265:C028
// /// Activates the next item in the pane.

// pane.rs:L270:C029
// /// Whether to wrap from the last item to the first item.

// pane.rs:L284:C030
// /// Activates the last item in the pane.

// pane.rs:L286:C031
// /// Switches to the alternate file.

// pane.rs:L288:C032
// /// Navigates back in history.

// pane.rs:L290:C033
// /// Navigates forward in history.

// pane.rs:L292:C034
// /// Navigates back in the tag stack.

// pane.rs:L294:C035
// /// Navigates forward in the tag stack.

// pane.rs:L296:C036
// /// Joins this pane into the next pane.

// pane.rs:L298:C037
// /// Joins all panes into one.

// pane.rs:L300:C038
// /// Reopens the most recently closed item.

// pane.rs:L302:C039
// /// Splits the pane to the left, moving the current item.

// pane.rs:L304:C040
// /// Splits the pane upward, moving the current item.

// pane.rs:L306:C041
// /// Splits the pane to the right, moving the current item.

// pane.rs:L308:C042
// /// Splits the pane downward, moving the current item.

// pane.rs:L310:C043
// /// Swaps the current item with the one to the left.

// pane.rs:L312:C044
// /// Swaps the current item with the one to the right.

// pane.rs:L314:C045
// /// Toggles preview mode for the current tab.

// pane.rs:L316:C046
// /// Toggles pin status for the current tab.

// pane.rs:L318:C047
// /// Unpins all tabs in the pane.

// pane.rs:L395:C048
// /// A container for 0 to many items that are open in the workspace.

// pane.rs:L396:C049
// /// Treats all items uniformly via the [`ItemHandle`] trait, whether it's an editor, search results multibuffer, terminal or something else,

// pane.rs:L397:C050
// /// responsible for managing item tabs, focus and zoom states and drag and drop features.

// pane.rs:L398:C051
// /// Can be split, see `PaneGroup` for more details.

// pane.rs:L437:C052
// /// This is set to true if a user scroll has occurred more recently than a system scroll

// pane.rs:L438:C053
// /// We want to suppress certain system scrolls when the user has intentionally scrolled

// pane.rs:L440:C054
// /// Is None if navigation buttons are permanently turned off (and should not react to setting changes).

// pane.rs:L441:C055
// /// Otherwise, when `display_nav_history_buttons` is Some, it determines whether nav buttons should be displayed.

// pane.rs:L452:C056
// /// If a certain project item wants to get recreated with specific data, it can persist its data before the recreation here.

// pane.rs:L509:C057
// /// Row position for Neovim-style deduplication. When set, entries with the

// pane.rs:L510:C058
// /// same item and row are considered duplicates and deduplicated.

// pane.rs:L659:C059
// // We not only check whether our focus handle contains focus, but also

// pane.rs:L660:C060
// // whether the active item might have focus, because we might have just activated an item

// pane.rs:L661:C061
// // that hasn't rendered yet.

// pane.rs:L662:C062
// // Before the next render, we might transfer focus

// pane.rs:L663:C063
// // to the item, and `focus_handle.contains_focus` returns false because the `active_item`

// pane.rs:L664:C064
// // is not hooked up to us in the dispatch tree.

// pane.rs:L688:C065
// // Schedule a redraw next frame, so that the focus changes below take effect

// pane.rs:L693:C066
// // Pane was focused directly. We need to either focus a view inside the active item,

// pane.rs:L694:C067
// // or focus the active item itself

// pane.rs:L1001:C068
// /// Promotes the item with the given ID to not be a preview item.

// pane.rs:L1002:C069
// /// This does nothing if it wasn't already a preview item.

// pane.rs:L1010:C070
// /// Marks the item with the given ID as the preview item.

// pane.rs:L1011:C071
// /// This will be ignored if the global setting `preview_tabs` is disabled.

// pane.rs:L1012:C072
// ///

// pane.rs:L1013:C073
// /// The old preview item (if there was one) is closed and its index is returned.

// pane.rs:L1025:C074
// /// Marks the item with the given ID as the preview item.

// pane.rs:L1026:C075
// /// This will be ignored if the global setting `preview_tabs` is disabled.

// pane.rs:L1027:C076
// ///

// pane.rs:L1028:C077
// /// This is a low-level method. Prefer `unpreview_item_if_preview()` or `set_new_preview_item()`.

// pane.rs:L1036:C078
// /// Should only be used when deserializing a pane.

// pane.rs:L1134:C079
// // If the item is being opened as preview and we have an existing preview tab,

// pane.rs:L1135:C080
// // open the new item in the position of the existing preview tab.

// pane.rs:L1143:C081
// // A special case that won't ever get a `project_entry_id` but has to be deduplicated nonetheless.

// pane.rs:L1250:C082
// // If no destination index is specified, add or move the item after the

// pane.rs:L1251:C083
// // active item (or at the start of tab bar, if the active item is pinned)

// pane.rs:L1263:C084
// // Does the item already exist?

// pane.rs:L1285:C085
// // If the item already exists, move it to the desired destination and activate it

// pane.rs:L1290:C086
// // If the caller didn't specify a destination and the added item is already

// pane.rs:L1291:C087
// // the active one, don't move it

// pane.rs:L1335:C088
// // only new adds or replaced items should be treated as "added". treating existing items as "added" would cause listeners

// pane.rs:L1336:C089
// // like markdown auto preview to treat a pane move as a new item / fresh open.

// pane.rs:L1603:C090
// // Close the window when there's no active items to close, if configured

// pane.rs:L1614:C091
// // Activate any non-pinned tab in same pane

// pane.rs:L1625:C092
// // Activate any non-pinned tab in different pane

// pane.rs:L1833:C093
// // The active item in this case is the settings.json file, which should be protected from being closed

// pane.rs:L1858:C094
// // Close least recently used items to reach target count.

// pane.rs:L1859:C095
// // The target count is allowed to be exceeded, as we protect pinned

// pane.rs:L1860:C096
// // items, dirty items, and sometimes, the active item.

// pane.rs:L1885:C097
// // The sort and reverse is necessary since we remove items

// pane.rs:L1886:C098
// // using their index position, hence removing from the end

// pane.rs:L1887:C099
// // of the list first to avoid changing indexes.

// pane.rs:L1895:C100
// // Usually when you close an item that has unsaved changes, we prompt you to

// pane.rs:L1896:C101
// // save it. That said, if you still have the buffer open in a different pane

// pane.rs:L1897:C102
// // we can close this one without fear of losing data.

// pane.rs:L1956:C103
// // Find the items to close.

// pane.rs:L1968:C104
// // Put the currently active item at the end, because if the currently active item is not closed last

// pane.rs:L1969:C105
// // closing the currently active item will cause the focus to switch to another item

// pane.rs:L1970:C106
// // This will cause Zed to expand the content of the currently active item

// pane.rs:L1971:C107
// //

// pane.rs:L1972:C108
// // Beyond that sort in order of project path, with untitled files and multibuffers coming last.

// pane.rs:L2061:C109
// // Remove the item from the pane.

// pane.rs:L2151:C110
// // We didn't have a valid activation history entry, so fallback

// pane.rs:L2152:C111
// // to activating the item to the left

// pane.rs:L2288:C112
// // when saving a single buffer, we ignore whether or not it's dirty.

// pane.rs:L2414:C113
// // Don't save this file - reload from disk to discard changes

// pane.rs:L2430:C114
// // Cancel

// pane.rs:L2569:C115
// // MovePane with only one pane present behaves like a SplitEmpty in the opposite direction

// pane.rs:L2575:C116
// // ensure that we focus the moved pane

// pane.rs:L2576:C117
// // in this case we know that the window is the same as the active_item

// pane.rs:L2945:C118
// // Dispatch action directly through the focus handle to avoid

// pane.rs:L2946:C119
// // relay_action's intermediate focus step which can interfere

// pane.rs:L2947:C120
// // with inline editors.

// pane.rs:L3175:C121
// // We make this optional, instead of using disabled as to not overwhelm the context menu unnecessarily

// pane.rs:L3469:C122
// // Add custom item-specific actions

// pane.rs:L3635:C123
// // We need to check both because offset returns delta values even when the scroll handle is not scrollable

// pane.rs:L3637:C124
// // Avoid flickering when max_offset is very small (< 2px).

// pane.rs:L3638:C125
// // The border adds 1-2px which can push max_offset back to 0, creating a loop.

// pane.rs:L3722:C126
// // HACK: This empty child is currently necessary to force the drop target to appear

// pane.rs:L3723:C127
// // despite us setting a min width above.

// pane.rs:L3768:C128
// // HACK: This empty child is currently necessary to force the drop target to appear

// pane.rs:L3769:C129
// // despite us setting a min width above.

// pane.rs:L3985:C130
// // If the tab ended up at or after pinned_tab_count, it's not pinned

// pane.rs:L3986:C131
// // so we pin it now

// pane.rs:L3991:C132
// // Move item to pinned area if needed

// pane.rs:L3996:C133
// // Update active_item_index to follow the moved item

// pane.rs:L4002:C134
// // Item moved left past the active item

// pane.rs:L4007:C135
// // Item moved right past the active item

// pane.rs:L4166:C136
// // `fs` is the host's file system even for remote projects, so probe the paths as they were dropped, before translating them to the remote's path style.

// pane.rs:L4331:C137
// // Ideally we would return a vec of elements here to pass directly to the [TabBar]'s

// pane.rs:L4332:C138
// // `end_slot`, but due to needing a view here that isn't possible.

// pane.rs:L4334:C139
// // Instead we need to replicate the spacing from the [TabBar]'s `end_slot` here.

// pane.rs:L4433:C140
// // WSL remotes accept dropped host files too, since their paths can be translated with `wslpath`; see `Pane::handle_external_paths_drop`.

// pane.rs:L4584:C141
// // When no entry is found, which is the case when

// pane.rs:L4585:C142
// // working with an unsaved buffer, or the worktree

// pane.rs:L4586:C143
// // is not visible, for example, a file that doesn't

// pane.rs:L4587:C144
// // belong to an open project, we can't reveal the

// pane.rs:L4588:C145
// // entry but we still want to activate the project

// pane.rs:L4589:C146
// // panel.

// pane.rs:L4606:C147
// // main content

// pane.rs:L4658:C148
// // drag target
