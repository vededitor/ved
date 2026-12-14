// SPDX-License-Identifier: GPL-3.0-or-later
module inlaymap

import sync.arc

// new_inlay_map consumes the buffer snapshot; the returned inlay_map and snapshot
// independently retain their immutable transform tree and buffer through Arc.
// BEGIN inlay_map adapted L1
// The inlay map is one layer of the editor display map; its role is described by DisplayMap.
// END inlay_map adapted
// BEGIN inlay_map adapted L2
// The same transform and coordinate conventions also apply to the other display layers.
// END inlay_map adapted
// BEGIN inlay_map adapted L3
// This module documents conventions shared with those other layers.
// END inlay_map adapted
// BEGIN inlay_map adapted L4
// The following paragraph describes the two owning state containers.
// END inlay_map adapted
// BEGIN inlay_map adapted L5
// InlayMap maintains an ordered []Inlay array and its current immutable InlaySnapshot.
// END inlay_map adapted
// BEGIN inlay_map adapted L6
// InlaySnapshot retains an Arc to an ordered TransformTree; the current SumTree adapter uses an array.
// END inlay_map adapted
// BEGIN inlay_map adapted L32
// InlayMap decides where the inlays are displayed.
// END inlay_map adapted
// BEGIN inlay_map adapted L33
// The display-map overview supplies the broader layer composition.
// END inlay_map adapted
// BEGIN inlay_map adapted L34
// See the upstream display_map documentation for that layer composition.
// END inlay_map adapted
pub fn new_inlay_map(buffer BufferSnapshot) (InlayMap, InlaySnapshot) {
	summary := buffer.text_summary()
	snapshot := InlaySnapshot{
		buffer: buffer
		tree:   arc.new(TransformTree{ items: [Transform{ isomorphic: summary }] })
	}
	return InlayMap{ snapshot: snapshot.clone() }, snapshot
}

pub fn (mut inlay_map InlayMap) sync(buffer BufferSnapshot, edits []BufferEdit) (InlaySnapshot, []InlayEdit) {
	return sync_map(mut inlay_map, buffer, edits)
}

// BEGIN inlay_map adapted L605
// With no current or previous inlays, rebuilding one isomorphic transform is the passthrough fast path.
// END inlay_map adapted
// BEGIN inlay_map adapted L606
// Forward the unchanged buffer edit coordinates as InlayEdit values.
// END inlay_map adapted
// BEGIN inlay_map adapted L643
// Remove all old transforms and inlays contained in the edit.
// END inlay_map adapted
// BEGIN inlay_map adapted L648
// Push the unchanged prefix from the replacement buffer snapshot.
// END inlay_map adapted
// BEGIN inlay_map adapted L686
// Append the remaining buffer text after the edit's last inserted inlay.
// END inlay_map adapted
// BEGIN inlay_map adapted L698
// The current isomorphic remainder can be reused when the next edit does not intersect it.
// END inlay_map adapted
// BEGIN inlay_map adapted L699
// Append that remainder and advance the old transform cursor.
// END inlay_map adapted
fn sync_map(mut inlay_map InlayMap, buffer BufferSnapshot, edits []BufferEdit) (InlaySnapshot, []InlayEdit) {
	mut buffer_edits := edits.clone()
	if buffer_edits.len == 0 && inlay_map.snapshot.buffer.data().trailing_excerpt_update_count != buffer.data().trailing_excerpt_update_count {
		buffer_edits << BufferEdit{
			old: OffsetRange{inlay_map.snapshot.buffer.len(), inlay_map.snapshot.buffer.len()}
			new: OffsetRange{buffer.len(), buffer.len()}
		}
	}
	if buffer_edits.len == 0 {
		old := inlay_map.snapshot.buffer.data()
		updated := buffer.data()
		mut version := inlay_map.snapshot.version
		if old.edit_count != updated.edit_count || old.non_text_state_update_count != updated.non_text_state_update_count || old.trailing_excerpt_update_count != updated.trailing_excerpt_update_count {
			version++
		}
		tree := inlay_map.snapshot.tree.clone()
		inlay_map.snapshot = InlaySnapshot{ buffer: buffer, tree: tree, version: version }
		return inlay_map.snapshot.clone(), []InlayEdit{}
	}
	if inlay_map.inlays.len == 0 && !inlay_map.snapshot.tree.get().summary().has_inlays() {
		// Without inlays the inlay_map is a passthrough: retain one isomorphic transform
		// and forward the buffer edits without changing their coordinate values.
		mut transforms := []Transform{}
		push_isomorphic(mut transforms, buffer.text_summary())
		if transforms.len == 0 { transforms << Transform{} }
		mut inlay_edits := []InlayEdit{}
		for edit in buffer_edits {
			push_edit(mut inlay_edits, InlayEdit{
				old: InlayRange{InlayOffset{edit.old.start}, InlayOffset{edit.old.end}}
				new: InlayRange{InlayOffset{edit.new.start}, InlayOffset{edit.new.end}}
			})
		}
		version := inlay_map.snapshot.version + 1
		inlay_map.snapshot = InlaySnapshot{ buffer: buffer, tree: arc.new(TransformTree{ items: transforms }), version: version }
		inlay_map.snapshot.check_invariants()
		return inlay_map.snapshot.clone(), inlay_edits
	}
	mut transforms := []Transform{}
	mut inlay_edits := []InlayEdit{}
	// The old tree is retained while constructing its replacement. This is the
	// owning counterpart to Rust's scoped cursor borrow followed by drop(cursor).
	old_tree := inlay_map.snapshot.tree.clone()
	tree := old_tree.get()
	mut index := 0
	for edit_index, edit in buffer_edits {
		assert edit.old.start <= edit.old.end && edit.new.start <= edit.new.end
		seek_index := seek_input_offset(tree, edit.old.start, .left, index)
		for i in index .. seek_index { append_transform(mut transforms, &tree.items[i]) }
		index = seek_index
		if index < tree.items.len && !tree.items[index].is_inlay && tree.prefix(index + 1).input.len == edit.old.start {
			push_isomorphic(mut transforms, tree.items[index].isomorphic)
			index++
		}
		// Remove every old transform and inlay intersected by this edit.
		start_summary := tree.prefix(index)
		old_start := start_summary.output.len + edit.old.start - start_summary.input.len
		index = seek_input_offset(tree, edit.old.end, .right, 0)
		end_summary := tree.prefix(index)
		old_end := end_summary.output.len + edit.old.end - end_summary.input.len
		// Push the unchanged prefix in the new buffer's coordinate space.
		prefix_start := transforms_summary(&transforms).input.len
		push_isomorphic(mut transforms, buffer.text_summary_for_range(OffsetRange{prefix_start, edit.new.start}))
		new_start := transforms_summary(&transforms).output.len
		// lower_bound by resolved offset includes every inlay at new.start.
		mut start_ix := 0
		for start_ix < inlay_map.inlays.len && buffer.resolve(inlay_map.inlays[start_ix].position).offset < edit.new.start {
			start_ix++
		}
		for i in start_ix .. inlay_map.inlays.len {
			position := buffer.resolve(inlay_map.inlays[i].position)
			if !position.valid { continue }
			if position.offset > edit.new.end { break }
			inlay_prefix_start := transforms_summary(&transforms).input.len
			push_isomorphic(mut transforms, buffer.text_summary_for_range(OffsetRange{inlay_prefix_start, position.offset}))
			transforms << Transform{ is_inlay: true, inlay: inlay_map.inlays[i].clone() }
		}
		// Apply the remaining buffer text in this edit after its last inlay.
		transform_start := transforms_summary(&transforms).input.len
		push_isomorphic(mut transforms, buffer.text_summary_for_range(OffsetRange{transform_start, edit.new.end}))
		new_end := transforms_summary(&transforms).output.len
		push_edit(mut inlay_edits, InlayEdit{
			old: InlayRange{InlayOffset{old_start}, InlayOffset{old_end}}
			new: InlayRange{InlayOffset{new_start}, InlayOffset{new_end}}
		})
		// Reuse the remainder only when the next edit misses this transform.
		current_end := tree.prefix(min(index + 1, tree.items.len)).input.len
		if edit_index + 1 == buffer_edits.len || buffer_edits[edit_index + 1].old.start >= current_end {
			remainder_start := transforms_summary(&transforms).input.len
			remainder_end := edit.new.end + current_end - edit.old.end
			push_isomorphic(mut transforms, buffer.text_summary_for_range(OffsetRange{remainder_start, remainder_end}))
			index = min(index + 1, tree.items.len)
		}
	}
	for i in index .. tree.items.len { append_transform(mut transforms, &tree.items[i]) }
	if transforms.len == 0 { transforms << Transform{} }
	version := inlay_map.snapshot.version + 1
	inlay_map.snapshot = InlaySnapshot{ buffer: buffer, tree: arc.new(TransformTree{ items: transforms }), version: version }
	inlay_map.snapshot.check_invariants()
	return inlay_map.snapshot.clone(), inlay_edits
}

