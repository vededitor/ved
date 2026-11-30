// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

// Point specialization of the pinned sibling text::Patch implementation. It is
// executable support, including composition and inclusive edit boundaries.
pub fn patch_new(edits []PointEdit) PointPatch {
	for i in 1 .. edits.len {
		assert point_cmp(edits[i].old.start, edits[i - 1].old.end) > 0
		assert point_cmp(edits[i].new.start, edits[i - 1].new.end) > 0
	}
	return PointPatch{ edits: edits }
}

pub fn patch_invert(mut patch PointPatch) {
	for i in 0 .. patch.edits.len {
		old := patch.edits[i].old
		patch.edits[i].old = patch.edits[i].new
		patch.edits[i].new = old
	}
}

pub fn patch_push(mut patch PointPatch, edit PointEdit) {
	if edit.old.start == edit.old.end && edit.new.start == edit.new.end { return }
	patch_push_maybe_empty(mut patch, edit)
}

fn patch_push_maybe_empty(mut patch PointPatch, edit PointEdit) {
	if patch.edits.len > 0 && point_cmp(patch.edits.last().old.end, edit.old.start) >= 0 {
		last := patch.edits.len - 1
		patch.edits[last].old.end = edit.old.end
		patch.edits[last].new.end = edit.new.end
	} else {
		patch.edits << edit
	}
}

pub fn patch_compose(old_patch &PointPatch, new_patch &PointPatch) PointPatch {
	mut old_edits := old_patch.edits.clone()
	mut new_edits := new_patch.edits.clone()
	mut oi := 0
	mut ni := 0
	mut old_start := Point{}
	mut new_start := Point{}
	mut result := PointPatch{}
	for oi < old_edits.len || ni < new_edits.len {
		if oi < old_edits.len && (ni == new_edits.len || point_cmp(old_edits[oi].new.end, new_edits[ni].old.start) < 0) {
			edit := old_edits[oi]
			catchup := point_sub(edit.old.start, old_start)
			old_start = point_add(old_start, catchup)
			new_start = point_add(new_start, catchup)
			old_end := point_add(old_start, point_sub(edit.old.end, edit.old.start))
			new_end := point_add(new_start, point_sub(edit.new.end, edit.new.start))
			patch_push(mut result, PointEdit{ old: PointRange{ start: old_start, end: old_end }, new: PointRange{ start: new_start, end: new_end } })
			old_start = old_end
			new_start = new_end
			oi++
			continue
		}
		if ni < new_edits.len && (oi == old_edits.len || point_cmp(new_edits[ni].old.end, old_edits[oi].new.start) < 0) {
			edit := new_edits[ni]
			catchup := point_sub(edit.new.start, new_start)
			old_start = point_add(old_start, catchup)
			new_start = point_add(new_start, catchup)
			old_end := point_add(old_start, point_sub(edit.old.end, edit.old.start))
			new_end := point_add(new_start, point_sub(edit.new.end, edit.new.start))
			patch_push(mut result, PointEdit{ old: PointRange{ start: old_start, end: old_end }, new: PointRange{ start: new_start, end: new_end } })
			old_start = old_end
			new_start = new_end
			ni++
			continue
		}
		if point_cmp(old_edits[oi].new.start, new_edits[ni].old.start) < 0 {
			catchup := point_sub(old_edits[oi].old.start, old_start)
			old_start = point_add(old_start, catchup)
			new_start = point_add(new_start, catchup)
			overshoot := point_sub(new_edits[ni].old.start, old_edits[oi].new.start)
			old_end := point_min(point_add(old_start, overshoot), old_edits[oi].old.end)
			new_end := point_add(new_start, overshoot)
			patch_push(mut result, PointEdit{ old: PointRange{ start: old_start, end: old_end }, new: PointRange{ start: new_start, end: new_end } })
			old_edits[oi].old.start = old_end
			old_edits[oi].new.start = point_add(old_edits[oi].new.start, overshoot)
			old_start = old_end
			new_start = new_end
		} else {
			catchup := point_sub(new_edits[ni].new.start, new_start)
			old_start = point_add(old_start, catchup)
			new_start = point_add(new_start, catchup)
			overshoot := point_sub(old_edits[oi].new.start, new_edits[ni].old.start)
			old_end := point_add(old_start, overshoot)
			new_end := point_min(point_add(new_start, overshoot), new_edits[ni].new.end)
			patch_push(mut result, PointEdit{ old: PointRange{ start: old_start, end: old_end }, new: PointRange{ start: new_start, end: new_end } })
			new_edits[ni].old.start = point_add(new_edits[ni].old.start, overshoot)
			new_edits[ni].new.start = new_end
			old_start = old_end
			new_start = new_end
		}
		old_length := point_sub(old_edits[oi].old.end, old_edits[oi].old.start)
		new_old_length := point_sub(new_edits[ni].old.end, new_edits[ni].old.start)
		if point_cmp(old_edits[oi].new.end, new_edits[ni].old.end) > 0 {
			old_end := point_add(old_start, point_min(old_length, new_old_length))
			new_end := point_add(new_start, point_sub(new_edits[ni].new.end, new_edits[ni].new.start))
			patch_push(mut result, PointEdit{ old: PointRange{ start: old_start, end: old_end }, new: PointRange{ start: new_start, end: new_end } })
			old_edits[oi].old.start = old_end
			old_edits[oi].new.start = new_edits[ni].old.end
			old_start = old_end
			new_start = new_end
			ni++
		} else {
			old_end := point_add(old_start, old_length)
			new_end := point_add(new_start, point_min(point_sub(old_edits[oi].new.end, old_edits[oi].new.start), point_sub(new_edits[ni].new.end, new_edits[ni].new.start)))
			patch_push(mut result, PointEdit{ old: PointRange{ start: old_start, end: old_end }, new: PointRange{ start: new_start, end: new_end } })
			new_edits[ni].old.start = old_edits[oi].new.end
			new_edits[ni].new.start = new_end
			old_start = old_end
			new_start = new_end
			oi++
		}
	}
	return result
}

pub fn patch_old_to_new(patch &PointPatch, position Point) Point {
	for i := patch.edits.len - 1; i >= 0; i-- {
		edit := patch.edits[i]
		if point_cmp(edit.old.start, position) <= 0 {
			if point_cmp(position, edit.old.end) >= 0 {
				return point_add(edit.new.end, point_sub(position, edit.old.end))
			}
			return edit.new.start
		}
	}
	return position
}

pub fn patch_edit_for_old_position(patch &PointPatch, position Point) PointEdit {
	for i := patch.edits.len - 1; i >= 0; i-- {
		edit := patch.edits[i]
		if point_cmp(edit.old.start, position) <= 0 {
			if point_cmp(position, edit.old.end) > 0 {
				translated := point_add(edit.new.end, point_sub(position, edit.old.end))
				return PointEdit{ old: PointRange{ start: position, end: position }, new: PointRange{ start: translated, end: translated } }
			}
			return edit
		}
	}
	return PointEdit{ old: PointRange{ start: position, end: position }, new: PointRange{ start: position, end: position } }
}
