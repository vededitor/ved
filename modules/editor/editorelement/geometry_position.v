// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Explicit adapters for the separate display-map module.
pub fn (snapshot &PositionSnapshot) line_len(row int) int {
	if row < 0 || row >= snapshot.line_lengths.len { return 0 }
	return snapshot.line_lengths[row]
}

pub fn (snapshot &PositionSnapshot) max_point() DisplayPoint {
	if snapshot.line_lengths.len == 0 { return DisplayPoint{} }
	row := snapshot.line_lengths.len - 1
	return DisplayPoint{ row: row, column: snapshot.line_lengths[row] }
}

pub fn (snapshot &PositionSnapshot) clip_point(point DisplayPoint, bias Bias) DisplayPoint {
	for clip in snapshot.clips {
		if clip.point == point { return if bias == .left { clip.left } else { clip.right } }
	}
	max := snapshot.max_point()
	if point.row > max.row { return max }
	row := if point.row < 0 { 0 } else { point.row }
	length := snapshot.line_len(row)
	return DisplayPoint{
		row:    row
		column: if point.column < 0 {
			0
		} else if point.column > length {
			length
		} else {
			point.column
		}
	}
}

pub fn (snapshot &PositionSnapshot) inlay_bias_at(point DisplayPoint) ?Bias {
	for clip in snapshot.clips { if clip.point == point { return clip.bias } }
	return none
}

pub fn (snapshot &PositionSnapshot) inlay_hint_at(point DisplayPoint) bool {
	for range in snapshot.inlay_spans { if geometry_point_in(point, range) { return true } }
	return false
}

// Rust L10805.
pub fn (point PointForPosition) as_valid() ?DisplayPoint {
	if point.previous_valid == point.exact_unclipped && point.next_valid == point.exact_unclipped {
		return point.previous_valid
	}
	return none
}

// Rust L10813. The ending column is exclusive, even for a multiline selection.
pub fn (point PointForPosition) intersects_selection(selection PointRange) bool {
	valid := point.as_valid() or { return false }
	if valid.row < selection.start.row || valid.row > selection.end.row { return false }
	if selection.start.row == selection.end.row {
		return valid.column >= selection.start.column && valid.column < selection.end.column
	}
	if valid.row == selection.start.row { return valid.column >= selection.start.column }
	if valid.row == selection.end.row { return valid.column < selection.end.column }
	return true
}

// Rust L10842. Inlay hit testing starts at the content origin, not the hitbox.
pub fn (positions &PositionMap) inlay_hint_glyph_for_position(position PixelPoint) ?DisplayPoint {
	relative := geometry_sub(position, positions.content_origin)
	if relative.y < 0 || positions.line_height <= 0 { return none }
	row := int(geometry_maxd(f64(relative.y / positions.line_height) + positions.scroll_position.y, 0))
	index := row - positions.visible_row_range.start
	if index < 0 || index >= positions.line_layouts.len { return none }
	line := &positions.line_layouts[index]
	x := relative.x + f32(positions.scroll_position.x) * positions.em_layout_width - line.alignment_offset(positions.text_align, positions.content_width)
	if x < 0 { return none }
	column := line.index_for_x(x) or { return none }
	glyph := DisplayPoint{ row: row, column: column }
	if positions.snapshot.inlay_hint_at(glyph) { return glyph }
	return none
}

fn (positions &PositionMap) point_from_column(row int, column int, overshoot f32) PointForPosition {
	mut exact := DisplayPoint{ row: row, column: column }
	previous := positions.snapshot.clip_point(exact, .left)
	next := positions.snapshot.clip_point(exact, .right)
	mut nearest := previous
	if previous != next {
		if bias := positions.snapshot.inlay_bias_at(exact) {
			if bias == .left { nearest = next }
		}
	}
	// Clipping deliberately happens before adding the visual overshoot. This
	// keeps a click past the line distinct from a valid end-of-line point.
	if positions.em_layout_width > 0 {
		exact.column += int(geometry_maxf(overshoot / positions.em_layout_width, 0))
	}
	return PointForPosition{ previous_valid: previous, next_valid: next, nearest_valid: nearest, exact_unclipped: exact }
}

// Rust L10862.
pub fn (positions &PositionMap) point_for_position(position PixelPoint) PointForPosition {
	relative := geometry_sub(position, positions.text_hitbox.bounds.origin)
	y := geometry_minf(geometry_maxf(relative.y, 0), positions.size.height)
	x := relative.x + f32(positions.scroll_position.x) * positions.em_layout_width
	row := if positions.line_height > 0 {
		int(geometry_maxd(f64(y / positions.line_height) + positions.scroll_position.y, 0))
	} else {
		0
	}
	index := row - positions.visible_row_range.start
	mut column := 0
	mut overshoot := x
	if index >= 0 && index < positions.line_layouts.len {
		line := &positions.line_layouts[index]
		text_x := x - line.alignment_offset(positions.text_align, positions.content_width)
		if found := line.index_for_x(text_x) {
			column = found
			overshoot = 0
		} else {
			column = line.len
			overshoot = geometry_maxf(text_x - line.width, 0)
		}
	}
	return positions.point_from_column(row, column, overshoot)
}

// Rust L10910. Unlike the general hit test, the caller supplies the row/line.
pub fn (positions &PositionMap) point_for_position_on_line(position PixelPoint, row int, line &LineWithInvisibles) PointForPosition {
	relative := geometry_sub(position, positions.text_hitbox.bounds.origin)
	x := relative.x + f32(positions.scroll_position.x) * positions.em_layout_width
	text_x := x - line.alignment_offset(positions.text_align, positions.content_width)
	if column := line.index_for_x(text_x) { return positions.point_from_column(row, column, 0) }
	return positions.point_from_column(row, line.len, geometry_maxf(text_x - line.width, 0))
}
