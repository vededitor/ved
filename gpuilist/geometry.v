// SPDX-License-Identifier: Apache-2.0
module gpuilist

fn length_pixels(length Length, base f32, rem_size f32) f32 {
	return match length.kind {
		.pixels { length.value }
		.rems { length.value * rem_size }
		.fraction { base * length.value }
	}
}

fn absolute_pixels(length AbsoluteLength, rem_size f32) f32 {
	return if length.kind == .rems { length.value * rem_size } else { length.value }
}

pub fn content_insets(style &Style, size Size, rem_size f32) Edges {
	return Edges{
		top:    length_pixels(style.padding.top, size.height, rem_size) + absolute_pixels(style.border_widths.top, rem_size)
		right:  length_pixels(style.padding.right, size.width, rem_size) + absolute_pixels(style.border_widths.right, rem_size)
		bottom: length_pixels(style.padding.bottom, size.height, rem_size) + absolute_pixels(style.border_widths.bottom, rem_size)
		left:   length_pixels(style.padding.left, size.width, rem_size) + absolute_pixels(style.border_widths.left, rem_size)
	}
}

fn horizontal_edges(edges Edges) f32 { return edges.left + edges.right }

fn bounds_bottom(bounds Bounds) f32 { return bounds.origin.y + bounds.size.height }

fn bounds_right(bounds Bounds) f32 { return bounds.origin.x + bounds.size.width }

fn range_contains(range IndexRange, index int) bool {
	return range.start <= index && index < range.end
}

pub fn resolve_basic_style(refinement &StyleRefinement, overflow_y_scroll bool) Style {
	return Style{ attachment: refinement.attachment.clone(), padding: refinement.padding or { LengthEdges{} }, border_widths: refinement.border_widths or { AbsoluteEdges{} }, overflow_y_scroll: refinement.overflow_y_scroll or { overflow_y_scroll }, text_style: refinement.text_style.clone() }
}

pub fn measure_layout(measure MeasureLayout, known KnownSize, available AvailableSize) Size {
	width := known.width or {
		if available.width.kind == .definite {
			available.width.value
		} else {
			measure.max_item_width
		}
	}
	height := if available.height.kind == .definite {
		px_min(measure.total_height, available.height.value)
	} else {
		measure.total_height
	}
	return Size{ width: width, height: height }
}

fn signum(value f32) int { return if value < 0 || (value == 0 && 1 / value < 0) { -1 } else { 1 } }

fn coalesce_component(a f32, b f32) f32 {
	if a != a || b != b { return b }
	return if signum(a) == signum(b) { a + b } else { b }
}

pub fn coalesce_scroll(a ScrollDelta, b ScrollDelta) ScrollDelta {
	if a.kind != b.kind { return b }
	return ScrollDelta{ kind: b.kind, delta: Point{ x: coalesce_component(a.delta.x, b.delta.x), y: coalesce_component(a.delta.y, b.delta.y) } }
}

pub fn pixel_delta(delta ScrollDelta, line_height f32) Point {
	if delta.kind == .pixels { return delta.delta }
	return Point{ x: line_height * delta.delta.x, y: line_height * delta.delta.y }
}
