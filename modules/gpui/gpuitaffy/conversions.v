// SPDX-License-Identifier: GPL-3.0-or-later
module gpuitaffy

import math

pub fn round_half_toward_zero(value f32) f32 {
	if value - f32(math.floor(value)) == 0.5 {
		return if value < 0 { f32(math.ceil(value)) } else { f32(math.floor(value)) }
	}
	return f32(math.round(value))
}

fn round_device(value f32, scale f32) f32 { return round_half_toward_zero(value * scale) }

fn stroke_device(value f32, scale f32) f32 {
	if value <= 0 { return 0 }
	return f32(math.max(1, round_device(value, scale)))
}

pub fn snap_measured_size_to_device_pixels(size Size, scale f32) Size {
	return Size{ width: f32(math.ceil(math.max(0, size.width) * scale)), height: f32(math.ceil(math.max(0, size.height) * scale)) }
}

pub fn absolute_to_taffy(length Length, rem_size f32, scale f32) f32 {
	value := if length.kind == .rems { length.value * rem_size } else { length.value }
	return round_device(value, scale)
}

pub fn absolute_to_percentage(length Length, rem_size f32, scale f32) Dimension {
	return Dimension{ kind: .length, value: absolute_to_taffy(length, rem_size, scale) }
}

pub fn absolute_to_auto(length Length, rem_size f32, scale f32) Dimension {
	return absolute_to_percentage(length, rem_size, scale)
}

pub fn absolute_to_dimension(length Length, rem_size f32, scale f32) Dimension {
	return absolute_to_percentage(length, rem_size, scale)
}

pub fn definite_to_percentage(length Length, rem_size f32, scale f32) Dimension {
	if length.kind == .fraction { return Dimension{ kind: .percent, value: length.value } }
	return absolute_to_percentage(length, rem_size, scale)
}

pub fn definite_to_auto(length Length, rem_size f32, scale f32) Dimension {
	return definite_to_percentage(length, rem_size, scale)
}

pub fn definite_to_dimension(length Length, rem_size f32, scale f32) Dimension {
	return definite_to_percentage(length, rem_size, scale)
}

pub fn length_to_auto(length Length, rem_size f32, scale f32) Dimension {
	if length.kind == .auto { return Dimension{} }
	return definite_to_auto(length, rem_size, scale)
}

pub fn length_to_dimension(length Length, rem_size f32, scale f32) Dimension {
	if length.kind == .auto { return Dimension{} }
	return definite_to_dimension(length, rem_size, scale)
}

pub fn size_to_taffy(size LengthSize, rem_size f32, scale f32) DimensionSize {
	return DimensionSize{ width: length_to_dimension(size.width, rem_size, scale), height: length_to_dimension(size.height, rem_size, scale) }
}

pub fn edges_to_taffy(edges LengthEdges, rem_size f32, scale f32) DimensionEdges {
	return DimensionEdges{ top: length_to_auto(edges.top, rem_size, scale), right: length_to_auto(edges.right, rem_size, scale), bottom: length_to_auto(edges.bottom, rem_size, scale), left: length_to_auto(edges.left, rem_size, scale) }
}

fn border_dimension(length Length, rem_size f32, scale f32) Dimension {
	value := if length.kind == .rems { length.value * rem_size } else { length.value }
	return Dimension{ kind: .length, value: stroke_device(value, scale) }
}

pub fn border_widths_to_taffy(widths LengthEdges, rem_size f32, scale f32) DimensionEdges {
	return DimensionEdges{ top: border_dimension(widths.top, rem_size, scale), right: border_dimension(widths.right, rem_size, scale), bottom: border_dimension(widths.bottom, rem_size, scale), left: border_dimension(widths.left, rem_size, scale) }
}

pub fn new_layout_style(style &Style, rem_size f32, scale f32) LayoutStyle {
	return LayoutStyle{ style: *style, rem_size: rem_size, scale_factor: scale }
}

pub fn (cached &LayoutStyle) matches(style &Style, rem_size f32, scale f32) bool {
	return cached.rem_size == rem_size && cached.scale_factor == scale && cached.style == *style
}

pub fn to_grid_line(placement GridLine) GridLine { return placement }

