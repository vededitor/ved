// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import math

struct DisplayOutline implements IClone {
mut:
	start   DisplayPoint
	end     DisplayPoint
	outline Outline
}

fn contents_point_cmp(a DisplayPoint, b DisplayPoint) int {
	if a.row != b.row { return if a.row < b.row { -1 } else { 1 } }
	return if a.column == b.column {
		0
	} else if a.column < b.column {
		-1
	} else {
		1
	}
}

fn contents_point_distance(a DisplayPoint, b DisplayPoint) DisplayPoint {
	start := if contents_point_cmp(a, b) <= 0 { a } else { b }
	end := if contents_point_cmp(a, b) <= 0 { b } else { a }
	return if start.row == end.row {
		DisplayPoint{ row: 0, column: end.column - start.column }
	} else {
		DisplayPoint{ row: end.row - start.row, column: end.column }
	}
}

fn contents_point_add(a DisplayPoint, b DisplayPoint) DisplayPoint {
	return if b.row == 0 {
		DisplayPoint{ row: a.row, column: a.column + b.column }
	} else {
		DisplayPoint{ row: a.row + b.row, column: b.column }
	}
}

fn contents_point_in_range(point DisplayPoint, start DisplayPoint, end DisplayPoint, inclusive bool) bool {
	return contents_point_cmp(start, point) <= 0 && if inclusive {
		contents_point_cmp(point, end) <= 0
	} else {
		contents_point_cmp(point, end) < 0
	}
}

pub fn (panel &OutlinePanel) location_for_editor_selection(editor_id u64, mut window Window, mut cx OutlineContext) ?PanelEntry {
	editor := cx.editor(editor_id) or { return none }
	anchor := editor.buffer.anchor_to_buffer_anchor(editor.newest_selection) or { return none }
	point := editor.selection_display_point
	if editor.folded_buffers[anchor.buffer_id] {
		for entry in panel.fs_entries {
			if id := entry.buffer_id() {
				if id == anchor.buffer_id { return PanelEntry{ kind: .fs, fs: entry.clone() } }
			}
		}
		return none
	}
	if panel.mode.kind == .search {
		mut closest := ?AnchorRange(none)
		mut distance := DisplayPoint{}
		for index := panel.mode.search.matches.len - 1; index >= 0; index-- {
			found := panel.mode.search.matches[index]
			start := editor.display_point(found.range.start) or { continue }
			end := editor.display_point(found.range.end) or { continue }
			candidate_distance := contents_point_add(contents_point_distance(point, start), contents_point_distance(point, end))
			if closest == none || contents_point_cmp(candidate_distance, distance) < 0 {
				closest = found.range
				distance = candidate_distance
			}
		}
		if range := closest {
			for cached in panel.cached_entries {
				if cached.entry.kind == .search && cached.entry.search.match_range == range {
					return cached.entry.clone()
				}
			}
		}
		return none
	}
	return panel.outline_location(anchor, &editor.buffer, &editor, point, &cx)
}

