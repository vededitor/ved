// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.text.textbuffer as tb

// A fold hides the rows after its first row through its last row, like Zed's
// indent creases: the first row stays visible and ends in a placeholder.
// Anchors keep a fold on its text through edits.
struct Fold {
	start tb.Anchor
	end   tb.Anchor
}

pub struct FoldRange implements Copy {
pub:
	// The visible row that ends in the placeholder.
	first int
	// The last hidden row.
	last  int
}

pub fn (mut d Document) fold_rows(first int, last int) {
	if first < 0 || last <= first || last >= d.line_count() { return }
	d.unfold_rows(first, last)
	d.folds << Fold{
		start: d.buffer.snapshot_value.anchor_after(d.line_end(first))
		end: d.buffer.snapshot_value.anchor_before(d.line_end(last))
	}
}

fn (d &Document) fold_range(fold &Fold) FoldRange {
	return FoldRange{
		first: d.position(d.buffer.snapshot_value.offset_for_anchor(&fold.start)).row
		last: d.position(d.buffer.snapshot_value.offset_for_anchor(&fold.end)).row
	}
}

// fold_ranges returns the outermost folds by first row. Folds that edits
// emptied hide nothing.
pub fn (d &Document) fold_ranges() []FoldRange {
	mut ranges := []FoldRange{cap: d.folds.len}
	for index in 0 .. d.folds.len {
		range := d.fold_range(&d.folds[index])
		if range.last > range.first { ranges << range }
	}
	ranges.sort(a.first < b.first)
	mut outer := []FoldRange{cap: ranges.len}
	for range in ranges {
		if outer.len > 0 && range.first <= outer.last().last {
			if range.last > outer.last().last {
				previous := outer.last()
				outer[outer.len - 1] = FoldRange{ first: previous.first, last: range.last }
			}
			continue
		}
		outer << range
	}
	return outer
}

// unfold_rows removes the folds that hide any row from first to last, or
// whose placeholder is on one of those rows. It reports whether any did.
pub fn (mut d Document) unfold_rows(first int, last int) bool {
	mut removed := false
	for index := d.folds.len - 1; index >= 0; index-- {
		range := d.fold_range(&d.folds[index])
		if range.last <= range.first || (range.first <= last && first <= range.last) {
			d.folds.delete(index)
			removed = true
		}
	}
	return removed
}

// reveal_row removes the folds that hide a row, so the caret can reach it.
pub fn (mut d Document) reveal_row(row int) bool {
	mut removed := false
	for index := d.folds.len - 1; index >= 0; index-- {
		range := d.fold_range(&d.folds[index])
		if range.first < row && row <= range.last {
			d.folds.delete(index)
			removed = true
		}
	}
	return removed
}

// add_folds folds each range, keeping the folds already there, as Zed
// keeps the creases nested in one it folds.
pub fn (mut d Document) add_folds(ranges &[]FoldRange) {
	for index in 0 .. ranges.len {
		range := ranges[index]
		if range.first < 0 || range.last <= range.first || range.last >= d.line_count() { continue }
		d.folds << Fold{
			start: d.buffer.snapshot_value.anchor_after(d.line_end(range.first))
			end: d.buffer.snapshot_value.anchor_before(d.line_end(range.last))
		}
	}
}

pub fn (mut d Document) unfold_all() bool {
	if d.folds.len == 0 { return false }
	d.folds.clear()
	return true
}
