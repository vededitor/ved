// SPDX-License-Identifier: GPL-3.0-or-later
module editorlinkedranges

import sync.arc

pub fn new_linked_edits() LinkedEdits { return LinkedEdits{} }

pub fn (mut edits LinkedEdits) push[H](editor_id u64, anchor_range AnchorRange, text arc.Arc[SharedText], mut host H) {
	defer { drop_owned(text) }
	mut groups := host.linked_editing_ranges_for(editor_id, anchor_range) or { return }
	for groups.len > 0 {
		group := groups.pop_left()
		edits.append_group(group, &text)
	}
}

fn (mut edits LinkedEdits) append_group(group BufferRanges, text &arc.Arc[SharedText]) {
	defer { drop_owned(group) }
	mut index := -1
	for position in 0 .. edits.buffers.len {
		if edits.buffers[position].buffer.get().id == group.buffer.get().id { index = position; break }
	}
	if index < 0 {
		index = edits.buffers.len
		edits.buffers << BufferEdits{buffer: group.buffer.clone()}
	}
	for range in group.ranges {
		edits.buffers[index].edits << AnchorEdit{range, text.clone()}
	}
}

pub fn (edits LinkedEdits) apply[H](mut host H) { edits.apply_inner(false, mut host) }

pub fn (edits LinkedEdits) apply_with_left_expansion[H](mut host H) { edits.apply_inner(true, mut host) }

fn (edits LinkedEdits) apply_inner[H](expand_empty_ranges_left bool, mut host H) {
	apply_edits(edits, expand_empty_ranges_left, mut host)
}

fn apply_edits[H](edits LinkedEdits, expand_empty_ranges_left bool, mut host H) {
	mut owned := edits
	defer { drop_owned(owned) }
	for owned.buffers.len > 0 {
		buffer := owned.buffers.pop_left()
		apply_buffer_edits(buffer, expand_empty_ranges_left, mut host)
	}
}

fn apply_buffer_edits[H](buffer BufferEdits, expand_empty_ranges_left bool, mut host H) {
	mut owned := buffer
	defer { drop_owned(owned) }
	id := owned.buffer.get().id
	snapshot := host.buffer_snapshot(id) or { return }
	mut resolved := []PointEdit{}
	for owned.edits.len > 0 {
		edit := owned.edits.pop_left()
		mut start := snapshot.point(edit.range.start)
		end := snapshot.point(edit.range.end)
		if expand_empty_ranges_left && start == end {
			offset := snapshot.offset(edit.range.start)
			previous := if offset > 0 { offset - 1 } else { 0 }
			start = snapshot.point_at_offset(snapshot.clip_offset_left(previous))
		}
		resolved << PointEdit{PointRange{start, end}, edit.text.clone()}
		drop_owned(edit)
	}
	resolved.sort_with_compare(fn (left &PointEdit, right &PointEdit) int {
		return left.range.start.compare(right.range.start)
	})
	host.edit_buffer(id, resolved)
}
