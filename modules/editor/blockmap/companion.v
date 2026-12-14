// SPDX-License-Identifier: GPL-3.0-or-later
module blockmap

import modules.text.multibuffer

struct SpacerHeight {
	row    int
	height int
}

fn determine_spacer(ours &WrapSnapshot, theirs &WrapSnapshot, our_point multibuffer.Point, their_point multibuffer.Point, delta int, bias multibuffer.Bias) (int, ?SpacerHeight) {
	our_row := ours.make_wrap_point(our_point, bias).row
	their_row := theirs.make_wrap_point(their_point, bias).row
	next_delta := their_row - our_row
	if next_delta > delta {
		return next_delta, SpacerHeight{ row: our_row, height: next_delta - delta }
	}
	return next_delta, none
}

fn (block_map &BlockMap) spacer(value SpacerHeight, below bool) PlacedBlock {
	return PlacedBlock{
		placement: BlockPlacement[int]{ kind: if below { .below } else { .above }, first: value.row }
		block:     Block{ kind: .spacer, spacer_id: block_map.next_block_id.add(1), block_height: value.height, is_below: below }
	}
}

fn (block_map &BlockMap) spacer_blocks(ours &WrapSnapshot, theirs &WrapSnapshot, companion &Companion, display_map_id u64, start multibuffer.Point, end ?multibuffer.Point) []PlacedBlock {
	last_point := end or { ours.buffer.max_point() }
	mut patches := companion.convert_rows(companion.context_id, display_map_id, &theirs.buffer, &ours.buffer, multibuffer.PointRange{ start: start, end: last_point })
	if patches.len > 0 && end != none && last_point == ours.buffer.max_point() && patches.last().source_excerpt_range.start == patches.last().source_excerpt_range.end {
		patches.delete_last()
	}
	mut result := []PlacedBlock{}
	for excerpt in patches {
		mut points := []multibuffer.Point{}
		for row in excerpt.edited_range.start.row .. excerpt.edited_range.end.row + 1 {
			points << multibuffer.Point{ row: row }
		}
		if excerpt.edited_range.end.column > 0 { points << excerpt.edited_range.end }
		last_source_point := excerpt.edited_range.end
		if points.len == 0 { continue }
		first := points[0]
		first_edit := excerpt.edit_for_old_position(first)
		mut our_baseline := first
		mut their_baseline := first_edit.new.start
		// Calibrate row-count differences before this edit: earlier spacers have
		// already balanced them, and only additional divergence needs a spacer.
		if point_cmp(first_edit.old.start, first) < 0 {
			// Inside a hunk/group: use its two starting points as the baseline.
			our_baseline = first_edit.old.start
			their_baseline = first_edit.new.start
		} else if first.row > excerpt.source_excerpt_range.start.row {
			// Between groups: use the previous row and its mapped end.
			our_baseline = multibuffer.Point{ row: first.row - 1 }
			their_baseline = excerpt.edit_for_old_position(our_baseline).new.end
		}
		// At excerpt start there is no previous row; use the first mapped start.
		mut delta := theirs.make_wrap_point(point_min(their_baseline, excerpt.target_excerpt_range.end), .left).row - ours.make_wrap_point(our_baseline, .left).row
		mut index := 0
		for index < points.len {
			mut boundary := points[index]
			index++
			current := excerpt.edit_for_old_position(boundary)
			range := current.new
			if boundary.column > 0 {
				assert boundary == excerpt.source_excerpt_range.end
				break
			}
			if point_cmp(current.old.start, boundary) < 0 {
				for index < points.len {
					if point_cmp(excerpt.edit_for_old_position(points[index]).new.end, range.end) > 0 {
						break
					}
					boundary = points[index]
					index++
				}
				next_delta, spacer := determine_spacer(ours, theirs, boundary, point_min(range.end, excerpt.target_excerpt_range.end), delta, .left)
				delta = next_delta
				if value := spacer { result << block_map.spacer(value, false) }
				continue
			}
			start_delta, initial_spacer := determine_spacer(ours, theirs, boundary, point_min(range.start, excerpt.target_excerpt_range.end), delta, .left)
			delta = start_delta
			mut spacer_at_start := initial_spacer
			for index < points.len {
				if point_cmp(excerpt.edit_for_old_position(points[index]).new.end, range.end) > 0 {
					break
				}
				if value := spacer_at_start {
					result << block_map.spacer(value, false)
					spacer_at_start = none
				}
				boundary = points[index]
				index++
			}
			if boundary.column > 0 {
				assert boundary == excerpt.source_excerpt_range.end
				break
			}
			mut spacer_at_end := ?SpacerHeight(none)
			if boundary == excerpt.edit_for_old_position(boundary).old.end {
				end_delta, value := determine_spacer(ours, theirs, boundary, point_min(range.end, excerpt.target_excerpt_range.end), delta, .left)
				delta = end_delta
				spacer_at_end = value
			}
			if value := spacer_at_start {
				additional := if finish := spacer_at_end { finish.height } else { 0 }
				result << block_map.spacer(SpacerHeight{ row: value.row, height: value.height + additional }, false)
			} else if value := spacer_at_end {
				result << block_map.spacer(value, false)
			}
		}
		if last_source_point == excerpt.source_excerpt_range.end {
			_, spacer := determine_spacer(ours, theirs, last_source_point, excerpt.target_excerpt_range.end, delta, .right)
			if value := spacer { result << block_map.spacer(value, true) }
		}
	}
	return result
}

pub fn balancing_block(properties &BlockProperties, ours &multibuffer.MultiBufferSnapshot, theirs &multibuffer.MultiBufferSnapshot, display_map_id u64, companion &Companion) ?BlockProperties {
	anchor := properties.placement.first
	point := anchor.to_point(ours)
	range := companion.convert_to(companion.context_id, display_map_id, ours, theirs, point)
	their_anchor := theirs.anchor_at(theirs.point_to_offset(range.start), anchor.bias())
	kind := match properties.placement.kind {
		.above { PlacementKind.above }
		.below {
			if range.start == range.end { PlacementKind.above } else { PlacementKind.below }
		}
		// Near and replacement blocks are not supported for balancing.
		.near, .replace { return none }
	}
	return BlockProperties{
		placement: BlockPlacement[multibuffer.Anchor]{ kind: kind, first: their_anchor }
		height:    properties.height
		style:     .spacer
		render:    new_renderer(RenderResource{ callback: spacer_renderer })
		priority:  properties.priority
	}
}
