// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/vim/src/helix/duplicate.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module helixduplicate

pub enum Direction { above below }
pub enum Bias { left right }
pub struct Point implements Copy { pub: row int column int }
pub struct DisplayRange implements Copy { pub: start Point end Point }
pub struct OffsetRange implements Copy { pub: start int end int }

// Display rows may contain soft wraps, folds, and inlays. Their conversion is
// delegated to the editor's display snapshot, preserving the source's UTF-16
// comparison and distinct clipping biases rather than treating bytes as columns.
pub interface DisplayMapHost {
	max_point() Point
	to_buffer_point(display Point) Point
	point_to_utf16(point Point) Point
	line_len_utf16(row int) int
	utf16_to_point(point Point) Point
	to_display_point(point Point, bias Bias) Point
	clip_point(point Point, bias Bias) Point
	to_offset(point Point, bias Bias) int
}
// The snapshot is an explicit owner of its adapter payload. Keeping this owner
// visible avoids relying on interface-value move inference for native snapshots.
pub struct DisplaySnapshot implements Owned {
 host DisplayMapHost
}
pub fn new_snapshot(host DisplayMapHost) DisplaySnapshot { return DisplaySnapshot{host: host} }
pub fn (snapshot &DisplaySnapshot) max_point() Point { return snapshot.host.max_point() }
pub fn (snapshot &DisplaySnapshot) to_buffer_point(point Point) Point { return snapshot.host.to_buffer_point(point) }
pub fn (snapshot &DisplaySnapshot) point_to_utf16(point Point) Point { return snapshot.host.point_to_utf16(point) }
pub fn (snapshot &DisplaySnapshot) line_len_utf16(row int) int { return snapshot.host.line_len_utf16(row) }
pub fn (snapshot &DisplaySnapshot) utf16_to_point(point Point) Point { return snapshot.host.utf16_to_point(point) }
pub fn (snapshot &DisplaySnapshot) to_display_point(point Point, bias Bias) Point { return snapshot.host.to_display_point(point, bias) }
pub fn (snapshot &DisplaySnapshot) clip_point(point Point, bias Bias) Point { return snapshot.host.clip_point(point, bias) }
pub fn (snapshot &DisplaySnapshot) to_offset(point Point, bias Bias) int { return snapshot.host.to_offset(point, bias) }
pub interface SelectionEditor {
	display_snapshot() DisplaySnapshot
	// Ranges are tail..head, retaining reversed selections.
	original_selections() []DisplayRange
mut:
	select_ranges(ranges []OffsetRange)
}
pub struct MissingEditor {}
pub fn (_ &MissingEditor) display_snapshot() DisplaySnapshot { panic('editor display snapshot adapter is not connected') }
pub fn (_ &MissingEditor) original_selections() []DisplayRange { panic('editor selections adapter is not connected') }
pub fn (mut _ MissingEditor) select_ranges(_ []OffsetRange) { panic('editor selection transaction adapter is not connected') }

// Duplicate every selection below at the first position supporting both ends.
pub fn helix_duplicate_selections_below(times ?int, mut editor SelectionEditor) {
	duplicate_selections(times, mut editor, .below)
}

// Duplicate every selection above at the first position supporting both ends.
pub fn helix_duplicate_selections_above(times ?int, mut editor SelectionEditor) {
	duplicate_selections(times, mut editor, .above)
}

pub fn duplicate_selections(times ?int, mut editor SelectionEditor, direction Direction) {
	count := times or { 1 }
	snapshot := editor.display_snapshot()
	mut originals := editor.original_selections()
	mut selections := []OffsetRange{}
	// Addition order is recorded by the editor, so above reverses the originals.
	if direction == .above { originals.reverse_in_place() }
	for origin in originals {
		selections << display_point_range_to_offset_range(origin, &snapshot)
		mut last_origin := origin
		for _ in 0 .. count {
			if duplicate := find_next_valid_duplicate_space(last_origin, &snapshot, direction) {
				selections << display_point_range_to_offset_range(duplicate, &snapshot)
				last_origin = duplicate
			} else { break }
		}
	}
	editor.select_ranges(selections)
}

pub fn find_next_valid_duplicate_space(origin DisplayRange, snapshot &DisplaySnapshot, direction Direction) ?DisplayRange {
	start_column := snapshot.point_to_utf16(snapshot.to_buffer_point(origin.start)).column
	end_column := snapshot.point_to_utf16(snapshot.to_buffer_point(origin.end)).column
	mut candidate := origin
	for {
		match direction {
			.below {
				if candidate.end.row >= snapshot.max_point().row { return none }
				candidate = DisplayRange{Point{candidate.start.row + 1, candidate.start.column}, Point{candidate.end.row + 1, candidate.end.column}}
			}
			.above {
				if candidate.start.row == 0 { return none }
				end_row := if candidate.end.row > 0 { candidate.end.row - 1 } else { 0 }
				candidate = DisplayRange{Point{candidate.start.row - 1, candidate.start.column}, Point{end_row, candidate.end.column}}
			}
		}
		start_row := snapshot.to_buffer_point(Point{candidate.start.row, 0}).row
		end_row := snapshot.to_buffer_point(Point{candidate.end.row, 0}).row
		if start_column > snapshot.line_len_utf16(start_row) || end_column > snapshot.line_len_utf16(end_row) { continue }
		start_col := snapshot.utf16_to_point(Point{start_row, start_column}).column
		end_col := snapshot.utf16_to_point(Point{end_row, end_column}).column
		start := snapshot.to_display_point(Point{start_row, start_col}, .left)
		end := snapshot.to_display_point(Point{end_row, end_col}, .right)
		if snapshot.clip_point(start, .left) == start && snapshot.clip_point(end, .right) == end {
			return DisplayRange{start, end}
		}
	}
	return none
}

pub fn display_point_range_to_offset_range(range DisplayRange, snapshot &DisplaySnapshot) OffsetRange {
	return OffsetRange{snapshot.to_offset(range.start, .left), snapshot.to_offset(range.end, .right)}
}
