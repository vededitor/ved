// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

fn geometry_minf(a f32, b f32) f32 { return if a < b { a } else { b } }

fn geometry_maxf(a f32, b f32) f32 { return if a > b { a } else { b } }

fn geometry_mind(a f64, b f64) f64 { return if a < b { a } else { b } }

fn geometry_maxd(a f64, b f64) f64 { return if a > b { a } else { b } }

fn geometry_clampd(value f64, lo f64, hi f64) f64 {
	return geometry_mind(geometry_maxd(value, lo), hi)
}

fn geometry_axis_point(point PixelPoint, axis Axis) f32 {
	return if axis == .horizontal { point.x } else { point.y }
}

fn geometry_axis_size(size PixelSize, axis Axis) f32 {
	return if axis == .horizontal { size.width } else { size.height }
}

fn geometry_axis_scroll(point ScrollPoint, axis Axis) f64 {
	return if axis == .horizontal { point.x } else { point.y }
}

fn geometry_point_with_axis(point PixelPoint, axis Axis, value f32) PixelPoint {
	return if axis == .horizontal {
		PixelPoint{ x: value, y: point.y }
	} else {
		PixelPoint{ x: point.x, y: value }
	}
}

fn geometry_size_with_axis(size PixelSize, axis Axis, value f32) PixelSize {
	return if axis == .horizontal {
		PixelSize{ width: value, height: size.height }
	} else {
		PixelSize{ width: size.width, height: value }
	}
}

fn geometry_scroll_with_axis(point ScrollPoint, axis Axis, value f64) ScrollPoint {
	return if axis == .horizontal {
		ScrollPoint{ x: value, y: point.y }
	} else {
		ScrollPoint{ x: point.x, y: value }
	}
}

fn geometry_add(a PixelPoint, b PixelPoint) PixelPoint {
	return PixelPoint{ x: a.x + b.x, y: a.y + b.y }
}

fn geometry_sub(a PixelPoint, b PixelPoint) PixelPoint {
	return PixelPoint{ x: a.x - b.x, y: a.y - b.y }
}

fn geometry_point_less(a DisplayPoint, b DisplayPoint) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

fn geometry_point_le(a DisplayPoint, b DisplayPoint) bool { return !geometry_point_less(b, a) }

fn geometry_point_in(point DisplayPoint, range PointRange) bool {
	return geometry_point_le(range.start, point) && geometry_point_less(point, range.end)
}

fn geometry_row_in(row int, range RowRange) bool { return range.start <= row && row < range.end }

// Rust L10235. Overscroll is part of document size, not viewport size.
pub fn ScrollbarLayoutInformation.new(editor_bounds Bounds, glyph_grid_cell PixelSize, document_size PixelSize, longest_line_blame_width f32, vertical_scroll_margin f32, scroll_beyond ScrollBeyondLastLine) ScrollbarLayoutInformation {
	vertical := match scroll_beyond {
		.one_page { editor_bounds.size.height }
		.off { glyph_grid_cell.height }
		.vertical_scroll_margin { (1 + vertical_scroll_margin) * glyph_grid_cell.height }
	}
	return ScrollbarLayoutInformation{ editor_bounds: editor_bounds, glyph_grid_cell: glyph_grid_cell, scroll_range: PixelSize{ width: document_size.width + longest_line_blame_width, height: document_size.height + vertical } }
}

// Rust L10335 and L10342.
pub fn (axes ScrollbarAxes) along(axis Axis) bool {
	return if axis == .horizontal { axes.horizontal } else { axes.vertical }
}

pub fn (axes ScrollbarAxes) apply_along(axis Axis, transform fn (bool) bool) ScrollbarAxes {
	return if axis == .horizontal {
		ScrollbarAxes{ horizontal: transform(axes.horizontal), vertical: axes.vertical }
	} else {
		ScrollbarAxes{ horizontal: axes.horizontal, vertical: transform(axes.vertical) }
	}
}

