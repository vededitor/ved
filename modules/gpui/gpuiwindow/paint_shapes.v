// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import math
import json2

pub fn (window &Window) underline(origin Point, width f32, style UnderlineStyle, cx &App) Underline {
	color := style.color or { Hsla{} }
	return Underline{ bounds: window.underline_bounds(origin, width, style), content_mask: window.snapped_content_mask(cx), color: color.opacity(window.element_opacity(cx)), thickness: window.snap_stroke(style.thickness), wavy: style.wavy }
}

pub fn (mut window Window) paint_underline_with_exclusions(origin Point, width f32, style UnderlineStyle, exclusions []ScalarRange, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	underline := window.underline(origin, width, style, cx)
	if exclusions.len == 0 {
		window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .underline, underline: underline })
		return
	}
	bounds := underline.bounds.intersect(underline.content_mask.bounds)
	if bounds.is_empty() { return }
	mut spans := []ScalarRange{}
	for span in exclusions {
		start := f32_max(span.start, bounds.left())
		end := f32_min(span.end, bounds.right())
		if start < end { spans << ScalarRange{ start: start, end: end } }
	}
	if spans.len == 0 {
		window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .underline, underline: underline })
		return
	}
	spans.sort(a.start < b.start)
	mut start := bounds.left()
	for span in spans {
		if start < span.start { window.paint_underline_span(underline, bounds, start, span.start) }
		start = f32_max(start, span.end)
	}
	if start < bounds.right() {
		window.paint_underline_span(underline, bounds, start, bounds.right())
	}
}

fn (mut window Window) paint_underline_span(underline Underline, bounds Bounds, start f32, end f32) {
	mut segment := underline
	segment.content_mask = ContentMask{ bounds: Bounds.from_corners(Point{ x: start, y: bounds.top() }, Point{ x: end, y: bounds.bottom() }) }
	window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .underline, underline: segment })
}

pub fn (mut window Window) paint_drop_shadows(bounds Bounds, radii Corners, shadows []BoxShadow, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	scale := window.state.scale_factor
	mask := window.snapped_content_mask(cx)
	opacity := window.element_opacity(cx)
	for shadow in shadows {
		if shadow.inset { continue }
		shape := window.cover_bounds(bounds.translated(shadow.offset).dilate(shadow.spread_radius))
		if shape.is_empty() { continue }
		blur := shadow.blur_radius * scale
		// Leave room for the tail of the blur.
		window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .shadow, shadow: Shadow{ bounds: shape.dilate(blur * 3), blur_radius: blur, content_mask: mask, color: shadow.color.opacity(opacity), shape_bounds: shape, shape_corner_radii: radii.scaled(scale) } })
	}
}

pub fn (mut window Window) paint_inset_shadows(bounds Bounds, radii Corners, shadows []BoxShadow, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	scale := window.state.scale_factor
	mask := window.snapped_content_mask(cx)
	opacity := window.element_opacity(cx)
	element_bounds := window.cover_bounds(bounds)
	for shadow in shadows {
		if !shadow.inset { continue }
		hole := bounds.translated(shadow.offset).dilate(-shadow.spread_radius)
		// Negative radii from a large spread would break the shader SDF.
		hole_radii := Corners{ top_left: f32_max(0, radii.top_left - shadow.spread_radius), top_right: f32_max(0, radii.top_right - shadow.spread_radius), bottom_right: f32_max(0, radii.bottom_right - shadow.spread_radius), bottom_left: f32_max(0, radii.bottom_left - shadow.spread_radius) }
		window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .shadow, shadow: Shadow{ bounds: element_bounds, blur_radius: shadow.blur_radius * scale, content_mask: mask, corner_radii: radii.scaled(scale), color: shadow.color.opacity(opacity), shape_bounds: window.cover_bounds(hole), shape_corner_radii: hole_radii.scaled(scale), inset: true } })
	}
}

fn corner_inset(radius f32, width_x f32, width_y f32, cosine f32, sine f32) Point {
	return Point{ x: f32_max(width_x, radius - (radius - width_x) * cosine), y: f32_max(width_y, radius - (radius - width_y) * sine) }
}