pub fn (panel &OutlinePanel) outline_location(selection_anchor Anchor, multi_buffer &MultiBufferSnapshot, editor &EditorSnapshot, selection_point DisplayPoint, cx &OutlineContext) ?PanelEntry {
	buffer_snapshot := ContentsBufferOption{ value: multi_buffer.buffer_for_id(selection_anchor.buffer_id) }
	mut excerpt_ranges := []RankedAnchorRange{}
	if snapshot := buffer_snapshot.get() {
		for excerpt in multi_buffer.excerpts {
			if excerpt.context.start.buffer_id != selection_anchor.buffer_id { continue }
			start := snapshot.anchor_position(excerpt.context.start) or { return none }
			end := snapshot.anchor_position(excerpt.context.end) or { return none }
			excerpt_ranges << RankedAnchorRange{ range: excerpt.context, start: start.order, end: end.order }
		}
		excerpt_ranges.sort(a.start < b.start)
		mut maximum_end := ?int(none)
		mut end_anchor := Anchor{}
		for i in 0 .. excerpt_ranges.len {
			if previous := maximum_end {
				if excerpt_ranges[i].end < previous {
					excerpt_ranges[i].end = previous
					excerpt_ranges[i].range.end = end_anchor
				}
			}
			maximum_end = excerpt_ranges[i].end
			end_anchor = excerpt_ranges[i].range.end
		}
	}
	mut excerpt_outlines := []DisplayOutline{}
	if buffer := panel.buffer_outlines(selection_anchor.buffer_id) {
		if snapshot := buffer_snapshot.get() {
			for outline in buffer.iter_outlines() {
				first := snapshot.anchor_position(outline.range.start) or { continue }
				last := snapshot.anchor_position(outline.range.end) or { continue }
				start := math.min(first.order, last.order)
				end := math.max(first.order, last.order)
				mut left := 0
				mut right := excerpt_ranges.len
				for left < right {
					middle := (left + right) / 2
					if excerpt_ranges[middle].start <= start {
						left = middle + 1
					} else {
						right = middle
					}
				}
				if left == 0 || excerpt_ranges[left - 1].end < end { continue }
				range := multi_buffer.anchor_range_in_buffer(outline.range) or { continue }
				start_point := editor.display_point(range.start) or { continue }
				end_point := editor.display_point(range.end) or { continue }
				excerpt_outlines << DisplayOutline{ start: start_point, end: end_point, outline: outline.clone() }
			}
		}
	}
	mut matching := []int{}
	mut children := map[int][]int{}
	mut parents := []int{}
	for i, item in excerpt_outlines {
		if contents_point_in_range(selection_point, item.start, item.end, true) || (item.start.row <= selection_point.row && selection_point.row <= item.end.row) {
			matching << i
		}
		for parents.len > 0 {
			parent := excerpt_outlines[parents.last()].clone()
			if parent.outline.depth >= item.outline.depth || !contents_point_in_range(item.start, parent.start, parent.end, false) {
				parents.pop()
			} else {
				break
			}
		}
		if parents.len > 0 {
			parent := parents.last()
			mut values := if existing := contents_int_value(&children, parent) {
				existing.clone()
			} else {
				[]int{}
			}
			values << i
			children[parent] = values.clone()
		}
		parents << i
	}
	mut chosen := -1
	for index in matching {
		mut eligible := true
		if direct_children := contents_int_value(&children, index) {
			for child in direct_children {
				if contents_point_cmp(excerpt_outlines[child].start, selection_point) <= 0 {
					eligible = false
					break
				}
			}
		}
		if !eligible { continue }
		candidate := excerpt_outlines[index].clone()
		current := if chosen >= 0 { excerpt_outlines[chosen].clone() } else { DisplayOutline{} }
		if chosen < 0 || contents_outline_precedes(&candidate, &current, selection_point) {
			chosen = index
		}
	}
	if chosen >= 0 {
		return PanelEntry{ kind: .outline, outline: OutlineEntry{ kind: .outline, outline: excerpt_outlines[chosen].outline.clone() } }
	}
	for index := panel.cached_entries.len - 1; index >= 0; index-- {
		cached := panel.cached_entries[index].clone()
		if cached.entry.kind == .outline && cached.entry.outline.kind == .excerpt {
			excerpt := cached.entry.outline.excerpt
			if excerpt.context.start.buffer_id == selection_anchor.buffer_id {
				if snapshot := panel.buffer_snapshot_for_id(selection_anchor.buffer_id, cx) {
					if contents_excerpt_contains(excerpt, selection_anchor, &snapshot) {
						return cached.entry.clone()
					}
				}
			}
		} else if cached.entry.kind == .fs {
			if id := cached.entry.fs.buffer_id() {
				if id != selection_anchor.buffer_id { continue }
				if snapshot := panel.buffer_snapshot_for_id(id, cx) {
					excerpts := if cached.entry.fs.kind == .file {
						cached.entry.fs.file.excerpts.clone()
					} else {
						cached.entry.fs.external_file.excerpts.clone()
					}
					for excerpt in excerpts {
						if contents_excerpt_contains(excerpt, selection_anchor, &snapshot) {
							return cached.entry.clone()
						}
					}
				}
			}
		}
	}
	return none
}