// Rust L10370. A vertical track is kept even when its thumb is unnecessary,
// because diagnostics still need the track. Horizontal tracks require overflow.
pub fn EditorScrollbars.from_scrollbar_axes(axes ScrollbarAxes, info &ScrollbarLayoutInformation, content_offset PixelPoint, scroll_position ScrollPoint, scrollbar_width f32, right_margin f32, editor_width f32, visible bool, active ?ActiveScrollbarState, mut cx ElementContext) EditorScrollbars {
	viewport := PixelSize{ width: editor_width, height: info.editor_bounds.size.height }
	mut result := EditorScrollbars{ visible: visible }
	for axis in [Axis.vertical, .horizontal] {
		view := geometry_axis_size(viewport, axis)
		range := geometry_axis_size(info.scroll_range, axis)
		if !axes.along(axis) || (axis == .horizontal && range <= view) { continue }
		bounds := if axis == .horizontal {
			Bounds{ origin: PixelPoint{ x: info.editor_bounds.origin.x, y: info.editor_bounds.bottom() - scrollbar_width }, size: PixelSize{ width: info.editor_bounds.size.width - right_margin, height: scrollbar_width } }
		} else {
			Bounds{ origin: PixelPoint{ x: info.editor_bounds.right() - scrollbar_width, y: info.editor_bounds.origin.y }, size: PixelSize{ width: scrollbar_width, height: viewport.height } }
		}
		id := cx.emit(HostEffect{ kind: 'window.insert_hitbox', bounds: bounds })
		mut scrollbar := ScrollbarLayout.new(Hitbox{ id: id, bounds: bounds }, view, range, geometry_axis_size(info.glyph_grid_cell, axis), geometry_axis_point(content_offset, axis), geometry_axis_scroll(scroll_position, axis), visible, axis)
		if state := active {
			if state.axis == axis { scrollbar.thumb_state = state.thumb_state }
		}
		if axis == .vertical { result.vertical = scrollbar } else { result.horizontal = scrollbar }
	}
	return result
}

// Rust L10440. The source iteration order gives the vertical track priority.
pub fn (bars &EditorScrollbars) iter_scrollbars() []ScrollbarAxisLayout {
	mut result := []ScrollbarAxisLayout{}
	if vertical := bars.vertical {
		result << ScrollbarAxisLayout{ layout: vertical.clone(), axis: .vertical }
	}
	if horizontal := bars.horizontal {
		result << ScrollbarAxisLayout{ layout: horizontal.clone(), axis: .horizontal }
	}
	return result
}

// Rust L10449. Hover eligibility is supplied by GPUI, including occlusion; it
// must not be guessed solely from the pointer's geometric bounds.
pub fn (bars &EditorScrollbars) get_hovered_axis(cx &ElementContext) ?ScrollbarAxisLayout {
	for item in bars.iter_scrollbars() {
		if item.layout.hitbox.id in cx.geometry.hovered_hitboxes { return item.clone() }
	}
	return none
}

// Rust L10471. Exclude the content offset from available track length.
pub fn ScrollbarLayout.new(hitbox Hitbox, viewport_size f32, scroll_range f32, glyph_space f32, content_offset f32, scroll_position f64, show_thumb bool, axis Axis) ScrollbarLayout {
	track_length := geometry_axis_size(hitbox.bounds.size, axis) - content_offset
	return ScrollbarLayout.new_with_hitbox_and_track_length(hitbox, track_length, viewport_size, f64(scroll_range), glyph_space, f64(content_offset), scroll_position, show_thumb, axis)
}

// Rust L10499. The deliberately oversized track is the entire document at
// minimap scale. Its top offset tracks the scrolling minimap underneath it.
pub fn ScrollbarLayout.for_minimap(hitbox Hitbox, visible_lines f64, total_lines f64, minimap_line_height f32, scroll_position f64, minimap_scroll_top f64, show_thumb bool) ScrollbarLayout {
	range := total_lines * f64(minimap_line_height)
	viewport := visible_lines * f64(minimap_line_height)
	return ScrollbarLayout.new_with_hitbox_and_track_length(hitbox, f32(range), f32(viewport), range, minimap_line_height, -minimap_scroll_top * f64(minimap_line_height), scroll_position, show_thumb, .vertical)
}

