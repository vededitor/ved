// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/ui/src/components/progress/circular_progress.rs.
module uicircularprogress

import modules.gpui.gpuicolor
import math
import modules.gpui.pathbuilder

pub struct Theme {
pub:
	border_variant gpuicolor.Hsla
	info gpuicolor.Hsla
}

/// A circular progress indicator that displays progress as an arc growing clockwise from the top.
pub struct CircularProgress implements Owned {
mut:
	current f32
	maximum f32
	diameter f32
	width f32 = 4
	explicit_radius ?f32
	background gpuicolor.Hsla
	foreground gpuicolor.Hsla
}

pub fn new(value f32, max_value f32, size f32, theme Theme) CircularProgress {
	return CircularProgress{
		current: value
		maximum: max_value
		diameter: size
		background: theme.border_variant
		foreground: theme.info
	}
}

/// Sets the current progress value.
pub fn (ring CircularProgress) value(value f32) CircularProgress {
	mut result := ring
	result.current = value
	return result
}

/// Sets the maximum value for the progress indicator.
pub fn (ring CircularProgress) max_value(value f32) CircularProgress {
	mut result := ring
	result.maximum = value
	return result
}

/// Sets the size (diameter) of the circular progress indicator.
pub fn (ring CircularProgress) size(value f32) CircularProgress {
	mut result := ring
	result.diameter = value
	return result
}

/// Sets the stroke width of the circular progress indicator.
pub fn (ring CircularProgress) stroke_width(value f32) CircularProgress {
	mut result := ring
	result.width = value
	return result
}

/// Sets the ring radius explicitly, decoupling it from the layout box.
///
/// By default the radius is derived from the size and stroke width so
/// the ring fills the box. Set it explicitly to draw a smaller ring
/// inside the box, e.g. to match the padding of an icon glyph.
pub fn (ring CircularProgress) radius(value f32) CircularProgress {
	mut result := ring
	result.explicit_radius = value
	return result
}

/// Sets the background circle color.
pub fn (ring CircularProgress) bg_color(value gpuicolor.Hsla) CircularProgress {
	mut result := ring
	result.background = value
	return result
}

/// Sets the progress arc color.
pub fn (ring CircularProgress) progress_color(value gpuicolor.Hsla) CircularProgress {
	mut result := ring
	result.foreground = value
	return result
}

pub struct Bounds {
pub:
	x f32
	y f32
	width f32
	height f32
}

// Layout fixes the diameter. The paint pass supplies the actual canvas bounds.
pub struct Canvas {
pub:
	size f32
	stroke_width f32
	radius f32
	fraction f32
	background gpuicolor.Hsla
	foreground gpuicolor.Hsla
}

pub fn (ring CircularProgress) render() Canvas {
	ratio := ring.current / ring.maximum
	return Canvas{
		size: ring.diameter
		stroke_width: ring.width
		radius: ring.explicit_radius or { ring.diameter / 2 - ring.width }
		fraction: if ratio < 0 { f32(0) } else if ratio > 1 { f32(1) } else { ratio }
		background: ring.background
		foreground: ring.foreground
	}
}

fn (canvas Canvas) stroke(bounds Bounds, progress f32) pathbuilder.PathBuilder {
	cx := bounds.x + bounds.width / 2
	cy := bounds.y + bounds.height / 2
	r := canvas.radius
	radii := pathbuilder.Point{r, r}
	mut builder := pathbuilder.stroke(canvas.stroke_width)
	// Handle 100% progress as a special case by drawing a full circle
	if progress >= 0.999 {
		// Start at rightmost point
		right := pathbuilder.Point{cx + r, cy}
		builder.move_to(right)
		// Draw full circle using two 180-degree arcs
		builder.arc_to(radii, 0, false, true, pathbuilder.Point{cx - r, cy})
		builder.arc_to(radii, 0, false, true, right)
		builder.close()
	} else {
		// Start at 12 o'clock (top) position
		builder.move_to(pathbuilder.Point{cx, cy - r})
		// Calculate the end point of the arc based on progress
		// Progress sweeps clockwise from -90° (top)
		angle := -f32(math.pi) / 2 + progress * 2 * f32(math.pi)
		end := pathbuilder.Point{cx + r * math.cosf(angle), cy + r * math.sinf(angle)}
		// Use large_arc flag when progress > 0.5 (more than 180 degrees)
		builder.arc_to(radii, 0, progress > 0.5, true, end) // sweep clockwise
	}
	return builder
}

pub interface Window {
mut:
	paint_path(path pathbuilder.Path, color gpuicolor.Hsla)
}

pub fn (canvas Canvas) paint(bounds Bounds, geometry &pathbuilder.GeometryApi, mut window Window) {
	// Draw background circle (full 360 degrees)
	if path := canvas.stroke(bounds, 1).build(geometry) {
		window.paint_path(path, canvas.background)
	}
	// Draw progress arc if there's any progress
	if canvas.fraction > 0 {
		if path := canvas.stroke(bounds, canvas.fraction).build(geometry) {
			window.paint_path(path, canvas.foreground)
		}
	}
}

pub fn scope() string {
	return 'Status'
}

pub fn description() string {
	return 'A circular progress indicator that displays progress as an arc growing clockwise from the top.'
}

pub struct Example {
pub:
	label string
	canvas Canvas
}

pub struct Preview {
pub:
	title string = 'Examples'
	row_gap int = 6
	column_gap int = 1
	centered bool = true
	label_size string = 'small'
	examples []Example
}

pub fn preview(theme Theme) Preview {
	mut examples := []Example{}
	for percent in [0, 25, 50, 75, 100] {
		examples << Example{ label: '${percent}%', canvas: new(f32(percent), 100, 48, theme).render() }
	}
	return Preview{ examples: examples }
}