fn contents_outline_precedes(candidate &DisplayOutline, current &DisplayOutline, point DisplayPoint) bool {
	// Prefer an item that starts exactly at the cursor over a deeper item whose
	// range merely reaches that row. Then prefer depth and the two distances.
	candidate_not_start := contents_point_cmp(candidate.start, point) != 0
	current_not_start := contents_point_cmp(current.start, point) != 0
	if candidate_not_start != current_not_start { return !candidate_not_start }
	if candidate.outline.depth != current.outline.depth {
		return candidate.outline.depth > current.outline.depth
	}
	start_compare := contents_point_cmp(contents_point_distance(candidate.start, point), contents_point_distance(current.start, point))
	if start_compare != 0 { return start_compare < 0 }
	return contents_point_cmp(contents_point_distance(candidate.end, point), contents_point_distance(current.end, point)) < 0
}

fn contents_excerpt_contains(excerpt ExcerptRange, anchor Anchor, snapshot &BufferSnapshot) bool {
	start := snapshot.cmp_anchors(excerpt.context.start, anchor) or { return false }
	end := snapshot.cmp_anchors(anchor, excerpt.context.end) or { return false }
	return start <= 0 && end <= 0
}

pub fn (panel &OutlinePanel) cached_entry_for_selection(selected &PanelEntry) ?CachedSelection {
	for index, cached in panel.cached_entries {
		if cached.entry.equals(selected) {
			return CachedSelection{ index: index, entry: cached.clone() }
		}
	}
	mut worktree_id := u64(0)
	mut path := ''
	mut first_buffer_id := u64(0)
	if selected.kind == .fs && selected.fs.kind == .directory {
		worktree_id = selected.fs.directory.worktree_id
		path = selected.fs.directory.entry.path.clone()
		first_buffer_id = selected.fs.directory.first_buffer_id
	} else if selected.kind == .folded_dirs && selected.folded.entries.len > 0 {
		worktree_id = selected.folded.worktree_id
		path = selected.folded.entries.last().path.clone()
		first_buffer_id = selected.folded.first_buffer_id
	} else {
		return none
	}
	mut first_section := ?u64(none)
	mut current_section := ?u64(none)
	mut selected_section := ?u64(none)
	for entry in panel.fs_entries {
		if entry.kind == .directory && entry.directory.worktree_id == worktree_id && entry.directory.entry.path == path {
			if first_section == none { first_section = entry.directory.first_buffer_id }
			current_section = entry.directory.first_buffer_id
		} else if entry.kind == .file && entry.file.buffer_id == first_buffer_id && entry.file.worktree_id == worktree_id {
			if parent := contents_parent(entry.file.entry.path) {
				if contents_starts_with(parent, path.clone()) {
					selected_section = current_section
					break
				}
			}
		}
	}
	section := selected_section or { first_section or { return none } }
	for index, cached in panel.cached_entries {
		entry := cached.entry.clone()
		if entry.kind == .fs && entry.fs.kind == .directory {
			if entry.fs.directory.worktree_id == worktree_id && entry.fs.directory.first_buffer_id == section && entry.fs.directory.entry.path == path {
				return CachedSelection{ index: index, entry: cached.clone() }
			}
		} else if entry.kind == .folded_dirs && entry.folded.worktree_id == worktree_id && entry.folded.first_buffer_id == section {
			for directory in entry.folded.entries {
				if directory.path == path {
					return CachedSelection{ index: index, entry: cached.clone() }
				}
			}
		}
	}
	return none
}
