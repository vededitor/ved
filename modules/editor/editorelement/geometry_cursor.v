// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Rust L11055.
pub fn CursorLayout.new(origin PixelPoint, block_width f32, line_height f32, color Color, shape CursorShape, block_text ?ShapedLine) CursorLayout {
	return CursorLayout{ origin: origin, block_width: block_width, line_height: line_height, color: color, cursor_shape: shape, block_text: block_text }
}

// Rust L11075.
pub fn (cursor &CursorLayout) bounds(origin PixelPoint) Bounds {
	mut position := geometry_add(cursor.origin, origin)
	mut size := PixelSize{ width: cursor.block_width, height: cursor.line_height }
	match cursor.cursor_shape {
		.bar { size.width = 2 }
		.block, .hollow {}
		.underline {
			position.y += cursor.line_height - 2
			size.height = 2
		}
	}
	return Bounds{ origin: position, size: size }
}

// Rust L11094.
pub fn (mut cursor CursorLayout) layout(origin PixelPoint, name ?CursorName, mut cx ElementContext) {
	if label := name {
		bounds := cursor.bounds(origin)
		text_size := cursor.line_height / 1.5
		position := if label.is_top_row {
			PixelPoint{ x: bounds.right() - 1, y: bounds.top() }
		} else {
			PixelPoint{
				x: bounds.right() - if cursor.cursor_shape == .bar {
					f32(2)
				} else {
					f32(1)
				}
				y: bounds.top() - text_size / 2 - 1
			}
		}
		mut element := UiElement{
			id:     'cursor_name_${cursor.origin.x}_${cursor.origin.y}_${label.string}'
			kind:   'cursor_name'
			text:   label.string.clone()
			styles: {
				'font_size':          text_size.str()
				'line_height':        (text_size + 2).str()
				'horizontal_padding': '0.5rem'
				'available_space':    'min_content'
			}
			data:   {
				'background_hsla': '${cursor.color.h},${cursor.color.s},${cursor.color.l},${cursor.color.a}'
				'text_hsla':       '${label.color.h},${label.color.s},${label.color.l},${label.color.a}'
			}
		}
		element.bounds.size = cx.measure_element(&element, PixelSize{})
		cx.prepaint_element(mut element, position)
		cursor.cursor_name = element
	}
}

fn geometry_cursor_name(cursor &CursorLayout) ?UiElement {
	if name := cursor.cursor_name { return name.clone() }
	return none
}

fn geometry_cursor_text(cursor &CursorLayout) ?ShapedLine {
	if line := cursor.block_text { return line.clone() }
	return none
}

fn geometry_cursor_corners(cursor &CursorLayout) ?[4]PixelPoint { return cursor.animated_corners }

// Small support helper verified against pinned cursor_animation.rs.
fn geometry_animation_overlaps(bounds Bounds, corners [4]PixelPoint) bool {
	mut left := corners[0].x
	mut right := left
	mut top := corners[0].y
	mut bottom := top
	for point in corners {
		left = geometry_minf(left, point.x)
		right = geometry_maxf(right, point.x)
		top = geometry_minf(top, point.y)
		bottom = geometry_maxf(bottom, point.y)
	}
	return left < bounds.right() && right > bounds.left() && top < bounds.bottom() && bottom > bounds.top()
}

// Rust L11134. Invalid animation paths do not paint a fallback cursor; the
// source still allows its block text to be painted. A valid path paints text
// only once the cursor-animation adapter says it overlaps the target.
pub fn (mut cursor CursorLayout) paint(origin PixelPoint, mut cx ElementContext) {
	raw := cursor.bounds(origin)
	left := cx.pixel_snap(raw.left())
	top := cx.pixel_snap(raw.top())
	// GPUI pixel_snap_bounds maps origin and size independently; snapping the
	// far corner instead changes widths for fractional origins.
	bounds := Bounds{ origin: PixelPoint{ x: left, y: top }, size: PixelSize{ width: cx.pixel_snap(raw.size.width), height: cx.pixel_snap(raw.size.height) } }
	if corners := geometry_cursor_corners(&cursor) {
		if cursor.animated_path_valid {
			if name := geometry_cursor_name(&cursor) { cx.paint_element(&name) }
			cx.paint(PaintCommand{ kind: 'polygon', points: corners[..].clone(), color: cursor.color })
			if !geometry_animation_overlaps(bounds, corners) { return }
		}
	} else {
		if name := geometry_cursor_name(&cursor) { cx.paint_element(&name) }
		cx.paint(PaintCommand{
			kind:         if cursor.cursor_shape == .hollow { 'outline' } else { 'quad' }
			bounds:       bounds
			color:        cursor.color
			border_width: if cursor.cursor_shape == .hollow {
				f32(1)
			} else {
				f32(0)
			}
		})
	}
	if text := geometry_cursor_text(&cursor) {
		text.paint(geometry_add(cursor.origin, origin), cursor.line_height, mut cx)
	}
}

// Rust L11179 and L11184.
pub fn (cursor &CursorLayout) shape() CursorShape { return cursor.cursor_shape }

pub fn cursor_shape_supports_cursor_animation(shape CursorShape) bool {
	return shape == .bar || shape == .block
}