// Rust L10540. Scroll units retain f64 precision while pixel geometry is f32.
pub fn ScrollbarLayout.new_with_hitbox_and_track_length(hitbox Hitbox, track_length f32, viewport_size f32, scroll_range f64, glyph_space f32, content_offset f64, scroll_position f64, show_thumb bool, axis Axis) ScrollbarLayout {
	page := f64(viewport_size) / f64(glyph_space)
	visible := ScrollRange{ start: scroll_position, end: scroll_position + page }
	total := scroll_range / f64(glyph_space)
	percentage := page / total
	thumb_size := geometry_minf(geometry_maxf(f32(f64(track_length) * percentage), 25), track_length)
	divisor := geometry_maxd(total - page, 0)
	larger := divisor > 0
	unit := if larger { f32(f64(track_length - thumb_size) / divisor) } else { glyph_space }
	mut thumb := ?Bounds(none)
	if show_thumb && larger {
		thumb = ScrollbarLayout.thumb_bounds(&hitbox, content_offset, visible.start, unit, thumb_size, axis)
	}
	return ScrollbarLayout{ hitbox: hitbox, visible_range: visible, text_unit_size: unit, thumb_bounds: thumb }
}

// Rust L10590. This constructor consumes its owning layout value.
pub fn (layout ScrollbarLayout) with_thumb_state(state ?ScrollbarThumbState) ScrollbarLayout {
	mut result := layout
	if value := state { result.thumb_state = value }
	return result
}

// Rust L10601.
pub fn ScrollbarLayout.thumb_bounds(track &Hitbox, content_offset f64, visible_start f64, text_unit_size f32, thumb_size f32, axis Axis) Bounds {
	origin := geometry_axis_point(track.bounds.origin, axis) + f32(content_offset + visible_start * f64(text_unit_size))
	return Bounds{ origin: geometry_point_with_axis(track.bounds.origin, axis, origin), size: geometry_size_with_axis(track.bounds.size, axis, thumb_size) }
}

// Rust L10621.
pub fn (layout &ScrollbarLayout) thumb_hovered(position PixelPoint) bool {
	if bounds := layout.thumb_bounds { return bounds.contains(position) }
	return false
}

// Rust L10626. Merge only adjacent equally colored markers in source order.
pub fn (layout &ScrollbarLayout) marker_quads_for_ranges(ranges []ColoredRowRange, column ?int) []PaintCommand {
	mut left := f32(1)
	mut right := layout.hitbox.bounds.size.width
	mut min_height := f32(2)
	mut max_height := f32(2)
	if col := column {
		column_width := f32(math.floor(f64((layout.hitbox.bounds.size.width - 1) / 3)))
		left = 1 + f32(col) * column_width
		right = left + column_width
		min_height = 5
		max_height = f32(3.402823466e38)
	}
	mut quads := []PaintCommand{}
	mut index := 0
	for index < ranges.len {
		range := ranges[index]
		start := f32(range.start) * layout.text_unit_size
		mut end := f32(range.end) * layout.text_unit_size + geometry_minf(geometry_maxf(layout.text_unit_size, min_height), max_height)
		index++
		for index < ranges.len {
			next := ranges[index]
			next_start := f32(next.start) * layout.text_unit_size
			if end < next_start - 1 || range.color != next.color { break }
			next_end := f32(next.end) * layout.text_unit_size + geometry_minf(geometry_maxf(layout.text_unit_size, min_height), max_height)
			end = geometry_maxf(end, next_end)
			index++
		}
		quads << PaintCommand{ kind: 'quad', bounds: Bounds{ origin: PixelPoint{ x: left, y: start }, size: PixelSize{ width: right - left, height: end - start } }, color: range.color }
	}
	return quads
}

// Rust L10723.
pub fn MinimapLayout.calculate_minimap_top_offset(document_lines f64, visible_editor_lines f64, visible_minimap_lines f64, scroll_position f64) f64 {
	non_visible := geometry_maxd(document_lines - visible_editor_lines, 0)
	if non_visible == 0 { return 0 }
	return geometry_clampd(scroll_position / non_visible, 0, 1) * geometry_maxd(document_lines - visible_minimap_lines, 0)
}

// Rust L10740. Thumb movement is track movement minus minimap movement.
pub fn MinimapLayout.thumb_pixels_per_editor_line(thumb &ScrollbarLayout, document_lines f64, minimap_line_height f32) ?f32 {
	visible_editor := thumb.visible_range.end - thumb.visible_range.start
	visible_minimap := f64(thumb.hitbox.bounds.size.height / minimap_line_height)
	scrollable := document_lines - visible_editor
	if scrollable <= 0 { return none }
	minimap_scroll := geometry_maxd(document_lines - visible_minimap, 0) / scrollable
	pixels := f32(f64(thumb.text_unit_size) - minimap_scroll * f64(minimap_line_height))
	if pixels > 0 { return pixels }
	return none
}
