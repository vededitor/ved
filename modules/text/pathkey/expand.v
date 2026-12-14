// SPDX-License-Identifier: GPL-3.0-or-later
module pathkey

fn ordered_excerpt_anchors(model &MultiBuffer, anchors &[]Anchor) []Anchor {
	mut sorted_anchors := []Anchor{}
	for anchor in anchors { if anchor.kind == .excerpt { sorted_anchors << anchor } }
	// Resolve path order through the snapshot's insertion-indexed path table.
	sorted_anchors.sort_with_compare(fn [model] (a &Anchor, b &Anchor) int {
		assert a.path >= 0 && a.path < model.path_keys.len && b.path >= 0 && b.path < model.path_keys.len
		order := model.path_keys[a.path].compare(&model.path_keys[b.path])
		if order != 0 { return order }
		if a.text.buffer_id < b.text.buffer_id { return -1 }
		if a.text.buffer_id > b.text.buffer_id { return 1 }
		state := model.buffers[a.text.buffer_id] or { return 0 }
		if !state.path.equals(&model.path_keys[a.path]) {
			drop_owned(state)
			return 0
		}
		result := state.snapshot.get().compare_anchors(a.text, b.text)
		drop_owned(state)
		return result
	})
	return sorted_anchors
}

pub fn (mut model MultiBuffer) expand_excerpts(anchors []Anchor, line_count u32, direction ExpandExcerptDirection) {
	if line_count == 0 {
		drop_owned(anchors)
		return
	}
	sorted_anchors := ordered_excerpt_anchors(&model, &anchors)
	drop_owned(anchors)
	if sorted_anchors.len == 0 {
		drop_owned(sorted_anchors)
		return
	}
	old := model.excerpts.clone()
	mut next := 0
	for next < sorted_anchors.len {
		index := sorted_anchors[next].path
		assert index >= 0 && index < model.path_keys.len
		path := model.path_keys[index].clone()
		mut group_end := next + 1
		for group_end < sorted_anchors.len && sorted_anchors[group_end].path == index {
			group_end++
		}
		mut ranges := []ExcerptRange[Point]{}
		mut buffer_id := ?u64(none)
		for excerpt in &old {
			if !excerpt.path_key.equals(&path) { continue }
			state := model.buffers[excerpt.buffer_id] or { continue }
			snapshot := state.snapshot.get()
			buffer_id = excerpt.buffer_id
			mut range := point_range(snapshot, excerpt.range)
			mut needs_expand := false
			for next < group_end {
				anchor := sorted_anchors[next].text
				if snapshot.compare_anchors(excerpt.range.context.start, anchor) > 0
					|| snapshot.compare_anchors(excerpt.range.context.end, anchor) < 0 {
					break
				}
				needs_expand = true
				next++
			}
			if needs_expand {
				if direction in [.up, .up_and_down] {
					range.context.start.row = sat_sub(range.context.start.row, line_count)
					range.context.start.column = 0
				}
				if direction in [.down, .up_and_down] {
					range.context.end.row = u32_min(range.context.end.row + line_count, snapshot.max_point().row)
					range.context.end.column = snapshot.line_len(range.context.end.row)
				}
			}
			ranges << range
			drop_owned(state)
		}
		ranges.sort_with_compare(fn (a &ExcerptRange[Point], b &ExcerptRange[Point]) int {
			return a.context.start.compare(b.context.start)
		})
		if id := buffer_id {
			state := model.buffers[id] or { panic('excerpt buffer is missing') }
			buffer := state.snapshot.clone()
			snapshot := buffer.get()
			model.set_excerpt_ranges_for_path(path, buffer.clone(), snapshot, ranges)
			drop_owned(buffer)
			drop_owned(state)
		} else {
			drop_owned(path)
			drop_owned(ranges)
		}
		next = group_end
	}
	drop_owned(old)
	drop_owned(sorted_anchors)
}
