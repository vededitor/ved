// SPDX-License-Identifier: GPL-3.0-or-later
module editablecontext

import math

pub fn anchor_range_for_row_range(snapshot &BufferSnapshot, rows RowRange) ?AnchorRange {
	maximum := snapshot.max_point()
	if rows.start >= rows.end || rows.start > maximum.row { return none }
	end := if rows.end > maximum.row { maximum } else { Point{ row: rows.end } }
	return AnchorRange{ start: snapshot.anchor_before(Point{ row: rows.start }), end: snapshot.anchor_after(end) }
}

pub fn full_file_anchor_range(snapshot &BufferSnapshot) AnchorRange {
	return AnchorRange{ start: snapshot.anchor_before(Point{}), end: snapshot.anchor_after(snapshot.max_point()) }
}

pub fn expanded_anchor_range(snapshot &BufferSnapshot, range AnchorRange, count u32) AnchorRange {
	start := snapshot.resolve(range.start)
	end := snapshot.resolve(range.end)
	start_row := snap_start_row_to_block_boundary(snapshot, saturating_sub(start.row, count), start.row)
	end_row := snap_end_row_to_block_boundary(snapshot, math.min(saturating_add(end.row, count), snapshot.max_point().row), end.row)
	return AnchorRange{ start: snapshot.anchor_before(Point{ row: start_row }), end: snapshot.anchor_after(Point{ row: end_row, column: snapshot.line_len(end_row) }) }
}

pub fn snap_start_row_to_block_boundary(snapshot &BufferSnapshot, row u32, core_row u32) u32 {
	limit := math.min(math.min(core_row, saturating_add(row, boundary_snap_line_count)), snapshot.max_point().row)
	mut first_good := ?u32(none)
	mut candidate := row
	for candidate <= limit {
		if !snapshot.is_line_blank(candidate) {
			line := trim_rust_space(line_text(snapshot, candidate))
			if is_good_block_start(&line) {
				if candidate > 0 && snapshot.is_line_blank(candidate - 1) { return candidate }
				if first_good == none { first_good = candidate }
			}
		}
		if candidate == ~u32(0) { break }
		candidate++
	}
	return first_good or { row }
}

pub fn snap_end_row_to_block_boundary(snapshot &BufferSnapshot, requested_row u32, core_row u32) u32 {
	maximum := snapshot.max_point().row
	row := math.min(requested_row, maximum)
	if row == maximum { return row }
	limit := math.max(core_row, saturating_sub(row, boundary_snap_line_count))
	mut candidate := row
	for candidate >= limit {
		if !snapshot.is_line_blank(candidate) && snapshot.is_line_blank(candidate + 1) {
			return candidate
		}
		if candidate == 0 { break }
		candidate--
	}
	return row
}

pub fn line_text(snapshot &BufferSnapshot, row u32) string {
	return snapshot.text_for_range(PointRange{ start: Point{ row: row }, end: Point{ row: row, column: snapshot.line_len(row) } })
}

pub fn resolved_context_ranges(ranges []EditableContextRange, snapshot &BufferSnapshot) []ResolvedEditableContextRange {
	mut output := []ResolvedEditableContextRange{}
	for range in ranges {
		start := snapshot.resolve(range.range.start)
		end := snapshot.resolve(range.range.end)
		if !(start < end) { continue }
		output << ResolvedEditableContextRange{ range: PointRange{ start: start, end: end }, order: range.order, context_source: range.context_source }
	}
	return output
}

fn compare_points(a Point, b Point) int {
	return if a < b {
		-1
	} else if b < a {
		1
	} else {
		0
	}
}

pub fn split_overlapping_ranges(mut ranges []ResolvedEditableContextRange) {
	ranges.sort_with_compare(fn (a &ResolvedEditableContextRange, b &ResolvedEditableContextRange) int {
		start := compare_points(a.range.start, b.range.start)
		return if start != 0 { start } else { compare_points(a.range.end, b.range.end) }
	})
	mut output := []ResolvedEditableContextRange{}
	mut cluster := []ResolvedEditableContextRange{}
	mut cluster_end := Point{}
	for range in ranges {
		bridge_limit := saturating_add(row_aligned_end(cluster_end).row, bridged_gap_line_count)
		if cluster.len == 0 || range.range.start.row <= bridge_limit {
			if cluster_end < range.range.end { cluster_end = range.range.end }
			cluster << range
		} else {
			split_cluster(&cluster, cluster_end, mut output)
			cluster.clear()
			cluster_end = range.range.end
			cluster << range
		}
	}
	if cluster.len > 0 { split_cluster(&cluster, cluster_end, mut output) }
	ranges = output.clone()
}

pub fn split_cluster(cluster &[]ResolvedEditableContextRange, cluster_end Point, mut output []ResolvedEditableContextRange) {
	if cluster.len == 1 {
		output << cluster[0]
		return
	}
	if cluster.len == 0 { return }
	cluster_start := cluster[0].range.start
	mut boundaries := [cluster_start]
	for range in cluster {
		boundaries << range.range.start
		boundaries << row_aligned_end(range.range.end)
	}
	boundaries = boundaries.filter(!(it < cluster_start) && it < cluster_end)
	boundaries.sort_with_compare(fn (a &Point, b &Point) int { return compare_points(*a, *b) })
	mut unique := []Point{}
	for point in boundaries { if unique.len == 0 || unique.last() != point { unique << point } }
	unique << cluster_end
	for index in 0 .. unique.len - 1 {
		segment := PointRange{ start: unique[index], end: unique[index + 1] }
		mut found := false
		mut order := u64(0)
		mut source := ContextSource.lsp
		for range in cluster {
			if !(segment.start < range.range.start) && !(row_aligned_end(range.range.end) < segment.end) {
				if !found || range.order < order || (range.order == order && context_source_order(range.context_source) < context_source_order(source)) {
					found = true
					order = range.order
					source = range.context_source
				}
			}
		}
		last := output.len - 1
		if !found {
			if last >= 0 && output[last].range.end == segment.start {
				output[last].range = PointRange{ start: output[last].range.start, end: segment.end }
			}
			continue
		}
		if last >= 0 && output[last].range.end == segment.start && output[last].order == order {
			output[last].range = PointRange{ start: output[last].range.start, end: segment.end }
			if context_source_order(source) < context_source_order(output[last].context_source) {
				output[last].context_source = source
			}
			continue
		}
		output << ResolvedEditableContextRange{ range: segment, order: order, context_source: source }
	}
}

pub fn row_aligned_end(point Point) Point {
	return if point.column > 0 { Point{ row: point.row + 1 } } else { point }
}

pub fn push_context_source(mut sources []ContextSource, source ContextSource) {
	if source !in sources {
		sources << source
		sources.sort_with_compare(fn (a &ContextSource, b &ContextSource) int {
			return int(context_source_order(*a)) - int(context_source_order(*b))
		})
	}
}

pub fn context_source_order(source ContextSource) u64 {
	return match source {
		.lsp { 0 }
		.cursor_excerpt { 1 }
		.current_file { 2 }
		.edit_history { 3 }
		.edit_history_file { 4 }
		.git_log { 5 }
		.bm25 { 6 }
		.oracle_snippet { 7 }
		.oracle_file { 8 }
	}
}
