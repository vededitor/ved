// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete row specialization of crates/text/src/patch.rs (same pinned Zed
// revision). The native adapter may replace this implementation, but its default
// performs real patch composition and never fabricates a successful edit.
module wrapmap

fn append_patch_edit(mut edits []WrapEdit, e WrapEdit) {
	if e.old.start == e.old.end && e.new.start == e.new.end { return }
	if edits.len > 0 && edits.last().old.end >= e.old.start {
		i := edits.len - 1
		edits[i].old.end = e.old.end
		edits[i].new.end = e.new.end
	} else {
		edits << e
	}
}

pub fn row_patch_compose(left &WrapPatch, right &WrapPatch) WrapPatch {
	mut old := left.edits.clone()
	mut fresh := right.edits.clone()
	mut a := 0
	mut b := 0
	mut out := []WrapEdit{}
	mut old_start := u32(0)
	mut new_start := u32(0)
	for a < old.len || b < fresh.len {
		if a < old.len && (b == fresh.len || old[a].new.end < fresh[b].old.start) {
			catchup := old[a].old.start - old_start
			old_start += catchup
			new_start += catchup
			old_end := old_start + old[a].old.end - old[a].old.start
			new_end := new_start + old[a].new.end - old[a].new.start
			append_patch_edit(mut out, WrapEdit{ old: RowRange{ start: old_start, end: old_end }, new: RowRange{ start: new_start, end: new_end } })
			old_start = old_end
			new_start = new_end
			a++
			continue
		}
		if b < fresh.len && (a == old.len || fresh[b].old.end < old[a].new.start) {
			catchup := fresh[b].new.start - new_start
			old_start += catchup
			new_start += catchup
			old_end := old_start + fresh[b].old.end - fresh[b].old.start
			new_end := new_start + fresh[b].new.end - fresh[b].new.start
			append_patch_edit(mut out, WrapEdit{ old: RowRange{ start: old_start, end: old_end }, new: RowRange{ start: new_start, end: new_end } })
			old_start = old_end
			new_start = new_end
			b++
			continue
		}
		if a >= old.len || b >= fresh.len { break }
		if old[a].new.start < fresh[b].old.start {
			catchup := old[a].old.start - old_start
			old_start += catchup
			new_start += catchup
			overshoot := fresh[b].old.start - old[a].new.start
			old_end := min_u32(old_start + overshoot, old[a].old.end)
			new_end := new_start + overshoot
			append_patch_edit(mut out, WrapEdit{ old: RowRange{ start: old_start, end: old_end }, new: RowRange{ start: new_start, end: new_end } })
			old[a].old.start = old_end
			old[a].new.start += overshoot
			old_start = old_end
			new_start = new_end
		} else {
			catchup := fresh[b].new.start - new_start
			old_start += catchup
			new_start += catchup
			overshoot := old[a].new.start - fresh[b].old.start
			old_end := old_start + overshoot
			new_end := min_u32(new_start + overshoot, fresh[b].new.end)
			append_patch_edit(mut out, WrapEdit{ old: RowRange{ start: old_start, end: old_end }, new: RowRange{ start: new_start, end: new_end } })
			fresh[b].old.start += overshoot
			fresh[b].new.start = new_end
			old_start = old_end
			new_start = new_end
		}
		if old[a].new.end > fresh[b].old.end {
			old_end := old_start + min_u32(old[a].old.end - old[a].old.start, fresh[b].old.end - fresh[b].old.start)
			new_end := new_start + fresh[b].new.end - fresh[b].new.start
			append_patch_edit(mut out, WrapEdit{ old: RowRange{ start: old_start, end: old_end }, new: RowRange{ start: new_start, end: new_end } })
			old[a].old.start = old_end
			old[a].new.start = fresh[b].old.end
			old_start = old_end
			new_start = new_end
			b++
		} else {
			old_end := old_start + old[a].old.end - old[a].old.start
			new_end := new_start + min_u32(old[a].new.end - old[a].new.start, fresh[b].new.end - fresh[b].new.start)
			append_patch_edit(mut out, WrapEdit{ old: RowRange{ start: old_start, end: old_end }, new: RowRange{ start: new_start, end: new_end } })
			fresh[b].old.start = old[a].new.end
			fresh[b].new.start = new_end
			old_start = old_end
			new_start = new_end
			a++
		}
	}
	return WrapPatch{ edits: out }
}

fn default_compose(_ &NativeResource, left &WrapPatch, right &WrapPatch) !WrapPatch {
	return row_patch_compose(left, right)
}
