// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comment ledger.
module filefinder

// file_finder.rs:L58:C001
// /// Selects the previous item in the file finder.

// file_finder.rs:L60:C002
// /// Opens the selected file in the editor without dismissing the file finder,

// file_finder.rs:L61:C003
// /// so additional files can be opened in sequence.

// file_finder.rs:L167:C004
// /// The query to pre-fill the finder with from the user's latest selection,

// file_finder.rs:L168:C005
// /// when `prefill_query_from_selection` is enabled. The focused pane's item

// file_finder.rs:L169:C006
// /// (e.g. a terminal in a dock) is consulted before the active center pane's

// file_finder.rs:L170:C007
// /// item, so the selection next to the focus wins.

// file_finder.rs:L368:C008
// /// Flattens a selection into a single-line file query, capped to a sane length,

// file_finder.rs:L369:C009
// /// since the selection seeds a file-name lookup.

// file_finder.rs:L427:C010
// /// Use a custom ordering for file finder: the regular one

// file_finder.rs:L428:C011
// /// defines max element with the highest score and the latest alphanumerical path (in case of a tie on other params), e.g:

// file_finder.rs:L429:C012
// /// `[{score: 0.5, path = "c/d" }, { score: 0.5, path = "/a/b" }]`

// file_finder.rs:L430:C013
// ///

// file_finder.rs:L431:C014
// /// In the file finder, we would prefer to have the max element with the highest score and the earliest alphanumerical path, e.g:

// file_finder.rs:L432:C015
// /// `[{ score: 0.5, path = "/a/b" }, {score: 0.5, path = "c/d" }]`

// file_finder.rs:L433:C016
// /// as the files are shown in the project panel lists.

// file_finder.rs:L548:C017
// /// Wrapper with Eq comparing the worktree-qualified path of file matches

// file_finder.rs:L607:C018
// // Slow case: linear search by path. Should not happen actually,

// file_finder.rs:L608:C019
// // since we call `position` only if matches set changed, but the query has not changed.

// file_finder.rs:L609:C020
// // And History entries do not have panel_match if query is empty, so there's no

// file_finder.rs:L610:C021
// // reason for the matches set to change.

// file_finder.rs:L620:C022
// // `reverse()` since if cmp_matches(a, b) == Ordering::Greater, then a is better than b.

// file_finder.rs:L621:C023
// // And we want the better entries go first.

// file_finder.rs:L639:C024
// // assuming that if there's no query, then there's no search matches.

// file_finder.rs:L670:C025
// // since we take history matches instead of new search matches

// file_finder.rs:L671:C026
// // and history matches has not changed(since the query has not changed and we do not extend old matches otherwise),

// file_finder.rs:L672:C027
// // old matches can't contain paths present in history_matches as well.

// file_finder.rs:L678:C028
// // At this point we have an unsorted set of new history matches, an unsorted set of new search matches

// file_finder.rs:L679:C029
// // and a sorted set of old search matches.

// file_finder.rs:L680:C030
// // It is possible that the new search matches' paths contain some of the old search matches' paths.

// file_finder.rs:L681:C031
// // History matches' paths are unique, since store in a HashMap by path.

// file_finder.rs:L682:C032
// // We build a sorted Vec<Match>, eliminating duplicate search matches.

// file_finder.rs:L683:C033
// // Search matches with the same paths should have equal `ProjectPanelOrdMatch`, so we should

// file_finder.rs:L684:C034
// // not have any duplicates after building the final list.

// file_finder.rs:L698:C035
// /// If a < b, then a is a worse match, aligning with the `ProjectPanelOrdMatch` ordering.

// file_finder.rs:L712:C036
// // Handle CreateNew variant - always put it at the end

// file_finder.rs:L720:C037
// // bubble currently opened files to the top

// file_finder.rs:L740:C038
// // For file-vs-file matches, use the existing detailed comparison.

// file_finder.rs:L747:C039
// // When at least one side is a channel, compare by raw score.

// file_finder.rs:L777:C040
// // Only match history items names, otherwise their paths may match too many queries,