pub fn largest_border_interior(quad Quad) Bounds {
	size := quad.bounds.size
	diagonal := f32(math.sqrt(size.width * size.width + size.height * size.height))
	if diagonal == 0 { return Bounds{} }
	// The tangent at the quad's aspect ratio stays within one percent of the
	// largest interior; inner corner arcs are quarter ellipses after borders.
	cosine := size.height / diagonal
	sine := size.width / diagonal
	radii := quad.corner_radii
	widths := quad.border_widths
	top_left := corner_inset(radii.top_left, widths.left, widths.top, cosine, sine)
	top_right := corner_inset(radii.top_right, widths.right, widths.top, cosine, sine)
	bottom_right := corner_inset(radii.bottom_right, widths.right, widths.bottom, cosine, sine)
	bottom_left := corner_inset(radii.bottom_left, widths.left, widths.bottom, cosine, sine)
	return Bounds.from_corners(quad.bounds.origin.add(Point{ x: f32_max(top_left.x, bottom_left.x) + 1, y: f32_max(top_left.y, top_right.y) + 1 }), quad.bounds.bottom_right().sub(Point{ x: f32_max(top_right.x, bottom_right.x) + 1, y: f32_max(bottom_left.y, bottom_right.y) + 1 }))
}

pub fn (mut window Window) paint_quad(paint PaintQuad, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	opacity := window.element_opacity(cx)
	window.insert_quad(Quad{ bounds: window.snap_bounds(paint.bounds), content_mask: window.snapped_content_mask(cx), background: paint.background.opacity(opacity), border_color: paint.border_color.opacity(opacity), corner_radii: paint.corner_radii.scaled(window.state.scale_factor), border_widths: window.snap_border_widths(paint.border_widths), border_style: paint.border_style })
}

pub fn (mut window Window) insert_quad(quad Quad) {
	has_background := !quad.background.is_transparent()
	has_border := quad.border_widths != Edges{} && !quad.border_color.is_transparent()
	if !has_background && !has_border { return }
	is_rectangle := quad.border_widths == Edges{} && quad.corner_radii == Corners{}
	if has_background && is_rectangle {
		window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .quad, quad: quad })
		return
	}
	plain_border := quad.corner_radii == Corners{} && quad.border_style == .solid && (!has_background || quad.border_color.is_opaque())
	outer := quad.bounds
	// Only border strips need expensive corner and border shading.
	inner := if plain_border {
		quad.bounds.extend(quad.border_widths.scaled(-1))
	} else {
		largest_border_interior(quad)
	}
	mut strip_quad := quad
	if plain_border {
		strip_quad.background = Background.from_color(quad.border_color)
		strip_quad.border_widths = Edges{}
	}
	if inner.is_empty() {
		window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .quad, quad: strip_quad })
		return
	}
	if has_background {
		mut interior := quad
		interior.content_mask = ContentMask{ bounds: quad.content_mask.bounds.intersect(inner) }
		interior.border_widths = Edges{}
		interior.corner_radii = Corners{}
		window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .quad, quad: interior })
	}
	// Non-plain strips keep the full quad's coordinate system so gradients,
	// corners, and border shaders are unchanged by clipping.
	strips := [
		Bounds.from_corners(outer.origin, Point{ x: outer.right(), y: inner.top() }),
		Bounds.from_corners(Point{ x: outer.left(), y: inner.bottom() }, outer.bottom_right()),
		Bounds.from_corners(Point{ x: outer.left(), y: inner.top() }, inner.bottom_left()),
		Bounds.from_corners(inner.top_right(), Point{ x: outer.right(), y: inner.bottom() }),
	]
	for strip in strips {
		mut part := strip_quad
		part.content_mask = ContentMask{ bounds: quad.content_mask.bounds.intersect(strip) }
		window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .quad, quad: part })
	}
}

pub struct NativePaintedPathInput implements IClone {
pub mut:
	path         NativePath
	scale_factor f32
	content_mask ContentMask
	color        Background
}

pub fn (mut window Window) paint_path(path NativePath, color Background, mut cx App) ! {
	window.invalidator.debug_assert_paint(&cx)
	painted := cx.native_value[PaintedPath](HostRequest{ kind: 'painted_path.new', window_id: window.window_id_value(), payload: json2.encode(NativePaintedPathInput{ path: path, scale_factor: window.state.scale_factor, content_mask: window.content_mask(&cx), color: color.opacity(window.element_opacity(&cx)) }) })!
	window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .path, path: painted })
}

pub fn (mut window Window) paint_underline(origin Point, width f32, style UnderlineStyle, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .underline, underline: window.underline(origin, width, style, cx) })
}

pub fn (mut window Window) paint_strikethrough(origin Point, width f32, style StrikethroughStyle, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	scale := window.state.scale_factor
	color := style.color or { Hsla{} }
	underline := Underline{ bounds: Bounds{ origin: Point{ x: round_half_toward_zero(origin.x * scale), y: round_half_toward_zero(origin.y * scale) }, size: Size{ width: window.snap_stroke(width), height: window.snap_stroke(style.thickness) } }, content_mask: window.snapped_content_mask(cx), thickness: window.snap_stroke(style.thickness), color: color.opacity(window.element_opacity(cx)) }
	window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .underline, underline: underline })
}