// Rust L11204. Split the first line when it is horizontally disjoint from the
// second; otherwise a single outline would bridge unrelated selected regions.
pub fn (range &HighlightedRange) paint(fill bool, bounds Bounds, mut cx ElementContext) {
	if range.lines.len >= 2 && range.lines[0].start_x > range.lines[1].end_x {
		range.paint_lines(range.start_y, range.lines[..1].clone(), fill, bounds, mut cx)
		range.paint_lines(range.start_y + range.line_height, range.lines[1..].clone(), fill, bounds, mut cx)
	} else {
		range.paint_lines(range.start_y, range.lines.clone(), fill, bounds, mut cx)
	}
}

fn (range &HighlightedRange) curve_width(start f32, end f32) PixelPoint {
	return PixelPoint{ x: geometry_minf((end - start) / 2, range.corner_radius) }
}

fn geometry_path_line(mut path []PathStep, position PixelPoint) {
	path << PathStep{ kind: 'line', position: position }
}

fn geometry_path_curve(mut path []PathStep, position PixelPoint, control PixelPoint) {
	path << PathStep{ kind: 'curve', position: position, control: control }
}

// Rust L11219. Preserve the source's quadratic contour, including its stepped
// right edge and the optional step from the final line's left edge.
pub fn (range &HighlightedRange) paint_lines(start_y f32, lines []HighlightedRangeLine, fill bool, _bounds Bounds, mut cx ElementContext) {
	if lines.len == 0 { return }
	first := lines[0]
	last := lines[lines.len - 1]
	top_left := PixelPoint{ x: first.start_x, y: start_y }
	top_right := PixelPoint{ x: first.end_x, y: start_y }
	curve_height := PixelPoint{ y: range.corner_radius }
	top_width := range.curve_width(first.start_x, first.end_x)
	mut path := [PathStep{ kind: 'move', position: geometry_sub(top_right, top_width) }]
	geometry_path_curve(mut path, geometry_add(top_right, curve_height), top_right)
	for index, line in lines {
		bottom_right := PixelPoint{ x: line.end_x, y: start_y + f32(index + 1) * range.line_height }
		if index + 1 < lines.len {
			next_right := PixelPoint{ x: lines[index + 1].end_x, y: bottom_right.y }
			if next_right.x == bottom_right.x {
				geometry_path_line(mut path, bottom_right)
			} else if next_right.x < bottom_right.x {
				width := range.curve_width(next_right.x, bottom_right.x)
				geometry_path_line(mut path, geometry_sub(bottom_right, curve_height))
				if range.corner_radius > 0 {
					geometry_path_curve(mut path, geometry_sub(bottom_right, width), bottom_right)
				}
				geometry_path_line(mut path, geometry_add(next_right, width))
				if range.corner_radius > 0 {
					geometry_path_curve(mut path, geometry_add(next_right, curve_height), next_right)
				}
			} else {
				width := range.curve_width(bottom_right.x, next_right.x)
				geometry_path_line(mut path, geometry_sub(bottom_right, curve_height))
				if range.corner_radius > 0 {
					geometry_path_curve(mut path, geometry_add(bottom_right, width), bottom_right)
				}
				geometry_path_line(mut path, geometry_sub(next_right, width))
				if range.corner_radius > 0 {
					geometry_path_curve(mut path, geometry_add(next_right, curve_height), next_right)
				}
			}
		} else {
			width := range.curve_width(line.start_x, line.end_x)
			geometry_path_line(mut path, geometry_sub(bottom_right, curve_height))
			if range.corner_radius > 0 {
				geometry_path_curve(mut path, geometry_sub(bottom_right, width), bottom_right)
			}
			bottom_left := PixelPoint{ x: line.start_x, y: bottom_right.y }
			geometry_path_line(mut path, geometry_add(bottom_left, width))
			if range.corner_radius > 0 {
				geometry_path_curve(mut path, geometry_sub(bottom_left, curve_height), bottom_left)
			}
		}
	}
	if first.start_x > last.start_x {
		width := range.curve_width(last.start_x, first.start_x)
		second_left := PixelPoint{ x: last.start_x, y: start_y + range.line_height }
		geometry_path_line(mut path, geometry_add(second_left, curve_height))
		if range.corner_radius > 0 {
			geometry_path_curve(mut path, geometry_add(second_left, width), second_left)
		}
		first_bottom_left := PixelPoint{ x: first.start_x, y: second_left.y }
		geometry_path_line(mut path, geometry_sub(first_bottom_left, width))
		if range.corner_radius > 0 {
			geometry_path_curve(mut path, geometry_sub(first_bottom_left, curve_height), first_bottom_left)
		}
	}
	geometry_path_line(mut path, geometry_add(top_left, curve_height))
	if range.corner_radius > 0 {
		geometry_path_curve(mut path, geometry_add(top_left, top_width), top_left)
	}
	geometry_path_line(mut path, geometry_sub(top_right, top_width))
	cx.paint(PaintCommand{
		kind:         if fill { 'path_fill' } else { 'path_stroke' }
		path:         path
		color:        range.color
		border_width: if fill {
			f32(0)
		} else {
			f32(1)
		}
	})
}