pub fn (mut inlay_map InlayMap) splice(to_remove &[]InlayId, to_insert []Inlay) (InlaySnapshot, []InlayEdit) {
	return splice_map(mut inlay_map, to_remove, to_insert)
}

// BEGIN inlay_map adapted L749
// Do not insert inlays whose text is empty.
// END inlay_map adapted
fn splice_map(mut inlay_map InlayMap, to_remove &[]InlayId, to_insert []Inlay) (InlaySnapshot, []InlayEdit) {
	mut edit_offsets := []int{}
	mut kept := []Inlay{}
	for inlay in inlay_map.inlays {
		if inlay.id in to_remove {
			edit_offsets << inlay_map.snapshot.buffer.resolve(inlay.position).offset
		} else {
			kept << inlay.clone()
		}
	}
	inlay_map.inlays = kept
	mut pending := to_insert.clone()
	for pending.len > 0 {
		inlay := pending.pop_left()
		// An empty inlay never creates a transform or changes the edit list.
		if inlay.text.len == 0 { continue }
		offset := inlay_map.snapshot.buffer.resolve(inlay.position).offset
		mut index := 0
		for index < inlay_map.inlays.len && anchor_compare(&inlay_map.snapshot.buffer, inlay_map.inlays[index].position, inlay.position) <= 0 {
			index++
		}
		inlay_map.inlays.insert(index, inlay)
		edit_offsets << offset
	}
	edit_offsets.sort()
	mut edits := []BufferEdit{}
	mut previous := -1
	for offset in edit_offsets {
		if offset == previous { continue }
		edits << BufferEdit{OffsetRange{offset, offset}, OffsetRange{offset, offset}}
		previous = offset
	}
	buffer := inlay_map.snapshot.buffer.clone()
	return sync_map(mut inlay_map, buffer, edits)
}

pub fn (inlay_map &InlayMap) current_inlays() []Inlay { return inlay_map.inlays.clone() }

pub fn (snapshot &InlaySnapshot) check_invariants() {
	tree := snapshot.tree.get()
	assert tree.summary().input == snapshot.buffer.text_summary()
	for i in 0 .. max(0, tree.items.len - 1) {
		assert tree.items[i].is_inlay || tree.items[i + 1].is_inlay, 'two adjacent isomorphic transforms'
	}
}
