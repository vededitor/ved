// SPDX-License-Identifier: GPL-3.0-or-later
module foldmap

struct Position implements Copy {
	index int
	start TransformSummary
	end   TransformSummary
}

fn prefix(transforms &[]Transform, index int) TransformSummary {
	mut result := TransformSummary{}
	for i in 0 .. min_int(index, transforms.len) { result.add_summary(&transforms[i].value) }
	return result
}

fn at(transforms &[]Transform, index int) Position {
	start := prefix(transforms, index)
	mut end := start
	if index < transforms.len { end.add_summary(&transforms[index].value) }
	return Position{index, start, end}
}

fn seek_offset(transforms &[]Transform, target int, input bool, bias Bias) Position {
	mut start := TransformSummary{}
	for index, transform in transforms {
		mut end := start
		end.add_summary(&transform.value)
		limit := if input { end.input.len } else { end.output.len }
		if limit > target || (limit == target && bias == .left) {
			return Position{index, start, end}
		}
		start = end
	}
	return Position{transforms.len, start, start}
}

fn seek_point(transforms &[]Transform, target Point, input bool, bias Bias) Position {
	mut start := TransformSummary{}
	for index, transform in transforms {
		mut end := start
		end.add_summary(&transform.value)
		limit := if input { end.input.lines } else { end.output.lines }
		comparison := limit.cmp(&target)
		if comparison > 0 || (comparison == 0 && bias == .left) {
			return Position{index, start, end}
		}
		start = end
	}
	return Position{transforms.len, start, start}
}

fn push_isomorphic(mut transforms []Transform, summary TextSummary) {
	if transforms.len != 0 && !transforms[transforms.len - 1].is_fold() {
		transforms[transforms.len - 1].value.input.add_assign(&summary)
		transforms[transforms.len - 1].value.output.add_assign(&summary)
	} else {
		transforms << Transform{ value: TransformSummary{ input: summary, output: summary } }
	}
}

fn append_transforms(mut destination []Transform, source &[]Transform, start int, end int) {
	for index in start .. min_int(end, source.len) { destination << source[index].clone() }
}

pub fn consolidate_inlay_edits(edits []InlayEdit) []InlayEdit { return consolidate_edits(edits) }

pub fn consolidate_fold_edits(edits []FoldEdit) []FoldEdit { return consolidate_edits(edits) }

struct EditAllocation implements Owned {
mut:
	items []Edit
}

fn consolidate_edits(edits []Edit) []Edit {
	mut allocation := EditAllocation{ items: edits }
	allocation.items.sort_with_compare(fn (a &Edit, b &Edit) int {
		start := cmp_int(a.old.start, b.old.start)
		return if start != 0 { start } else { -cmp_int(a.old.end, b.old.end) }
	})
	if allocation.items.len == 0 { return allocation.items }
	mut write := 0
	for read in 1 .. allocation.items.len {
		if allocation.items[write].old.end >= allocation.items[read].old.start {
			allocation.items[write].old.end = max_int(allocation.items[write].old.end, allocation.items[read].old.end)
			allocation.items[write].new.start = min_int(allocation.items[write].new.start, allocation.items[read].new.start)
			allocation.items[write].new.end = max_int(allocation.items[write].new.end, allocation.items[read].new.end)
		} else {
			write++
			allocation.items[write] = allocation.items[read]
		}
	}
	// Compact in the original allocation, preserving the Rust reuse requirement.
	allocation.items.trim(write + 1)
	return allocation.items
}

fn intersecting_folds(snapshot &InlaySnapshot, folds &[]Fold, range OffsetRange, inclusive bool) []int {
	start := snapshot.anchor_at(range.start, .left)
	end := snapshot.anchor_at(range.end, .right)
	mut indices := []int{}
	for index, fold in folds {
		start_cmp := snapshot.compare_anchors(start, fold.range.range.end)
		end_cmp := snapshot.compare_anchors(end, fold.range.range.start)
		if (inclusive && start_cmp <= 0 && end_cmp >= 0) || (!inclusive && start_cmp < 0 && end_cmp > 0) {
			indices << index
		}
	}
	return indices
}