pub fn to_grid_repeat(unit ?GridTemplate) []GridRepeat {
	if template := unit {
		return [GridRepeat{
			repeat:      template.repeat
			minimum:     if template.min_size == .max_content {
				GridMinimum.zero
			} else {
				template.min_size
			}
			maximum_fr:  if template.min_size == .max_content {
				f32(0)
			} else {
				f32(1)
			}
			max_content: template.min_size == .max_content
		}]
	}
	return []GridRepeat{}
}

pub fn (cached &LayoutStyle) to_taffy() TaffyStyle {
	s := cached.style
	r := cached.rem_size
	scale := cached.scale_factor
	location := s.grid_location or { GridLocation{} }
	return TaffyStyle{
		display:         s.display
		overflow_x:      s.overflow_x
		overflow_y:      s.overflow_y
		scrollbar_width: absolute_to_taffy(s.scrollbar_width, r, scale)
		position:        s.position
		inset:           edges_to_taffy(s.inset, r, scale)
		size:            size_to_taffy(s.size, r, scale)
		min_size:        size_to_taffy(s.min_size, r, scale)
		max_size:        size_to_taffy(s.max_size, r, scale)
		aspect_ratio:    s.aspect_ratio
		margin:          edges_to_taffy(s.margin, r, scale)
		padding:         definite_edges_to_taffy(s.padding, r, scale)
		border:          border_widths_to_taffy(s.border_widths, r, scale)
		align_items:     s.align_items or { Alignment.stretch }
		align_self:      s.align_self
		align_content:   s.align_content or { Alignment.stretch }
		justify_content: s.justify_content or { Alignment.flex_start }
		gap:             definite_size_to_taffy(s.gap, r, scale)
		flex_direction:  s.flex_direction
		flex_wrap:       s.flex_wrap
		flex_basis:      length_to_dimension(s.flex_basis, r, scale)
		flex_grow:       s.flex_grow
		flex_shrink:     s.flex_shrink
		grid_rows:       to_grid_repeat(s.grid_rows)
		grid_columns:    to_grid_repeat(s.grid_cols)
		grid_row:        to_grid_line(location.row)
		grid_column:     to_grid_line(location.column)
	}
}

pub fn point_from_taffy(point Point) Point { return Point{point.x, point.y} }

pub fn point_to_taffy(point Point) Point { return Point{point.x, point.y} }

pub fn size_from_taffy(size Size) Size { return Size{size.width, size.height} }

pub fn size_into_taffy(size Size) Size { return Size{size.width, size.height} }

pub fn min_size() SpaceSize { return SpaceSize{} }

pub fn available_to_taffy(space AvailableSpace) AvailableSpace { return space }

pub fn available_from_taffy(space AvailableSpace) AvailableSpace { return space }

pub fn available_from_pixels(pixels f32) AvailableSpace {
	return AvailableSpace{ kind: .definite, pixels: pixels }
}

pub fn available_from_size(size Size) SpaceSize {
	return SpaceSize{ width: available_from_pixels(size.width), height: available_from_pixels(size.height) }
}

pub fn node_key(id LayoutId) u64 { return u64(id) }

pub fn layout_id_from_node(id u64) LayoutId { return LayoutId(id) }

pub fn node_from_layout_id(id LayoutId) u64 { return u64(id) }

pub fn (id LayoutId) hash() u64 { return u64(id) }

// LayoutId's scalar representation needs no unsafe transmute. The explicit
// lifetime preserves the source slice's borrowed storage.
pub fn to_taffy_slice['a](ids &'a []LayoutId) &'a []LayoutId { return ids }

fn definite_edges_to_taffy(edges LengthEdges, rem_size f32, scale f32) DimensionEdges {
	return DimensionEdges{ top: definite_to_percentage(edges.top, rem_size, scale), right: definite_to_percentage(edges.right, rem_size, scale), bottom: definite_to_percentage(edges.bottom, rem_size, scale), left: definite_to_percentage(edges.left, rem_size, scale) }
}

fn definite_size_to_taffy(size LengthSize, rem_size f32, scale f32) DimensionSize {
	return DimensionSize{ width: definite_to_percentage(size.width, rem_size, scale), height: definite_to_percentage(size.height, rem_size, scale) }
}
