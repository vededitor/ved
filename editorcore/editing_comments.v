// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// Original source comments retained beside the translated editing algorithms.

// editor.rs:5424
// // If cursor is after a list prefix, make selection non-empty to trigger line indent

// editor.rs:5444
// // If the selection is non-empty, then increase the indentation of the selected lines.

// editor.rs:5456
// // Don't do anything if already at suggested indent

// editor.rs:5457
// // and there is any other cursor which is not

// editor.rs:5465
// // Adjust line and move cursor to suggested indent

// editor.rs:5466
// // if cursor is not at suggested indent

// editor.rs:5484
// // If current indent is more than suggested indent

// editor.rs:5485
// // only move cursor to current indent and skip indent

// editor.rs:5493
// // Otherwise, insert a hard or soft tab.

// editor.rs:5581
// // If a selection ends at the beginning of a line, don't indent

// editor.rs:5582
// // that last line.

// editor.rs:5587
// // Avoid re-indenting a row that has already been indented by a

// editor.rs:5588
// // previous selection, but still update this selection's column

// editor.rs:5589
// // to reflect that indentation.

// editor.rs:5628
// // Update this selection's endpoints to reflect the indentation.

// editor.rs:5666
// // Avoid re-outdenting a row that has already been outdented by a

// editor.rs:5667
// // previous selection.

// editor.rs:5752
// // Accumulate contiguous regions of rows that we want to delete.

// editor.rs:5766
// // If there's a line after the range, delete the \n from the end of the row range

// editor.rs:5772
// // If there isn't a line after the range, delete the \n from the line before the

// editor.rs:5773
// // start of the row range

// editor.rs:5840
// // Treat single line selections as if they include the next line. Otherwise this action

// editor.rs:5841
// // would do nothing for single line selections individual cursors.

// editor.rs:5845
// // If the selection ends at the start of a line, it's logically at the end of the

// editor.rs:5846
// // previous line (plus its newline).

// editor.rs:5847
// // Don't include the end line unless there's only one line selected.

// editor.rs:6030
// // No selection can be in a language with wrap characters when neither the buffer nor the

// editor.rs:6031
// // diff base text shown in its expanded deleted hunks has one.

// editor.rs:6197
// // Every entry in this menu either requires a worktree-file-backed buffer

// editor.rs:6198
// // (breakpoints, bookmarks, run to cursor) or is meaningless without one

// editor.rs:6199
// // (git blame), so don't open it for e.g. untitled buffers.

// editor.rs:6503
// // There might be multiple cursors on the same line; all of them should have the same anchors though as their breakpoints positions, which makes it possible to sort and dedup the list.

// editor.rs:6623
// // Calculate target_x => position that the selections will go

// editor.rs:6626
// // Skip rows that don't have this column

// editor.rs:6639
// // Collect edits for this column

// editor.rs:6642
// // Skip rows that don't have this column

// editor.rs:7037
// // Selections must change based on added and removed line count

// editor.rs:7062
// // Recalculate offsets on newly edited buffer

// editor.rs:7140
// // Allocates a reasonably sized scratch buffer once for the whole loop

// editor.rs:7142
// // Avoids recomputing spaces that could be inserted many times

// editor.rs:7159
// // \t are converted to spaces depending on the current column

// editor.rs:7166
// // If we dont append before break, the character is consumed

// editor.rs:7177
// // Append the rest of the line and replace old reference with new one

// editor.rs:7195
// // Allocates a reasonably sized buffer once for the whole loop

// editor.rs:7197
// // Avoids recomputing spaces that could be inserted many times

// editor.rs:7211
// // Keep track of spaces. Append \t when we reach tab_size

// editor.rs:7224
// // Dont append it yet, we might have remaining spaces

// editor.rs:7235
// // Remaining spaces that didn't make a full tab stop

// editor.rs:7239
// // If we consume an extra character that was not indentation, add it back

// editor.rs:7243
// // Append the rest of the line and replace old reference with new one

// editor.rs:7471
// // Expanding cursors to words can make selections overlap, e.g. several

// editor.rs:7472
// // cursors in one word. Overlapping edits would be applied once per

// editor.rs:7473
// // selection and duplicate the text, so transform each merged range once.

// editor.rs:7581
// // duplicate line-wise

// editor.rs:7583
// // Avoid duplicating the same lines twice.

// editor.rs:7594
// // Copy the text from the selected row region and splice it either at the start

// editor.rs:7595
// // or end of the region.

// editor.rs:7605
// // When duplicating upward, we need to insert before the current line.

// editor.rs:7606
// // If we're on the last line and it doesn't end with a newline,

// editor.rs:7607
// // we need to add a newline before the duplicated content.

// editor.rs:7625
// // duplicate character-wise

// editor.rs:7638
// // When duplicating upward with whole lines, move the cursor to the duplicated line

// editor.rs:7648
// // Group contiguous selections together to find the total row span

// editor.rs:7664
// // Move all selections in this group up by the total number of duplicated rows

// editor.rs:7737
// // Find all the selections that span a contiguous row range

// editor.rs:7745
// // Move the text spanned by the row range to be before the line preceding the row range

// editor.rs:7759
// // Don't move lines across excerpts

// editor.rs:7781
// // Move selections up

// editor.rs:7790
// // Move folds up

// editor.rs:7805
// // If we didn't move line(s), preserve the existing selections

// editor.rs:7850
// // Find all the selections that span a contiguous row range

// editor.rs:7858
// // Move the text spanned by the row range to be after the last line of the row range

// editor.rs:7866
// // Don't move lines across excerpt boundaries

// editor.rs:7873
// // Drop trailing newline

// editor.rs:7884
// // Move selections down

// editor.rs:7893
// // Move folds down

// editor.rs:7908
// // If we didn't move line(s), preserve the existing selections

// editor.rs:8235
// // Position the selection in the rename editor so that it matches the current selection.

// editor.rs:8442
// // Update the selection to match the position of the selection inside

// editor.rs:8443
// // the rename editor.

// editor.rs:8478
// // A pending selection alone does not count, as in the general case below.

// editor.rs:8495
// // Selections are ordered, so this collapses each run of selections in the same buffer

// editor.rs:8496
// // into a single range formatting check. `Itertools::dedup` would read a whole run

// editor.rs:8497
// // before yielding its buffer.

// editor.rs:8601
// // default to selections as they were after the last edit, if we have them,

// editor.rs:8602
// // instead of how they are now.

// editor.rs:8603
// // This will make it so that editing, moving somewhere else, formatting, then undoing the format

// editor.rs:8604
// // will take you back to where you made the last edit, instead of staying where you scrolled

// editor.rs:8708
// // check if we need this
