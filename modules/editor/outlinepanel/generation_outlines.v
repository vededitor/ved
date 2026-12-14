// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

struct RankedAnchor {
	anchor Anchor
	order  int
}

struct RankedAnchorRange {
mut:
	range AnchorRange
	start int
	end   int
}

fn rank_for_order(coordinates &[]RankedAnchor, order int) int {
	mut left := 0
	mut right := coordinates.len
	for left < right {
		middle := (left + right) / 2
		if coordinates[middle].order < order { left = middle + 1 } else { right = middle }
	}
	return left
}

pub fn (mut panel OutlinePanel) add_buffer_entries(mut state GenerationState, buffer_id u64, parent_depth int, track_matches bool, is_singleton bool, has_query bool, cx &OutlineContext) ! {
	buffer := panel.buffer_outlines(buffer_id) or { return }
	buffer_snapshot := ContentsBufferOption{ value: panel.buffer_snapshot_for_id(buffer_id, cx) }
	mut excerpts := []ExcerptOutlines{}
	mut expanded_count := 0
	for excerpt in buffer.excerpts {
		expanded := is_singleton || has_query || !panel.is_collapsed(CollapsedEntry{ kind: .excerpt, excerpt: excerpt })
		if expanded { expanded_count++ }
		excerpts << ExcerptOutlines{ excerpt: excerpt, expanded: expanded }
	}
	if expanded_count > 0 {
		mut children := if existing := (&panel).outline_children_cache[buffer_id] {
			existing.clone()
		} else {
			map[string]bool{}
		}
		outlines := buffer.iter_outlines()
		if snapshot := buffer_snapshot.get() {
			if expanded_count > 1 && outlines.len > 0 {
				mut coordinates := []RankedAnchor{}
				for outline in outlines {
					coordinates << RankedAnchor{ anchor: outline.range.start, order: snapshot.anchor_position(outline.range.start)!.order }
					coordinates << RankedAnchor{ anchor: outline.range.end, order: snapshot.anchor_position(outline.range.end)!.order }
				}
				for excerpt in excerpts {
					if !excerpt.expanded { continue }
					coordinates << RankedAnchor{ anchor: excerpt.excerpt.context.start, order: snapshot.anchor_position(excerpt.excerpt.context.start)!.order }
					coordinates << RankedAnchor{ anchor: excerpt.excerpt.context.end, order: snapshot.anchor_position(excerpt.excerpt.context.end)!.order }
				}
				coordinates.sort(a.order < b.order)
				mut unique := []RankedAnchor{}
				for coordinate in coordinates {
					if unique.len == 0 || unique.last().order != coordinate.order {
						unique << coordinate
					}
				}
				mut indexed := []IndexedOutline{}
				for outline in outlines {
					indexed << IndexedOutline{
						outline:      outline.clone()
						ranked_range: OffsetRange{ start: rank_for_order(&unique, snapshot.anchor_position(outline.range.start)!.order), end: rank_for_order(&unique, snapshot.anchor_position(outline.range.end)!.order) }
						collapsed:    panel.is_collapsed(CollapsedEntry{ kind: .outline, range: outline.range })
					}
				}
				for index in 0 .. excerpts.len {
					if !excerpts[index].expanded { continue }
					current_excerpt := excerpts[index].clone()
					excerpts[index].ranked_range = OffsetRange{ start: rank_for_order(&unique, snapshot.anchor_position(current_excerpt.excerpt.context.start)!.order), end: rank_for_order(&unique, snapshot.anchor_position(current_excerpt.excerpt.context.end)!.order) }
				}
				BufferOutlines.assign_outline_cache_owners(&indexed, mut excerpts)
				if BufferOutlines.outlines_are_well_formed(&indexed) {
					BufferOutlines.collect_nested_outlines(&indexed, mut excerpts, mut children)
				} else {
					BufferOutlines.collect_overlapping_outlines(&indexed, mut excerpts, mut children)
				}
			} else {
				panel.collect_single_excerpt_outlines(&outlines, mut excerpts, &buffer_snapshot, mut children)!
			}
		} else {
			panel.collect_single_excerpt_outlines(&outlines, mut excerpts, &buffer_snapshot, mut children)!
		}
		panel.outline_children_cache[buffer_id] = children.clone()
	}
	for excerpt in excerpts {
		excerpt_depth := parent_depth + 1
		panel.push_entry(mut state, track_matches, PanelEntry{ kind: .outline, outline: OutlineEntry{ kind: .excerpt, excerpt: excerpt.excerpt } }, excerpt_depth, cx)
		mut base_depth := excerpt_depth + 1
		if is_singleton {
			state.clear()
			base_depth = 0
		}
		for outline in excerpt.visible {
			panel.push_entry(mut state, track_matches, PanelEntry{ kind: .outline, outline: OutlineEntry{ kind: .outline, outline: outline.clone() } }, base_depth + outline.depth, cx)
		}
	}
}

