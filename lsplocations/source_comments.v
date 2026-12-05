// SPDX-License-Identifier: GPL-3.0-or-later
module lsplocations

// Complete pinned source comment corpus.

// Rust source line 36
/// Registers handlers for the navigation actions on each full editor. When the

// Rust source line 37
/// action resolves to [`OpenResultsIn::Picker`], we open the filterable picker;

// Rust source line 38
/// otherwise we `cx.propagate()` so the editor's own handler runs and builds a

// Rust source line 39
/// multibuffer.

// Rust source line 132
/// Either opens the picker for the editor, or propagates the action so the

// Rust source line 133
/// editor's built-in (multibuffer) handler runs. A `None` argument falls back to

// Rust source line 134
/// the `lsp_results_location` setting.

// Rust source line 210
/// Runs the LSP query for `kind` and returns the raw locations. Returns `None`

// Rust source line 211
/// (and reports any error) when there is nothing to query, so the caller stops

// Rust source line 212
/// without an empty-results toast. Deduplication and dropping fileless results

// Rust source line 213
/// happen later in [`build_location_matches`].

// Rust source line 237
/// Runs the query for `kind` and builds the displayable, deduped matches.

// Rust source line 291
/// Message shown when the query produces no results, so the command does not

// Rust source line 292
/// appear to silently do nothing.

// Rust source line 303
/// Runs the query for this kind against the active editor, returning the raw

// Rust source line 304
/// locations to populate the picker.

// Rust source line 352
/// Opens the picker for `kind`: runs a fresh LSP query and shows the

// Rust source line 353
/// results. An empty definitions query falls back to references when the

// Rust source line 354
/// `go_to_definition_fallback` setting calls for it, matching

// Rust source line 355
/// [`Editor::go_to_definition`].

// Rust source line 367
// The kind the user invoked, kept for user-facing messages even if

// Rust source line 368
// the query below falls back to references.

// Rust source line 372
// Count on the built matches (not raw locations): they are deduped by

// Rust source line 373
// range and exclude fileless results, so a single distinct result

// Rust source line 374
// jumps directly and a fileless-only result reports "no results"

// Rust source line 375
// instead of opening a blank picker.

// Rust source line 475
/// A row in the grouped display list: a non-selectable file header, a match, or

// Rust source line 476
/// a separator between file groups. `selected_index` indexes into this list.

// Rust source line 504
// Match against the line text and the file path, mirroring the fuzzy

// Rust source line 505
// matching every other Zed picker uses.

// Rust source line 537
/// Rebuilds the grouped [`Self::entries`] from the filtered [`Self::matches`]:

// Rust source line 538
/// one header per file, its matches, and a separator before every group

// Rust source line 539
/// after the first. Selection snaps to the first selectable row.

// Rust source line 633
// The row shows the line with leading indentation trimmed. Offsets below

// Rust source line 634
// are relative to that displayed text.

// Rust source line 639
// Precompute syntax highlights for the displayed text so rendering a row

// Rust source line 640
// never re-snapshots the buffer or re-runs highlighting.

// Rust source line 657
// The match span, clamped into the displayed text. `clamp` bounds each

// Rust source line 658
// endpoint to the line; `min`/`max` then keep the range well-ordered even

// Rust source line 659
// for a malformed/inverted LSP range (clamping alone preserves bounds but

// Rust source line 660
// not `start <= end`).

// Rust source line 677
// Group by file and order by position so the grouped display list is stable,

// Rust source line 678
// then drop exact-duplicate ranges a server may report more than once.

// Rust source line 746
// Restore the file-grouped, positional order (fuzzy returns by score).

// Rust source line 880
/// Renders the precomputed displayed line, resolving the stored syntax highlight

// Rust source line 881
/// ids against the current theme and overlaying the match with a highlighted

// Rust source line 882
/// background and bold weight.
