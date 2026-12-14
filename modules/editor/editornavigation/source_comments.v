// SPDX-License-Identifier: GPL-3.0-or-later
// Source comments from crates/editor/src/navigation.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb.
module editornavigation

// Source line 633.
// Keep the destination paragraph near the top of the viewport so the

// Source line 634.
// whole paragraph below the caret stays visible after a jump.

// Source line 664.
// Keep the destination paragraph near the top of the viewport so the

// Source line 665.
// whole paragraph below the caret stays visible after a jump.

// Source line 1009.
// Like `go_to_singleton_buffer_point`, but does not push a navigation

// Source line 1010.
// history entry. Useful when the caller already recorded one (e.g. when

// Source line 1011.
// a file was just opened and we only need to move the cursor).

// Source line 1235.
// totally normal - the cursor may be on something which is not

// Source line 1236.
// a symbol (e.g. a keyword)

// Source line 1254.
// There is an O(n) implementation, but given this list will be

// Source line 1255.
// small (usually <100 items), the extra O(log(n)) factor isn't

// Source line 1256.
// worth the (surprisingly large amount of) extra complexity.

// Source line 1271.
// This indicates something has gone wrong, because we already

// Source line 1272.
// handle the "no references" case above

// Source line 1288.
// TODO(cameron): is this needed?

// Source line 1289.
// the thinking is to avoid "jumping to the current location" (avoid

// Source line 1290.
// polluting "jumplist" in vim terms)

// Source line 1313.
// Runs the LSP go-to query for `kind` (definition / declaration / type /

// Source line 1314.
// implementation) against the symbol under the cursor and returns the raw

// Source line 1315.
// target [`Location`]s. The go-to counterpart to

// Source line 1316.
// [`Self::find_all_references_locations`]; used by the LSP location pickers.

// Source line 1334.
// Drop a result that points back at the cursor, matching

// Source line 1335.
// `go_to_definition_of_kind` (otherwise the picker lists the symbol

// Source line 1336.
// you invoked it on).

// Source line 1347.
// Runs an LSP "find all references" query for the symbol under the cursor

// Source line 1348.
// and returns the raw [`Location`]s. Unlike [`Self::find_all_references`],

// Source line 1349.
// this does not group the results or open any UI

// Source line 1364.
// Keep every reference, including the one under the cursor, to match the

// Source line 1365.
// default `find_all_references` multibuffer (`always_open_multibuffer`).

// Source line 1432.
// if special-casing the single-match case, remove ranges

// Source line 1433.
// that intersect current selection

// Source line 1495.
// When selecting a definition in a different buffer, disable the nav history

// Source line 1496.
// to avoid creating a history entry at the previous cursor location.

// Source line 1718.
// Separate out url and file links, we can only handle one of them at most or an arbitrary number of locations

// Source line 1763.
// Merge overlapping or contained ranges. After sorting by

// Source line 1764.
// (start, Reverse(end)), we can merge in a single pass:

// Source line 1765.
// if the next range starts before the current one ends,

// Source line 1766.
// extend the current range's end if needed.

// Source line 1834.
// We create our own nav history instead of using

// Source line 1835.
// `target_editor.nav_history` because `nav_history`

// Source line 1836.
// seems to be populated asynchronously when an item

// Source line 1837.
// is added to a pane

// Source line 1855.
// If there is one url or file, open it directly

// Source line 1871.
// TODO(andrew): respect preview tab settings

// Source line 1872.
// `enable_keep_preview_on_code_navigation` and

// Source line 1873.
// `enable_preview_file_from_code_navigation`

// Source line 1982.
// We create our own nav history instead of using

// Source line 1983.
// `target_editor.nav_history` because `nav_history`

// Source line 1984.
// seems to be populated asynchronously when an item

// Source line 1985.
// is added to a pane

// Source line 1989.
// When selecting a definition in a different buffer, disable the nav history

// Source line 1990.
// to avoid creating a history entry at the previous cursor location.

// Source line 2078.
// We don't care about multi-buffer symbols

// Source line 2112.
// Find the closest outline item by distance between outline text and cursor location

// Source line 2125.
// To pick the next outline to jump to, we should jump in the direction of the offset, and

// Source line 2126.
// we should not already be within the outline's source range. We then pick the closest outline

// Source line 2127.
// item.

// Source line 2177.
// Opens `location` and jumps to it through the same path as

// Source line 2178.
// go-to-definition, so selection, autoscroll, and jumplist tagging all

// Source line 2179.
// match. `split` opens it in the adjacent pane. Called on the editor the

// Source line 2180.
// jump originates from.

// Source line 2196.
// Opens a multibuffer with the given project locations in it.

// Source line 2215.
// a key to find existing multibuffer editors with the same set of locations

// Source line 2216.
// to prevent us from opening more and more multibuffer tabs for searches and the like

// Source line 2523.
// Get all document highlights (both read and write)

// Source line 2544.
// Sort highlights by position

// Source line 2549.
// Find the first highlight after the current position

// Source line 2555.
// Find the last highlight before the current position
