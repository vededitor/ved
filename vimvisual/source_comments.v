// SPDX-License-Identifier: GPL-3.0-or-later
module vimvisual

// Exact source comment preservation for visual.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Adapted comments also appear beside translated logic.
// Source L27
// Toggles visual mode.
// Source L29
// Toggles visual line mode.
// Source L31
// Toggles visual block mode.
// Source L33
// Deletes the visual selection.
// Source L35
// Deletes entire lines in visual selection.
// Source L37
// Yanks (copies) the visual selection.
// Source L39
// Yanks entire lines in visual selection.
// Source L41
// Moves cursor to the other end of the selection.
// Source L43
// Moves cursor to the other end of the selection (row-aware).
// Source L45
// Selects the next occurrence of the current selection.
// Source L47
// Selects the previous occurrence of the current selection.
// Source L49
// Selects the next match of the current selection.
// Source L51
// Selects the previous match of the current selection.
// Source L53
// Selects the next smaller syntax node.
// Source L55
// Selects the next larger syntax node.
// Source L57
// Selects the next syntax node sibling.
// Source L59
// Selects the previous syntax node sibling.
// Source L61
// Restores the previous visual selection.
// Source L63
// Inserts at the end of each line in visual selection.
// Source L65
// Inserts at the first non-whitespace character of each line.
// Source L247
// our motions assume the current character is after the cursor,
// Source L248
// but in (forward) visual mode the current character is just
// Source L249
// before the end of the selection.
// Source L266
// ensure the current character is included in the selection.
// Source L277
// vim always ensures the anchor character stays selected.
// Source L278
// if our selection has reversed, we need to move the opposite end
// Source L279
// to ensure the anchor is still selected.
// Source L394
// For neovim parity: cursor is not reversed when column is a single character
// Source L402
// When dealing with soft wrapped lines, it's possible that
// Source L403
// `row` ends up being set to a value other than `head.row()` as
// Source L404
// `head.row()` might be a `DisplayPoint` mapped to a soft
// Source L405
// wrapped line, hence the need for `<=` and `>=` instead of
// Source L406
// `==`.
// Source L411
// Find the next or previous buffer row where the `row` should
// Source L412
// be moved to, so that wrapped lines are skipped.
// Source L448
// all our motions assume that the current character is
// Source L449
// after the cursor; however in the case of a visual selection
// Source L450
// the current character is before the cursor.
// Source L451
// But this will affect the judgment of the html tag
// Source L452
// so the html tag needs to skip this logic.
// Source L490
// In the visual selection result of a paragraph object, the cursor is
// Source L491
// placed at the start of the last line. And in the visual mode, the
// Source L492
// selection end is located after the end character. So, adjustment of
// Source L493
// selection end is needed.
// Source L494
// 
// Source L495
// We don't do this adjustment for a one-line blank paragraph since the
// Source L496
// trailing newline is included in its selection from the beginning.
// Source L511
// To match vim, if the range starts of the same line as it originally
// Source L512
// did, we keep the tail of the selection in the same place instead of
// Source L513
// snapping it to the start of the line
// Source L697
// Fixup cursor position after the deletion. Helix keeps the
// Source L698
// cursor on the trailing newline, so only clip in Vim modes.
// Source L726
// For visual line mode, adjust selections to avoid yanking the next line when on \n
// Source L778
// Selections are biased right at the start. So we need to store
// Source L779
// anchors that are biased left so that we can restore the selections
// Source L780
// after the change
// Source L882
// without update_match_index there is a bug when the cursor is before the first match
// Source L942
// Ignoring other operators
