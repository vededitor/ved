// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

// Original production comments, in source order. The source map records each
// exact Rust location; ownership notes beside the V code explain adaptations.

// Rust source line 1
//! The text_finder is a minimal modal interface to the project_search. It is

// Rust source line 2
//! targeted towards search for exploration. It can also be used as a filter

// Rust source line 3
//! step to the project_search.

// Rust source line 4
//!

// Rust source line 5
//! Basic interaction:

// Rust source line 6
//!

// Rust source line 7
//! ```txt

// Rust source line 8
//! Open text finder --- Open file ---> File tab

// Rust source line 9
//!

// Rust source line 10
//!                     (text_finder action)

// Rust source line 11
//! Open text finder --- ToProjectSearch ---> Project search tab

// Rust source line 12
//!

// Rust source line 13
//! Can also have a little loop where the user uses the ProjectSearch filters etc

// Rust source line 14
//! to refine the search:

// Rust source line 15
//!

// Rust source line 16
//!                     (project search tab)

// Rust source line 17
//!                  (removes tab, opens modal)

// Rust source line 18
//! Project search tab --- ToTextFinder ---> Text finder modal

// Rust source line 19
//!                             ^                  |

// Rust source line 20
//!                             |             ToProjectSearch (adds tab,

// Rust source line 21
//!                             |                  |          closes modal)

// Rust source line 22
//!                             |                  V

// Rust source line 23
//!                             . --------  Project search tab

// Rust source line 24
//! ```

// Rust source line 64
/// Flat list of every match, in result order. This is the canonical list

// Rust source line 65
/// handed off to the project search; [`Self::entries`] is a grouped view

// Rust source line 66
/// derived from it for rendering.

// Rust source line 68
/// Display rows derived from [`Self::matches`]: a non-selectable header per

// Rust source line 69
/// file, its matches, and separators between groups. Rebuilt via

// Rust source line 70
/// [`Delegate::rebuild_entries`] whenever `matches` changes. `selected_index`

// Rust source line 71
/// indexes into this list.

// Rust source line 79
/// Kept around for switching to project search

// Rust source line 82
/// When `is_ready` there is not a search in progress

// Rust source line 85
/// Largest line number across [`Self::matches`], used to size the line-number

// Rust source line 86
/// column so every row's number right-aligns to the widest one. Recomputed in

// Rust source line 87
/// [`Delegate::rebuild_entries`].

// Rust source line 95
/// Wrapper with Eq is path + range equality

// Rust source line 168
/// Stream the matches already sitting in the project search's multibuffer into

// Rust source line 169
/// the picker, a chunk at a time. Inverse of [`matches_to_multibuffer`].

// Rust source line 181
// user cancelled or changed the query

// Rust source line 217
// Critical or the search transformation will hold the background thread for too long

// Rust source line 229
/// If this is in disconnected state set it to None and return the search results

// Rust source line 243
/// If a search is currently streaming into the picker, take its task so it

// Rust source line 244
/// can be awaited to recover the underlying result stream.

// Rust source line 363
/// Rebuilds the grouped [`Self::entries`] display list from the flat

// Rust source line 364
/// [`Self::matches`]. Matches arrive grouped per file (one search result

// Rust source line 365
/// per buffer), so consecutive matches share a path; we emit one header per

// Rust source line 366
/// group and a separator before every group after the first.

// Rust source line 367
///

// Rust source line 368
/// Selection is preserved across rebuilds: if a match was selected it stays

// Rust source line 369
/// selected at its new row, otherwise we snap to the first selectable row.

// Rust source line 537
/// Opens the selected match in a new split in `direction`, then dismisses.

// Rust source line 538
/// With a multi-selection, every selected match opens as a tab in a

// Rust source line 539
/// single new split.

// Rust source line 644
/// Convert the picker's list of matches into multibuffer. Inverse of

// Rust source line 645
/// [`plunder_multibuffer`].

// Rust source line 669
// Every await point is a place where the user could type a search

// Rust source line 670
// query in which case we gotta abort. Store the search id so we

// Rust source line 671
// can check if that happened.

// Rust source line 714
// Adding items to the multibuffer can take time. Be sure to not hold

// Rust source line 715
// the foreground hostage.

// Rust source line 870
// The picker runs `update_matches("")` once on open. When the text

// Rust source line 871
// finder was opened from an existing project search, the query editor is

// Rust source line 872
// empty but we have already plundered that search's matches. Preserve

// Rust source line 873
// them on that first call, otherwise the modal would show up empty.

// Rust source line 889
// Remember the exact query we are running so that a later switch to the

// Rust source line 890
// project search hands over a query consistent with the results.

// Rust source line 918
// We must own the search task so we can take out the search

// Rust source line 919
// result stream in case we are transforming into project

// Rust source line 920
// search. The picker relies on the task returned

// Rust source line 921
// `PickerDelegate::update_matches` to detect when we are done

// Rust source line 922
// updating. So we have a placeholder task that completes when

// Rust source line 923
// this signal is send.

// Rust source line 935
// Clicks (set_selected_index called immediately before confirm) require double-click.

// Rust source line 936
// Enter key proceeds immediately.

// Rust source line 985
// Headers and separators cannot participate in multi-selection.

// Rust source line 1247
// Project search enforces its ranges cap per file,

// Rust source line 1248
// so one minified line slips through uncapped; cap it here.

// Rust source line 1296
// Rebuild the grouped view and resnap the selection onto a

// Rust source line 1297
// selectable row (the header/separator rows are not selectable).

// Rust source line 1308
// Note the difference with the cancel flag. We need the results to be

// Rust source line 1309
// processed before taking out the search result stream. The cancel flag

// Rust source line 1310
// just needs to stop the search.

// Rust source line 1318
// An empty stream never enters the loop above, leaving the previous results

// Rust source line 1319
// visible. Clear them unless this search was cancelled.

// Rust source line 1334
/// Byte range around the match to render: a bounded slice of the matched line so rendering never scales with line length.

// Rust source line 1357
/// Renders the matched source line with syntax highlighting, overlaying the

// Rust source line 1358
/// search match with a highlighted background and bold weight.

// Rust source line 1379
// Render a bounded window around the match, not the whole line,

// Rust source line 1380
// so a minified single-line file stays cheap.

// Rust source line 1392
// Trim leading indentation only when the window starts at the line start;

// Rust source line 1393
// a mid-line window already begins on content.

// Rust source line 1403
// Syntax highlights for the visible (trimmed) portion of the line, with

// Rust source line 1404
// ranges relative to the start of the rendered text.

// Rust source line 1425
// The search match range, clamped to the visible area and made relative to

// Rust source line 1426
// the start of the rendered text.

// Rust source line 1455
// Reuse the include/exclude filters configured on the shared project

// Rust source line 1456
// search view so the text finder respects them too.

// Rust source line 1460
// If the project contains multiple visible worktrees, we match the

// Rust source line 1461
// include/exclude patterns against full paths to allow them to be

// Rust source line 1462
// disambiguated. For single worktree projects we use worktree relative

// Rust source line 1463
// paths for convenience.

// Rust source line 1478
/// Create things from MB
