// SPDX-License-Identifier: GPL-3.0-or-later
module pathkey

import sync.arc

pub fn (model &MultiBuffer) location_for_path(path &PathKey) ?Anchor {
	for excerpt in &model.excerpts {
		if excerpt.path_key.equals(path) {
			if state := model.buffers[excerpt.buffer_id] {
				return Anchor{ path: state.path_index, text: excerpt.range.context.start }
			}
			return none
		}
	}
	return none
}

pub fn (mut model MultiBuffer) set_excerpts_for_buffer(buffer arc.Arc[BufferSnapshot], ranges []Range[Point], context_line_count u32) bool {
	current := model.read_buffer(&buffer)
	path := for_buffer(&current)
	drop_owned(current)
	return model.set_excerpts_for_path(path, buffer, ranges, context_line_count)
}

// Sets excerpts and returns true if at least one new excerpt was added.
// Existing excerpts for this buffer or path are replaced by the provided ranges.
pub fn (mut model MultiBuffer) set_excerpts_for_path(path PathKey, buffer arc.Arc[BufferSnapshot], ranges []Range[Point], context_line_count u32) bool {
	current_buffer := model.read_buffer(&buffer)
	snapshot := current_buffer.get()
	expanded := build_excerpt_ranges(&ranges, context_line_count, snapshot)
	merged := merge_excerpt_ranges(&expanded)
	inserted, _ := model.set_merged_excerpt_ranges_for_path(path, buffer.clone(), snapshot, merged)
	drop_owned(buffer)
	drop_owned(current_buffer)
	drop_owned(expanded)
	drop_owned(ranges)
	return inserted
}

// Like set_excerpts_for_path, but expands ranges over overlapping existing
// excerpts for the same buffer/path. Discard existing nonoverlapping excerpts.
pub fn (mut model MultiBuffer) update_excerpts_for_path(path PathKey, buffer arc.Arc[BufferSnapshot], ranges []Range[Point], context_line_count u32) bool {
	current_buffer := model.read_buffer(&buffer)
	snapshot := current_buffer.get()
	expanded := build_excerpt_ranges(&ranges, context_line_count, snapshot)
	merged := model.merge_new_with_existing_excerpt_ranges(&path, snapshot, expanded)
	inserted, _ := model.set_merged_excerpt_ranges_for_path(path, buffer.clone(), snapshot, merged.ranges)
	drop_owned(buffer)
	drop_owned(current_buffer)
	drop_owned(ranges)
	return inserted
}

pub fn (model &MultiBuffer) merge_new_with_existing_excerpt_ranges(path &PathKey, snapshot &BufferSnapshot, incoming []ExcerptRange[Point]) PointRanges {
	mut ranges := incoming.clone()
	if state := model.buffers[snapshot.id] {
		if state.path.equals(path) {
			ranges.sort_with_compare(fn (a &ExcerptRange[Point], b &ExcerptRange[Point]) int {
				return a.context.start.compare(b.context.start)
			})
			mut combined := []ExcerptRange[Point]{}
			mut next := 0
			for existing in &model.excerpts {
				if existing.buffer_id != snapshot.id { continue }
				converted := point_range(snapshot, existing.range)
				for next < ranges.len && ranges[next].context.end.compare(converted.context.start) < 0 {
					combined << ranges[next]
					next++
				}
				if next < ranges.len && ranges[next].context.start.compare(converted.context.end) <= 0 {
					combined << converted
				}
			}
			for next < ranges.len {
				combined << ranges[next]
				next++
			}
			ranges = combined.clone()
			drop_owned(combined)
		}
	}
	ranges.sort_with_compare(fn (a &ExcerptRange[Point], b &ExcerptRange[Point]) int {
		return a.context.start.compare(b.context.start)
	})
	result := PointRanges{ ranges: merge_excerpt_ranges(&ranges) }
	drop_owned(incoming)
	drop_owned(ranges)
	return result
}

pub fn (mut model MultiBuffer) set_excerpt_ranges_for_path(path PathKey, buffer arc.Arc[BufferSnapshot], snapshot &BufferSnapshot, ranges []ExcerptRange[Point]) bool {
	merged := merge_excerpt_ranges(&ranges)
	inserted, _ := model.set_merged_excerpt_ranges_for_path(path, buffer, snapshot, merged)
	drop_owned(ranges)
	return inserted
}

// Sets excerpts and returns true if at least one new excerpt was added.
pub fn (mut model MultiBuffer) set_merged_excerpt_ranges_for_path[T](path PathKey, buffer arc.Arc[BufferSnapshot], snapshot &BufferSnapshot, ranges []ExcerptRange[T]) (bool, int) {
	mut anchors := []ExcerptRange[TextAnchor]{cap: ranges.len}
	for range in ranges { anchors << anchored_range(snapshot, range) }
	current_buffer := model.read_buffer(&buffer)
	current := current_buffer.get()
	inserted := model.update_path_excerpts(path.clone(), current_buffer.clone(), current, &anchors)
	index := model.get_or_create_path_key_index(&path)
	drop_owned(path)
	drop_owned(buffer)
	drop_owned(current_buffer)
	drop_owned(anchors)
	drop_owned(ranges)
	return inserted, index
}

pub fn (mut model MultiBuffer) get_or_create_path_key_index(path &PathKey) int {
	for i, existing in &model.path_keys { if existing.equals(path) { return i } }
	model.path_keys << path.clone()
	return model.path_keys.len - 1
}
