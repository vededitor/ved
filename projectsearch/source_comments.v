// SPDX-License-Identifier: GPL-3.0-or-later
// Exact source comments from the rank-21 production scope.
// Adapted V comments also accompany the executable logic.
module projectsearch

// project_search.rs:L68:C001
// /// Searches in a new project search tab.

// project_search.rs:L70:C002
// /// Toggles focus between the search bar and the search results.

// project_search.rs:L72:C003
// /// Toggles the search filters panel.

// project_search.rs:L74:C004
// /// Toggles collapse/expand state of all search result excerpts.

// project_search.rs:L76:C005
// /// Open a text picker showing the current result in a modal.

// project_search.rs:L161:C006
// // Only handle search_in_new if there is a search present

// project_search.rs:L214:C007
// // Both on present and dismissed search, we need to unconditionally handle those actions to focus from the editor.

// project_search.rs:L291:C008
// /// Tracks how the current results were produced, so the view knows whether to preserve the

// project_search.rs:L292:C009
// /// user's scroll/selection (mid-typing) or take focus and jump to the first match (confirmed).

// project_search.rs:L297:C010
// /// A search-on-type run whose results the user has not confirmed yet.

// project_search.rs:L299:C011
// /// A manual search, or an on-type search the user confirmed with Enter.

// project_search.rs:L626:C012
// // At the point this is called the multibuffer has already been filled with

// project_search.rs:L627:C013
// // plundered results from the text finder

// project_search.rs:L651:C014
// /// Drain a search result stream into the project search's multibuffer.

// project_search.rs:L652:C015
// ///

// project_search.rs:L653:C016
// /// When the model is set to reuse excerpts, the previous matches are kept grouped by path and

// project_search.rs:L654:C017
// /// edited in place as the (PathKey-sorted) results stream in: unchanged files keep their excerpts

// project_search.rs:L655:C018
// /// and highlights, replaced files are updated, and files that stopped matching are pruned. The

// project_search.rs:L656:C019
// /// model's `match_ranges` is refreshed per chunk from that grouping, so highlights track the

// project_search.rs:L657:C020
// /// results as they arrive instead of blinking in only once the stream finishes.

// project_search.rs:L667:C021
// // Note: is cancel safe

// project_search.rs:L738:C022
// // `new_ranges.next().await` likely never gets hit while still pending so `async_task`

// project_search.rs:L739:C023
// // will not reschedule, starving other front end tasks, insert a yield point for that here

// project_search.rs:L763:C024
// // We do not want to end the task before all the results taken

// project_search.rs:L764:C025
// // from the mpsc rx are in

// project_search.rs:L771:C026
// // reset

// project_search.rs:L1412:C027
// // search query has changed, restart search and bail

// project_search.rs:L1517:C028
// // Read in settings if available

// project_search.rs:L1542:C029
// // Align the query text with the single-line include/exclude inputs.

// project_search.rs:L1550:C030
// // Subscribe to query_editor in order to reraise editor events for workspace item activation purposes

// project_search.rs:L1630:C031
// // Reraise editor events for workspace item activation purposes

// project_search.rs:L1645:C032
// // Subscribe to include_files_editor in order to reraise editor events for workspace item activation purposes

// project_search.rs:L1660:C033
// // Subscribe to excluded_files_editor in order to reraise editor events for workspace item activation purposes

// project_search.rs:L1698:C034
// // Check if Worktrees have all been previously indexed

// project_search.rs:L1748:C035
// /// Re-activate the most recently activated search in this pane or the most recent if it has been closed.

// project_search.rs:L1749:C036
// /// If no search exists in the workspace, create a new one.

// project_search.rs:L1814:C037
// // Add another search tab to the workspace.

// project_search.rs:L2034:C038
// /// The signature captures search inputs, not project content; returning to a previously

// project_search.rs:L2035:C039
// /// searched query shows the old results until the user confirms with Enter, which always

// project_search.rs:L2036:C040
// /// forces a refresh.

// project_search.rs:L2126:C041
// // Do not bail early in this function, as we want to fill out `self.panels_with_errors`.

// project_search.rs:L2179:C042
// // If the project contains multiple visible worktrees, we match the

// project_search.rs:L2180:C043
// // include/exclude patterns against full paths to allow them to be

// project_search.rs:L2181:C044
// // disambiguated. For single worktree projects we use worktree relative

// project_search.rs:L2182:C045
// // paths for convenience.

// project_search.rs:L2237:C046
// /// The include/exclude path matchers currently configured on this view,

// project_search.rs:L2238:C047
// /// honoring `filters_enabled`. Read-only (unlike `build_search_query` it does

// project_search.rs:L2239:C048
// /// not record parse errors in `panels_with_errors`); invalid globs fall back

// project_search.rs:L2240:C049
// /// to a default (match-all) matcher. Shared with the text finder, which is

// project_search.rs:L2241:C050
// /// backed by the same view.

// project_search.rs:L2318:C051
// /// Apply some state (from the textfinder) to the project search UI

// project_search.rs:L2334:C052
// // Force `entity_changed` to treat this as a new search so the

// project_search.rs:L2335:C053
// // first match gets selected and scrolled into view. The text

// project_search.rs:L2336:C054
// // finder ran its searches via `project.search` directly, so the

// project_search.rs:L2337:C055
// // entity's `search_id` was never advanced.

// project_search.rs:L2429:C056
// // While typing, do not advance `search_id` either: the old results are still on screen,

// project_search.rs:L2430:C057
// // so a premature bump would make the eventual confirmed swap look like a stale search

// project_search.rs:L2431:C058
// // and skip selecting/scrolling to the first match.

// project_search.rs:L2622:C059
// /// Content of a search bar: already query syntax, with escaping already

// project_search.rs:L2623:C060
// /// applied if it was seeded in regex mode, so it must never be re-escaped.

// project_search.rs:L2624:C061
// /// It's carried over verbatim even if the source search's mode differs.

// project_search.rs:L2626:C062
// /// Raw text from a selection or the word under the cursor, so it gets

// project_search.rs:L2627:C063
// /// escaped when entering a regex query.
