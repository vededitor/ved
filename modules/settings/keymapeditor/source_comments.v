// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Indexed production comments; adapted ownership explanations accompany executable V logic.
module keymapeditor

// keymap_editor.rs:L63:C001
// /// Edits the selected key binding.

// keymap_editor.rs:L65:C002
// /// Creates a new key binding for the selected action.

// keymap_editor.rs:L67:C003
// /// Creates a new key binding from scratch, prompting for the action.

// keymap_editor.rs:L69:C004
// /// Deletes the selected key binding.

// keymap_editor.rs:L71:C005
// /// Copies the action name to clipboard.

// keymap_editor.rs:L73:C006
// /// Copies the context predicate to clipboard.

// keymap_editor.rs:L75:C007
// /// Toggles Conflict Filtering

// keymap_editor.rs:L77:C008
// /// Toggles whether NoAction bindings are shown

// keymap_editor.rs:L79:C009
// /// Toggle Keystroke search

// keymap_editor.rs:L81:C010
// /// Toggles exact matching for keystroke search

// keymap_editor.rs:L83:C011
// /// Shows matching keystrokes for the currently selected binding

// keymap_editor.rs:L182:C012
// // don't panic if no global defined. This usually happens in tests

// keymap_editor.rs:L186:C013
// /* triggers observers in KeymapEditors */

// keymap_editor.rs:L443:C014
// // corresponds 1 to 1 with keybindings

// keymap_editor.rs:L456:C015
// /// In order for the JSON LSP to run in the actions arguments editor, we

// keymap_editor.rs:L457:C016
// /// require a backing file In order to avoid issues (primarily log spam)

// keymap_editor.rs:L458:C017
// /// with drop order between the buffer, file, worktree, etc, we create a

// keymap_editor.rs:L459:C018
// /// temporary directory for these backing files in the keymap editor struct

// keymap_editor.rs:L460:C019
// /// instead of here. This has the added benefit of only having to create a

// keymap_editor.rs:L461:C020
// /// worktree and directory once, although the perf improvement is negligible.

// keymap_editor.rs:L467:C021
// /// When deleting, we want to maintain the same scroll position

// keymap_editor.rs:L469:C022
// /// When editing or creating, because the new keybinding could be in a different position in the sort order

// keymap_editor.rs:L470:C023
// /// we store metadata about the new binding (either the modified version or newly created one)

// keymap_editor.rs:L471:C024
// /// and upon reload, we search for this binding in the list of keybindings, and if we find the one that matches

// keymap_editor.rs:L472:C025
// /// this metadata, we set the selected index to it and scroll to it,

// keymap_editor.rs:L473:C026
// /// and if we don't find it, we scroll to 0 and don't set a selected index

// keymap_editor.rs:L477:C027
// /// The scrollbar position to fallback to if we don't find the keybinding during a refresh

// keymap_editor.rs:L478:C028
// /// this can happen if there's a filter applied to the search and the keybinding modification

// keymap_editor.rs:L479:C029
// /// filters the binding from the search results

// keymap_editor.rs:L495:C030
// /// Helper function to check if two keystroke sequences match exactly

// keymap_editor.rs:L514:C031
// // Releasing a modifier records it as a key. Partial search must still find shortcuts

// keymap_editor.rs:L515:C032
// // using that modifier, just as it does while the modifier is held.

// keymap_editor.rs:L974:C033
// // calls cx.notify

// keymap_editor.rs:L979:C034
// // should remove scroll from process_query

// keymap_editor.rs:L983:C035
// // set selected index and scroll

// keymap_editor.rs:L2066:C036
// // Make sure this min-width value aligns with the spacer

// keymap_editor.rs:L2067:C037
// // div in the keystroke search input

// keymap_editor.rs:L2136:C038
// // Spacer div to align with the search input

// keymap_editor.rs:L2380:C039
// // This ensures that the menu is not dismissed in cases where scroll events

// keymap_editor.rs:L2381:C040
// // with a delta of zero are emitted

// keymap_editor.rs:L2437:C041
// // Add un-highlighted text before the current highlight

// keymap_editor.rs:L2447:C042
// // add the highlighted range

// keymap_editor.rs:L2452:C043
// // Add any remaining un-highlighted text

// keymap_editor.rs:L2926:C044
// // .action("Undo", f) todo: wire the undo functionality

// keymap_editor.rs:L3048:C045
// // Don't count the binding we're currently editing

// keymap_editor.rs:L3067:C046
// // Dismiss the modal

// keymap_editor.rs:L3070:C047
// // Update the keymap editor to show matching keystrokes

// keymap_editor.rs:L3290:C048
// /// See documentation in `KeymapEditor` for why a temp dir is needed.

// keymap_editor.rs:L3291:C049
// /// This field exists because the keymap editor temp dir creation may fail,

// keymap_editor.rs:L3292:C050
// /// and rather than implement a complicated retry mechanism, we simply

// keymap_editor.rs:L3293:C051
// /// fallback to trying to create a temporary directory in this editor on

// keymap_editor.rs:L3294:C052
// /// demand. Of note is that the TempDir struct will remove the directory

// keymap_editor.rs:L3295:C053
// /// when dropped.

// keymap_editor.rs:L3390:C054
// // .context("Failed to load JSON language for editing keybinding action arguments input")

// keymap_editor.rs:L3418:C055
// // TODO: default value from schema?

// keymap_editor.rs:L3852:C056
// // Handle double negation: !(!a) == a

// keymap_editor.rs:L3936:C057
// // For each operand in a, find a matching operand in b