// file_finder.rs:L778:C041
// // producing false positives. E.g. `foo` would match both `something/foo/bar.rs` and

// file_finder.rs:L779:C042
// // `something/foo/foo.rs` and if the former is a history item, it would be shown first

// file_finder.rs:L780:C043
// // always, despite the latter being a better match.

// file_finder.rs:L818:C044
// // filter matches where at least one matched position is in filename portion, to prevent directory matches, nucleo scores them higher as history items are matched against their full path

// file_finder.rs:L836:C045
// // For single-file worktrees, fuzzy_nucleo moves the worktree root name

// file_finder.rs:L837:C046
// // into path_match.path (root_is_file handling), so the stored key of ""

// file_finder.rs:L838:C047
// // won't match. Fall back to an empty-path lookup for those entries.

// file_finder.rs:L846:C048
// // Key with path_match.path so the deduplication check in push_new_matches

// file_finder.rs:L847:C049
// // (which also uses path_match.path) correctly suppresses the search duplicate.

// file_finder.rs:L1403:C050
// // The line/column suffix doesn't affect which files match, but it

// file_finder.rs:L1404:C051
// // does change the user's intent ("go inside this file" vs. "pick a

// file_finder.rs:L1405:C052
// // file"). Drop the preserved selection when it appears or changes

// file_finder.rs:L1406:C053
// // so the new intent can be honored by `calculate_selected_index`.

// file_finder.rs:L1430:C054
// // Add channel matches

// file_finder.rs:L1690:C055
// // If the computed budget is zero, we certainly won't be able to achieve it,

// file_finder.rs:L1691:C056
// // so no point trying to elide the path.

// file_finder.rs:L1870:C057
// /// Skips first match (that is displayed topmost) if it's currently opened.

// file_finder.rs:L1871:C058
// ///

// file_finder.rs:L1872:C059
// /// When the query carries a row (e.g. `foo.rs:42`), the user is asking to

// file_finder.rs:L1873:C060
// /// navigate inside a specific file, so we never skip past the active match

// file_finder.rs:L1874:C061
// /// even if the setting is enabled.

// file_finder.rs:L1909:C062
// /// Shared file-opening logic for both `confirm` and `confirm_without_dismiss`.

// file_finder.rs:L1910:C063
// ///

// file_finder.rs:L1911:C064
// /// When `dismiss_after_open` is true this behaves like a normal confirm: the file is focused

// file_finder.rs:L1912:C065
// /// and the finder is dismissed.  When false the finder stays open so the user can continue

// file_finder.rs:L1913:C066
// /// opening more files.

// file_finder.rs:L1928:C067
// /// `allow_preview` is forced off for batch opens so every file gets its

// file_finder.rs:L1929:C068
// /// own tab instead of consecutive opens reusing one preview tab.

// file_finder.rs:L1943:C069
// // Channel matches always dismiss the finder.

// file_finder.rs:L1952:C070
// // Focus the new item only when dismissing — this avoids stealing focus from the modal.

// file_finder.rs:L1953:C071
// // Always activate (make the tab current) so every opened file is visually reflected.

// file_finder.rs:L2056:C072
// /// Opens every multi-selected file as a tab in a single new split, then

// file_finder.rs:L2057:C073
// /// dismisses the finder.

// file_finder.rs:L2103:C074
// // Deferred because this runs from a `FileFinder` action handler, so

// file_finder.rs:L2104:C075
// // the entity is already being updated.

// file_finder.rs:L2139:C076
// // Clicking includes ignored files unless they're already included, in

// file_finder.rs:L2140:C077
// // which case it excludes them again (see `handle_toggle_ignored`).

// file_finder.rs:L2222:C078
// // if there was no query before, and we already have some (history) matches

// file_finder.rs:L2223:C079
// // there's no need to update anything, since nothing has changed.

// file_finder.rs:L2224:C080
// // We also want to populate matches set from history entries on the first update.

// file_finder.rs:L2310:C081
// // Only check for relative paths if no absolute paths were

// file_finder.rs:L2311:C082
// // found.

// file_finder.rs:L2356:C083
// // `new` rejects channels and the `create-new` placeholder.