fn (panel &OutlinePanel) collect_single_excerpt_outlines(outlines &[]Outline, mut excerpts []ExcerptOutlines, snapshot &ContentsBufferOption, mut children map[string]bool) ! {
	for index in 0 .. excerpts.len {
		if !excerpts[index].expanded { continue }
		current_excerpt := excerpts[index].clone()
		mut matches := []Outline{}
		for outline in outlines {
			if !contents_outline_overlaps(snapshot, outline.range, current_excerpt.excerpt.context)! {
				continue
			}
			matches << outline.clone()
		}
		mut collapsed_index := -1
		for outline_index, outline in matches {
			children[outline_child_key(outline.range, outline.depth)] = outline_index + 1 < matches.len && matches[outline_index + 1].depth > outline.depth
			if collapsed_index >= 0 {
				ancestor := matches[collapsed_index].clone()
				if contents_outline_hidden(snapshot, &outline, &ancestor)! { continue }
			}
			excerpts[index].visible << outline.clone()
			collapsed_index = if panel.is_collapsed(CollapsedEntry{ kind: .outline, range: outline.range }) {
				outline_index
			} else {
				-1
			}
		}
	}
}

fn contents_outline_overlaps(snapshot &ContentsBufferOption, outline AnchorRange, excerpt AnchorRange) !bool {
	if source := snapshot.value {
		return source.cmp_anchors(outline.start, excerpt.end)! <= 0 && source.cmp_anchors(outline.end, excerpt.start)! >= 0
	}
	return true
}

fn contents_outline_hidden(snapshot &ContentsBufferOption, outline &Outline, ancestor &Outline) !bool {
	if source := snapshot.value {
		return outline.depth > ancestor.depth && source.cmp_anchors(outline.range.start, ancestor.range.start)! >= 0 && source.cmp_anchors(outline.range.start, ancestor.range.end)! < 0
	}
	return false
}

pub fn (panel &OutlinePanel) add_search_entries(mut state GenerationState, search &SearchPrecomputed, parent_entry &FsEntry, parent_depth int, track_matches bool, is_singleton bool, cx &OutlineContext) ! {
	if panel.mode.kind != .search { return }
	buffer_id := parent_entry.buffer_id() or { return }
	if search.folded_buffers[buffer_id] { return }
	matches := search.matches_by_buffer[buffer_id] or { return }
	excerpts := if parent_entry.kind == .file {
		parent_entry.file.excerpts.clone()
	} else {
		parent_entry.external_file.excerpts.clone()
	}
	mut ranges := []RankedAnchorRange{}
	for excerpt in excerpts {
		start := search.multi_buffer_snapshot.anchor_in_buffer(excerpt.context.start) or { continue }
		end := search.multi_buffer_snapshot.anchor_in_buffer(excerpt.context.end) or { continue }
		ranges << RankedAnchorRange{ range: AnchorRange{ start: start, end: end }, start: search.multi_buffer_snapshot.anchor_position(start)!.order, end: search.multi_buffer_snapshot.anchor_position(end)!.order }
	}
	ranges.sort(a.start < b.start)
	mut maximum_end := ?int(none)
	mut maximum_anchor := Anchor{}
	for i in 0 .. ranges.len {
		if previous := maximum_end {
			if ranges[i].end < previous {
				ranges[i].end = previous
				ranges[i].range.end = maximum_anchor
			}
		}
		maximum_end = ranges[i].end
		maximum_anchor = ranges[i].range.end
	}
	depth := if is_singleton { 0 } else { parent_depth + 1 }
	for found in matches {
		start := search.multi_buffer_snapshot.anchor_position(found.range.start)!.order
		end := search.multi_buffer_snapshot.anchor_position(found.range.end)!.order
		mut left := 0
		mut right := ranges.len
		for left < right {
			middle := (left + right) / 2
			if ranges[middle].start <= end { left = middle + 1 } else { right = middle }
		}
		if left == 0 || ranges[left - 1].end < start { continue }
		panel.push_entry(mut state, track_matches, PanelEntry{ kind: .search, search: SearchEntry{ match_range: found.range, kind: panel.mode.search.kind, render_data_id: found.render_data_id } }, depth, cx)
	}
}
