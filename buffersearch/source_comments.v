// SPDX-License-Identifier: GPL-3.0-or-later
// All exact comments in the pinned rank-44 production scope.
// Adapted V explanations also accompany the executable logic.
module buffersearch

// buffer_search.rs:L204:C001
// // No matches found

// buffer_search.rs:L593:C002
// // no need to read pasteboard since focus came from toolbar

// buffer_search.rs:L750:C003
// // register deploy buffer search for both search bar states, since we want to focus into the search bar

// buffer_search.rs:L751:C004
// // when the deploy action is triggered in the buffer.

// buffer_search.rs:L983:C005
// // Only update configuration options when search bar is dismissed,

// buffer_search.rs:L984:C006
// // so we don't miss updates even after calling show twice

// buffer_search.rs:L990:C007
// // This isn't a normal setting; it's only applicable to vim search.

// buffer_search.rs:L1028:C008
// // We provide an expand/collapse button if we are in a multibuffer

// buffer_search.rs:L1029:C009
// // and not doing a project search.

// buffer_search.rs:L1042:C010
// // The query editor is an editor itself and would otherwise swallow this

// buffer_search.rs:L1043:C011
// // action without any visible effect, so relay it to the searched editor

// buffer_search.rs:L1044:C012
// // while keeping the focus in the search bar.

// buffer_search.rs:L1054:C013
// // A split diff editor picks which side to toggle and keeps both sides

// buffer_search.rs:L1055:C014
// // in sync, while its `act_as_type(Editor)` only exposes the RHS

// buffer_search.rs:L1056:C015
// // editor, so relay to the split editor itself when it is split.

// buffer_search.rs:L1369:C016
// // If 'wrapscan' is disabled, searches do not wrap around the end of the file.

// buffer_search.rs:L1568:C017
// // Value doesn't matter, we only construct empty matchers with it

// buffer_search.rs:L1893:C018
// /// Updates the searchable item's search options to match the

// buffer_search.rs:L1894:C019
// /// search bar's current settings. This ensures that

// buffer_search.rs:L1895:C020
// /// editor's `select_next`/ `select_previous` operations respect the buffer

// buffer_search.rs:L1896:C021
// /// search bar's search options.

// buffer_search.rs:L1897:C022
// ///

// buffer_search.rs:L1898:C023
// /// Clears them when the search bar is dismissed so that

// buffer_search.rs:L1899:C024
// /// only the editor's settings are respected.
