// SPDX-License-Identifier: GPL-3.0-or-later
module inlaymap

fn seek_input_offset(tree &TransformTree, offset int, bias Bias, from int) int {
	mut summary := tree.prefix(from)
	for i in max(0, from) .. tree.items.len {
		next := tree.items[i].summary()
		end := summary.input.len + next.input.len
		if end > offset || (bias == .left && end == offset) { return i }
		summary.add_summary(&next)
	}
	return tree.items.len
}

fn seek_output_offset(tree &TransformTree, offset int, bias Bias) int {
	mut summary := TransformSummary{}
	for i, transform in tree.items {
		next := transform.summary()
		end := summary.output.len + next.output.len
		if end > offset || (bias == .left && end == offset) { return i }
		summary.add_summary(&next)
	}
	return tree.items.len
}

fn seek_input_point(tree &TransformTree, point Point, bias Bias, from int) int {
	mut summary := tree.prefix(from)
	for i in max(0, from) .. tree.items.len {
		next := tree.items[i].summary()
		end := summary.input.lines.add(next.input.lines)
		cmp := point_compare(end, point)
		if cmp > 0 || (bias == .left && cmp == 0) { return i }
		summary.add_summary(&next)
	}
	return tree.items.len
}

fn seek_output_point(tree &TransformTree, point Point, bias Bias) int {
	mut summary := TransformSummary{}
	for i, transform in tree.items {
		next := transform.summary()
		end := summary.output.lines.add(next.output.lines)
		cmp := point_compare(end, point)
		if cmp > 0 || (bias == .left && cmp == 0) { return i }
		summary.add_summary(&next)
	}
	return tree.items.len
}

fn transforms_summary(transforms &[]Transform) TransformSummary {
	mut result := TransformSummary{}
	for transform in transforms {
		summary := transform.summary()
		result.add_summary(&summary)
	}
	return result
}

fn push_isomorphic(mut transforms []Transform, summary TextSummary) {
	if summary.len == 0 { return }
	if transforms.len > 0 && !transforms.last().is_inlay {
		combined := transforms.last().isomorphic.add(summary)
		transforms[transforms.len - 1] = Transform{ isomorphic: combined }
	} else {
		transforms << Transform{ isomorphic: summary }
	}
}

fn append_transform(mut transforms []Transform, transform &Transform) {
	if transform.is_inlay {
		transforms << transform.clone()
	} else {
		push_isomorphic(mut transforms, transform.isomorphic)
	}
}

// Patch is the missing text::Patch container. Ordered overlapping/adjacent edits
// merge in both coordinate spaces, preserving the source's normalized edit list.
fn push_edit(mut edits []InlayEdit, edit InlayEdit) {
	if edit.old.start == edit.old.end && edit.new.start == edit.new.end { return }
	if edits.len > 0 {
		previous := edits.last()
		if previous.old.end.value >= edit.old.start.value {
			edits[edits.len - 1] = InlayEdit{
				old: InlayRange{previous.old.start, edit.old.end}
				new: InlayRange{previous.new.start, edit.new.end}
			}
			return
		}
	}
	edits << edit
}
