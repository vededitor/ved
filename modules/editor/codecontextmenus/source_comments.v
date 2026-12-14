// SPDX-License-Identifier: GPL-3.0-or-later
// Logic comments retained from the pinned Rust source. The numbered anchors
// refer to source lines; owning descriptors implement the associated GUI closures.
module codecontextmenus

// code_context_menus.rs:57
// Constants for the markdown cache. The purpose of this cache is to reduce flickering due to

// code_context_menus.rs:58
// documentation not yet being parsed.

// code_context_menus.rs:59
//

// code_context_menus.rs:60
// The size of the cache is set to 16, which is roughly 3 times more than the number of items

// code_context_menus.rs:61
// fetched around the current selection. This way documentation is more often ready for render when

// code_context_menus.rs:62
// revisiting previous entries, such as when pressing backspace.

// code_context_menus.rs:67
// Number of items beyond the visible items to resolve documentation.

// code_context_menus.rs:255
/// String match candidate for each completion, grouped by `match_start`.

// code_context_menus.rs:258
/// Entries displayed in the menu, which is a filtered and sorted subset of `match_candidates`.

// code_context_menus.rs:264
// The `ScrollHandle` used on the Markdown documentation rendered on the

// code_context_menus.rs:265
// side of the completions menu.

// code_context_menus.rs:290
/// Show all completions (words, snippets, LSP)

// code_context_menus.rs:292
/// Show only snippets (not words or LSP)

// code_context_menus.rs:293
///

// code_context_menus.rs:294
/// Used after typing a non-word character

// code_context_menus.rs:296
/// Tab stops within a snippet that have a predefined finite set of choices

// code_context_menus.rs:298
/// Show only words (not snippets or LSP)

// code_context_menus.rs:299
///

// code_context_menus.rs:300
/// Used when word completions are explicitly triggered

// code_context_menus.rs:305
/// Fuzzy match result against the filter text

// code_context_menus.rs:307
/// Fuzzy match result against the displayed label

// code_context_menus.rs:311
/// The state for a second fuzzy match against the displayed label, used to

// code_context_menus.rs:312
/// render match highlights when the filter text differs from the label.

// code_context_menus.rs:314
/// Candidates for the label match

// code_context_menus.rs:316
/// Results of the label match

// code_context_menus.rs:335
// TODO: There should really be a wrapper around fuzzy match tasks that does this.

// code_context_menus.rs:687
// Attempt to resolve completions for every item that will be displayed. This matters

// code_context_menus.rs:688
// because single line documentation may be displayed inline with the completion.

// code_context_menus.rs:689
//

// code_context_menus.rs:690
// When navigating to the very beginning or end of completions, `last_rendered_range` may

// code_context_menus.rs:691
// have no overlap with the completions that will be displayed, so instead use a range based

// code_context_menus.rs:692
// on the last rendered count.

// code_context_menus.rs:708
// Expand the range to resolve more completions than are predicted to be visible, to reduce

// code_context_menus.rs:709
// jank on navigation.

// code_context_menus.rs:717
// Avoid work by sometimes filtering out completions that already have documentation.

// code_context_menus.rs:718
// This filtering doesn't happen if the completions are currently being updated.

// code_context_menus.rs:724
// Current selection is always resolved even if it already has documentation, to handle

// code_context_menus.rs:725
// out-of-spec language servers that return more results later.

// code_context_menus.rs:755
// `resolve_completions` modified state affecting display.

// code_context_menus.rs:770
// Enqueue parse tasks of nearer items first.

// code_context_menus.rs:771
//

// code_context_menus.rs:772
// TODO: This means that the nearer items will actually be further back in the cache, which

// code_context_menus.rs:773
// is not ideal. In practice this is fine because `get_or_create_markdown` moves the current

// code_context_menus.rs:774
// selection to the front (when `is_render = true`).

// code_context_menus.rs:833
// Heuristic guess that documentation can be reused when new_text matches. This is

// code_context_menus.rs:834
// to mitigate documentation flicker while typing. If this is wrong, then resolution

// code_context_menus.rs:835
// should cause the correct documentation to be displayed soon.

// code_context_menus.rs:847
// Since the markdown source matches, the key can now be ForCandidate.

// code_context_menus.rs:853
// Move the current selection's cache entry to the front.

// code_context_menus.rs:861
// `reset` is called as it's possible for documentation to change due to resolve

// code_context_menus.rs:862
// requests. It does nothing if `source` is unchanged.

// code_context_menus.rs:871
// Can't create markdown as there is no source.

// code_context_menus.rs:884
// Handles redraw when the markdown is done parsing. The current render is for a

// code_context_menus.rs:885
// deferred draw, and so without this did not redraw when `markdown` notified.

// code_context_menus.rs:894
// Moves the last cache entry to the start. The ring buffer is full, so this does no

// code_context_menus.rs:895
// copying and just shifts indexes.

// code_context_menus.rs:1008
// in case label changes during completion/resolve

// code_context_menus.rs:1012
// Some servers change labels during resolve despite our advertised capabilities.

// code_context_menus.rs:1013
// Match offsets index mat.string: the candidate text, not the user's query.

// code_context_menus.rs:1014
// Reuse those offsets only if that text equals the displayed label's filter slice.

// code_context_menus.rs:1035
// Ignore font weight for syntax highlighting, as we'll use it

// code_context_menus.rs:1036
// for fuzzy matches.

// code_context_menus.rs:1273
// Handle the case where documentation hasn't yet been resolved but there's a

// code_context_menus.rs:1274
// `new_text` match in the cache.

// code_context_menus.rs:1275
//

// code_context_menus.rs:1276
// TODO: It's inconsistent that documentation caching based on matching `new_text`

// code_context_menus.rs:1277
// only works for markdown. Consider generally caching the results of resolving

// code_context_menus.rs:1278
// completions.

// code_context_menus.rs:1415
// The filter text may differ from the displayed label, so the

// code_context_menus.rs:1416
// main match positions don't map onto the label; match the

// code_context_menus.rs:1417
// label separately to get positions for the highlights. When

// code_context_menus.rs:1418
// the filter text is the label itself, the main match already

// code_context_menus.rs:1419
// covers the label, so no second pass is needed.

// code_context_menus.rs:1465
// used for non-snippets only

// code_context_menus.rs:1471
// Remove duplicate snippet prefixes (e.g., "cool code" will match

// code_context_menus.rs:1472
// the text "c c" in two places; we should only show the longer one)

// code_context_menus.rs:1556
// The key allocates, so build it once per match.

// code_context_menus.rs:1571
// Snippets do their own first-letter matching logic elsewhere.

// code_context_menus.rs:1597
// This exact matching won't work for multi-word snippets, but it's fine

// code_context_menus.rs:1623
// Convert ForCandidate cache keys to ForCompletionMatch keys.
