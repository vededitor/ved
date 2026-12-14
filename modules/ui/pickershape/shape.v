module pickershape

// Complete picker geometry. All measurements are f32, as GPUI Pixels and Rems are.
// The UI/Window adapters expose exactly the sizing operations used by this source.
// Original comments, including the centering diagram, are in source_comments.v.

pub struct Window {
pub:
	viewport_width  f32
	viewport_height f32
	rem_size        f32 = 16
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub enum Layout {
	right
	below
	hidden
}

pub struct PositionAndShape {
pub mut:
	left    f32
	right   f32
	top     f32
	bottom  f32
	preview f32
}

pub fn (p &PositionAndShape) width() f32 { return p.right - p.left }

pub struct Div {
pub:
	// The owned element token stands in for the missing UI element tree.
	element string
pub mut:
	width  ?f32
	height ?f32
}

pub fn (div Div) w(width f32) Div {
	mut result := div
	result.width = width
	return result
}

pub fn (div Div) h(height f32) Div {
	mut result := div
	result.height = height
	return result
}

fn min_value(a f32, b f32) f32 { return if a < b { a } else { b } }

fn max_value(a f32, b f32) f32 { return if a > b { a } else { b } }

fn clamp_value(value f32, low f32, high f32) f32 { return min_value(max_value(value, low), high) }

pub struct ViewportFraction {
pub:
	value f32
}

pub const fraction_zero = ViewportFraction{}

pub fn viewport_fraction(value f32) ViewportFraction {
	assert value >= 0 && value <= 1, 'ViewportFraction must be between zero and one'
	return ViewportFraction{ value: value }
}

pub fn (fraction ViewportFraction) width_as_pixels(window &Window) f32 {
	return window.viewport_width * fraction.value
}

pub fn (fraction ViewportFraction) height_as_pixels(window &Window) f32 {
	return window.viewport_height * fraction.value
}

pub fn fraction_from_height_pixels(preview f32, window &Window) ViewportFraction {
	return ViewportFraction{ value: preview / window.viewport_height }
}

pub fn fraction_from_width_pixels(preview f32, window &Window) ViewportFraction {
	return ViewportFraction{ value: preview / window.viewport_width }
}

pub fn (fraction ViewportFraction) raw() f32 { return fraction.value }

pub fn (fraction ViewportFraction) mul(rhs f32) ViewportFraction {
	return ViewportFraction{ value: fraction.value * rhs }
}

pub struct Centered {
pub mut:
	width        RelativeWidth
	height       RelativeHeight
	preview_size ViewportFraction
}

pub fn simple_centered() Centered {
	return Centered{ width: relative_width_rems(34), height: relative_height_rems(24) }
}

pub fn default_centered() Centered {
	return Centered{ width: relative_width_viewport(0.6), height: relative_height_viewport(0.6), preview_size: viewport_fraction(0.3) }
}

pub enum ShapeKind {
	resizing
	horizontally_centered
}

pub struct Shape {
pub mut:
	kind     ShapeKind
	position PositionAndShape
	centered Centered
}

pub fn resizing(position PositionAndShape) Shape {
	return Shape{ kind: .resizing, position: position }
}

pub fn horizontally_centered(centered Centered) Shape {
	return Shape{ kind: .horizontally_centered, centered: centered }
}

pub fn default_shape() Shape { return horizontally_centered(default_centered()) }

pub struct SizeBounds {
pub:
	max_width   RelativeWidth
	max_height  RelativeHeight
	min_results Size
	min_preview Size
}

pub fn default_size_bounds() SizeBounds {
	return SizeBounds{
		max_width:   relative_width_viewport(0.95)
		// Modals are placed at 5 rems from the top we also do not want them to go
		// over the lower bar so clear another 5 rems there.
		max_height:  relative_height_full.sub_rems(10).mul(0.95)
		min_results: Size{ width: 280.0 / 16, height: 320.0 / 16 }
		min_preview: Size{ width: 128.0 / 16, height: 96.0 / 16 }
	}
}

pub fn (bounds &SizeBounds) min_width(layout ?Layout, window &Window) f32 {
	results := bounds.min_results.width * window.rem_size
	preview := bounds.min_preview.width * window.rem_size
	if selected := layout {
		return match selected {
			.right { results + preview }
			.below { max_value(results, preview) }
			.hidden { results }
		}
	}
	return results
}

pub fn (bounds &SizeBounds) min_height(layout ?Layout, window &Window) f32 {
	results := bounds.min_results.height * window.rem_size
	preview := bounds.min_preview.height * window.rem_size
	if selected := layout {
		return match selected {
			.below { results + preview }
			.right { max_value(results, preview) }
			.hidden { results }
		}
	}
	return results
}

pub fn (bounds &SizeBounds) clamp_width(width f32, layout ?Layout, window &Window) f32 {
	return max_value(min_value(width, bounds.max_width.as_pixels(window)), bounds.min_width(layout, window))
}

pub fn (bounds &SizeBounds) clamp_height(height f32, layout ?Layout, window &Window) f32 {
	return max_value(min_value(height, bounds.max_height.as_pixels(window)), bounds.min_height(layout, window))
}

pub fn (bounds &SizeBounds) clamp_left_edge(mut working PositionAndShape, layout ?Layout, window &Window) {
	target_width := bounds.clamp_width(working.right - working.left, layout, window)
	new_left := working.right - target_width
	correction := new_left - working.left
	working.left = new_left
	if (layout or { Layout.hidden }) == Layout.right { working.preview += correction }
}

pub fn (bounds &SizeBounds) clamp_right_edge(mut working PositionAndShape, layout ?Layout, window &Window) {
	target_width := bounds.clamp_width(working.right - working.left, layout, window)
	new_right := working.left + target_width
	correction := new_right - working.right
	working.right = new_right
	if (layout or { Layout.hidden }) == Layout.right { working.preview += correction }
}

pub fn (bounds &SizeBounds) clamp_bottom_edge(mut working PositionAndShape, layout ?Layout, window &Window) {
	target_height := bounds.clamp_height(working.bottom - working.top, layout, window)
	new_bottom := working.top + target_height
	correction := new_bottom - working.bottom
	working.bottom = new_bottom
	if (layout or { Layout.hidden }) == Layout.below { working.preview += correction }
}

pub fn (bounds &SizeBounds) clamp_divider(mut working PositionAndShape, layout ?Layout, window &Window) {
	selected := layout or { return }
	if selected == .hidden { return }
	total := if selected == .right {
		working.right - working.left
	} else {
		working.bottom - working.top
	}
	min_preview := if selected == .right {
		bounds.min_preview.width * window.rem_size
	} else {
		bounds.min_preview.height * window.rem_size
	}
	min_results := if selected == .right {
		bounds.min_results.width * window.rem_size
	} else {
		bounds.min_results.height * window.rem_size
	}
	max_preview := max_value(total - min_results, min_preview)
	working.preview = clamp_value(working.preview, min_preview, max_preview)
}

pub fn (bounds &SizeBounds) would_clamp_width_if_horizontal(shape &Shape, window &Window) bool {
	minimum := bounds.min_width(Layout.right, window)
	unbounded := shape.picker_position_and_size(Layout.right, window).width()
	return unbounded <= minimum
}

pub fn (bounds &SizeBounds) clamp_position_and_size(mut working PositionAndShape, layout ?Layout, window &Window) {
	target_width := bounds.clamp_width(working.right - working.left, layout, window)
	center := (working.left + working.right) / 2
	working.left = center - target_width / 2
	working.right = center + target_width / 2
	target_height := bounds.clamp_height(working.bottom - working.top, layout, window)
	working.bottom = working.top + target_height
	bounds.clamp_divider(mut working, layout, window)
}

pub fn (shape &Shape) picker_position_and_size(layout ?Layout, window &Window) PositionAndShape {
	if shape.kind == .resizing { return shape.position }
	centered := shape.centered
	preview := if (layout or { Layout.hidden }) == Layout.below {
		centered.preview_size.height_as_pixels(window)
	} else if (layout or { Layout.hidden }) == Layout.right {
		centered.preview_size.width_as_pixels(window)
	} else {
		f32(0)
	}
	return PositionAndShape{
		left:    relative_width_full.sub(centered.width).div(2).as_pixels(window)
		right:   relative_width_full.div(2).add(centered.width.div(2)).as_pixels(window)
		bottom:  centered.height.as_pixels(window)
		preview: preview
	}
}

pub fn (shape &Shape) clamped_position_and_size(layout ?Layout, bounds &SizeBounds, window &Window) PositionAndShape {
	mut pos := shape.picker_position_and_size(layout, window)
	bounds.clamp_position_and_size(mut pos, layout, window)
	return pos
}

pub fn (shape &Shape) results_position_and_size(layout Layout, bounds &SizeBounds, window &Window) PositionAndShape {
	mut pos := shape.clamped_position_and_size(layout, bounds, window)
	match layout {
		.below { pos.bottom -= pos.preview }
		.right { pos.right -= pos.preview }
		.hidden {}
	}
	return pos
}

pub fn (shape &Shape) preview_position_and_size(layout Layout, bounds &SizeBounds, window &Window) PositionAndShape {
	mut pos := shape.clamped_position_and_size(layout, bounds, window)
	match layout {
		.below { pos.top = pos.bottom - pos.preview }
		.right { pos.left = pos.right - pos.preview }
		.hidden {}
	}
	return pos
}

pub fn (shape &Shape) horizontal_offset(window &Window) f32 {
	if shape.kind != .resizing { return 0 }
	return (shape.position.left + shape.position.right) / 2 - window.viewport_width / 2
}

pub fn (shape &Shape) apply_results_size(layout ?Layout, bounds &SizeBounds, fill_height bool, div Div, window &Window) Div {
	full := shape.clamped_position_and_size(layout, bounds, window)
	width := if (layout or { Layout.hidden }) == Layout.right {
		full.right - full.left - full.preview
	} else {
		full.right - full.left
	}
	result := div.w(width)
	if fill_height {
		height := if (layout or { Layout.hidden }) == Layout.below {
			full.bottom - full.top - full.preview
		} else {
			full.bottom - full.top
		}
		return result.h(height)
	}
	return result
}

pub fn (shape &Shape) results_max_height(bounds &SizeBounds, fill_height bool, window &Window) ?f32 {
	if fill_height { return none }
	return shape.height(none, bounds, window)
}

pub fn (shape &Shape) height(layout ?Layout, bounds &SizeBounds, window &Window) f32 {
	pos := shape.clamped_position_and_size(layout, bounds, window)
	return pos.bottom - pos.top
}

pub fn (shape &Shape) apply_height(layout ?Layout, bounds &SizeBounds, div Div, window &Window) Div {
	return div.h(shape.height(layout, bounds, window))
}

pub fn (shape &Shape) results_height(layout Layout, bounds &SizeBounds, window &Window) f32 {
	pos := shape.results_position_and_size(layout, bounds, window)
	return pos.bottom - pos.top
}

pub fn (shape &Shape) preview_width(layout Layout, bounds &SizeBounds, window &Window) f32 {
	pos := shape.preview_position_and_size(layout, bounds, window)
	return pos.right - pos.left
}

pub fn (shape &Shape) preview_height(layout Layout, bounds &SizeBounds, window &Window) f32 {
	pos := shape.preview_position_and_size(layout, bounds, window)
	return pos.bottom - pos.top
}

pub fn centered_and_relative(pos PositionAndShape, layout ?Layout, window &Window) Centered {
	preview := if (layout or { Layout.hidden }) == Layout.below {
		fraction_from_height_pixels(pos.preview, window)
	} else if (layout or { Layout.hidden }) == Layout.right {
		fraction_from_width_pixels(pos.preview, window)
	} else {
		fraction_zero
	}
	return Centered{ width: relative_width_from_pixels(pos.right - pos.left, window), height: relative_height_from_pixels(pos.bottom - pos.top, window), preview_size: preview }
}

pub fn (mut shape Shape) set_initial_width(width RelativeWidth) {
	if shape.kind == .horizontally_centered { shape.centered.width = width }
}

pub fn (mut shape Shape) set_initial_height(height RelativeHeight) {
	if shape.kind == .horizontally_centered { shape.centered.height = height }
}

pub fn (mut shape Shape) reset_width(defaults &Centered) {
	if shape.kind == .horizontally_centered { shape.centered.width = defaults.width }
}

pub fn (mut shape Shape) reset_height(defaults &Centered) {
	if shape.kind == .horizontally_centered { shape.centered.height = defaults.height }
}

pub fn (mut shape Shape) center_divider(layout Layout, window &Window) {
	if shape.kind != .horizontally_centered || layout == .hidden { return }
	total := if layout == .right {
		shape.centered.width.as_viewport_fraction(window)
	} else {
		shape.centered.height.as_viewport_fraction(window)
	}
	shape.centered.preview_size = total.mul(0.5)
}
