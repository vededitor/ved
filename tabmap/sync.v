// SPDX-License-Identifier: GPL-3.0-or-later
module tabmap

pub fn (mut tab_map TabMap) sync(fold FoldSnapshot, fold_edits []FoldEdit, tab_size u32) SyncResult {
	assert tab_size > 0
	size := min_u32(tab_size, max_tabs)
	old := tab_map.snapshot.clone()
	if old.tab_size != size {
		old_max := old.max_point()
		next := TabSnapshot{ fold_snapshot: fold, tab_size: size, max_expansion_column: old.max_expansion_column, version: old.version + 1 }
		new_max := next.max_point()
		tab_map.snapshot = next
		return SyncResult{ snapshot: tab_map.snapshot.clone(), edits: [TabEdit{ old: TabRange{ start: TabPoint.zero(), end: old_max }, new: TabRange{ start: TabPoint.zero(), end: new_max } }] }
	}
	version := old.version + u64(if old.fold_snapshot.version != fold.version { 1 } else { 0 })
	if fold_edits.len == 0 {
		tab_map.snapshot = TabSnapshot{ fold_snapshot: fold, tab_size: size, max_expansion_column: old.max_expansion_column, version: version }
		return SyncResult{ snapshot: tab_map.snapshot.clone() }
	}
	mut edits := fold_edits.clone()
	// Expand each edit through the next tab on its line and any later tab that
	// crossed the expansion boundary. An unchanged tab byte can change display
	// width after an edit because both its tab stop and its eligibility to expand
	// depend on its column. Beyond max_expansion_column it becomes one space.
	old_len := old.fold_snapshot.len()
	mut chunks := old.fold_snapshot.chunks(OffsetRange{ end: old_len })
	for i in 0 .. edits.len {
		old_end := old.fold_snapshot.to_point(edits[i].old.end)
		new_end := fold.to_point(edits[i].new.end)
		chunks.seek(OffsetRange{ start: edits[i].old.end, end: old_len })
		mut offset := u32(0)
		mut first_tab := ?u32(none)
		mut last_changed := ?u32(none)
		mut finished := false
		for {
			chunk := chunks.next() or { break }
			mut tabs := chunk.tabs.range_mask(0, chunk.newlines.trailing())
			for tabs.any() {
				relative := offset + u32(tabs.trailing())
				if first_tab == none { first_tab = relative }
				was_expanded := old_end.column + relative < old.max_expansion_column
				is_expanded := new_end.column + relative < old.max_expansion_column
				if was_expanded != is_expanded {
					last_changed = relative
				} else if !was_expanded && !is_expanded {
					finished = true
					break
				}
				tabs = tabs.clear_first()
			}
			if finished || chunk.newlines.any() { break }
			offset += u32(chunk.text.len)
			if old_end.column + offset >= old.max_expansion_column && new_end.column + offset >= old.max_expansion_column {
				break
			}
		}
		extension := if x := last_changed { ?u32(x) } else { first_tab }
		if extra := extension {
			edits[i].old.end += int(extra) + 1
			edits[i].new.end += int(extra) + 1
		}
	}
	next := TabSnapshot{ fold_snapshot: fold, tab_size: size, max_expansion_column: old.max_expansion_column, version: version }
	// Combine edits that overlap after expansion. Compact in place so the work
	// allocation is retained; avoid a flattening iterator that reallocates.
	mut write := 0
	for read in 1 .. edits.len {
		current := edits[read]
		if edits[write].old.end >= current.old.start {
			edits[write].old.end = current.old.end
			edits[write].new.end = current.new.end
		} else {
			write++
			edits[write] = current
		}
	}
	edits.trim(write + 1)
	translated := translate_edits(&old, &next, &edits)
	tab_map.snapshot = next
	return SyncResult{ snapshot: tab_map.snapshot.clone(), edits: translated }
}

fn translate_edits(old &TabSnapshot, next &TabSnapshot, edits &[]FoldEdit) []TabEdit {
	mut old_cursor := old.tab_point_cursor()
	mut new_cursor := next.tab_point_cursor()
	mut result := []TabEdit{}
	for edit in *edits {
		old_start := old.fold_snapshot.to_point(edit.old.start)
		old_end := old.fold_snapshot.to_point(edit.old.end)
		new_start := next.fold_snapshot.to_point(edit.new.start)
		new_end := next.fold_snapshot.to_point(edit.new.end)
		result << TabEdit{ old: TabRange{ start: old_cursor.map(old_start), end: old_cursor.map(old_end) }, new: TabRange{ start: new_cursor.map(new_start), end: new_cursor.map(new_end) } }
	}
	return result
}
