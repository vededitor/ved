// SPDX-License-Identifier: GPL-3.0-or-later
module languageoutline

// Original production comments retained with their source locations.

// Rust source line 7
/// An outline of all the symbols contained in a buffer.

// Rust source line 11
/// Candidates contain the full path of each item, used for matching.

// Rust source line 13
/// leaf_offsets stores the byte offset within that full path where the

// Rust source line 14
/// item's own text starts. Anything before this offset is ancestor

// Rust source line 15
/// path text used purely as match context.

// Rust source line 35
/// Result of [`Outline::search`]. Real fuzzy matches are `Match`; `Ancestor`

// Rust source line 36
/// rows are synthetic entries pointing at parent items, included so callers can

// Rust source line 37
/// show the full path of each match (Even when the ancestor has been filtered

// Rust source line 38
/// out due to not matching) but treat those synthetic ancestors differently

// Rust source line 39
/// from an entry that actually matched (e.g. they are not eligible for

// Rust source line 40
/// auto-selection).

// Rust source line 71
/// Converts to an equivalent outline item, but with parameterized over Points.

// Rust source line 111
// If we can't descend further, the current node is the most specific

// Rust source line 112
// ancestor that contains `range.start`. Bail out rather than spinning

// Rust source line 113
// forever re-checking the same node.

// Rust source line 179
/// Find the most similar symbol to the provided query using normalized Levenshtein distance.

// Rust source line 203
/// Find all outline symbols that match with the nucleo fuzzy matcher, ordered by tree position.

// Rust source line 204
/// Each real match is preceded by [`OutlineSearchEntry::Ancestor`] rows carrying parent

// Rust source line 205
/// `candidate_id`s, so callers can render tree context above the match.

// Rust source line 227
// Single-atom queries (no whitespace) require *all* matched chars to

// Rust source line 228
// land in the leaf — typing "drop" should only surface leaves that

// Rust source line 229
// actually contain "drop", not items whose ancestor path happens to.

// Rust source line 230
// We can rely on that behavior because nucleo prefers matches at the

// Rust source line 231
// end of the haystack, so the leafiest part of the candidate.

// Rust source line 232
//

// Rust source line 233
// Multi-atom queries (whitespace-separated) use the ancestor path

// Rust source line 234
// for scoping. Rows whose entire match landed in an ancestor are

// Rust source line 235
// kept as context, with empty positions and zero score, so

// Rust source line 236
// descendants of a matched container surface alongside it. The

// Rust source line 237
// picker's score-based auto-select skips them so they never steal

// Rust source line 238
// focus from a row with real highlights.

// Rust source line 277
/// Interleaves synthetic [`OutlineSearchEntry::Ancestor`] rows before each match so callers

// Rust source line 278
/// can render the parent chain as tree context above the match.

// Rust source line 279
///

// Rust source line 280
/// `matches` must be sorted ascending by `candidate_id` (which is what

// Rust source line 281
/// [`Outline::search`] produces), this is so that we preserve the tree

// Rust source line 282
/// structure of the outline. `depth_at` returns the tree depth for the item at

// Rust source line 283
/// a given candidate index. Ancestors that already appear earlier in the output

// Rust source line 284
/// either as their own match or as an ancestor of an earlier match, are not

// Rust source line 285
/// duplicated.
