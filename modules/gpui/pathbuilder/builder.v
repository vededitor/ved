module pathbuilder

import math

pub struct Transform {
pub:
	m11 f32 = 1
	m12 f32
	m21 f32
	m22 f32 = 1
	m31 f32
	m32 f32
}

pub fn (transform Transform) point(point Point) Point {
	return Point{x: point.x * transform.m11 + point.y * transform.m21 + transform.m31,
		y: point.x * transform.m12 + point.y * transform.m22 + transform.m32}
}

fn (transform Transform) then(next Transform) Transform {
	return Transform{
		m11: transform.m11 * next.m11 + transform.m12 * next.m21
		m12: transform.m11 * next.m12 + transform.m12 * next.m22
		m21: transform.m21 * next.m11 + transform.m22 * next.m21
		m22: transform.m21 * next.m12 + transform.m22 * next.m22
		m31: transform.m31 * next.m11 + transform.m32 * next.m21 + next.m31
		m32: transform.m31 * next.m12 + transform.m32 * next.m22 + next.m32
	}
}

pub struct PathBuilder implements Owned {
mut:
	raw RawPath
	style_ PathStyle
	transform_ ?Transform
	has_dash_array bool
	dashes []f32
}

pub fn default_builder() PathBuilder {
	return PathBuilder{raw: raw_path([]Command{}, []Point{}), style_: fill_style(default_fill_options())}
}

pub fn from_raw_builder(raw RawPath) PathBuilder { return PathBuilder{raw: raw, style_: fill_style(default_fill_options())} }
pub fn from_svg_builder(raw RawPath) PathBuilder { return PathBuilder{raw: raw, style_: fill_style(default_fill_options())} }
pub fn stroke(width f32) PathBuilder {
	return PathBuilder{raw: raw_path([]Command{}, []Point{}), style_: stroke_style(StrokeOptions{line_width: width})}
}
pub fn fill() PathBuilder { return default_builder() }

pub fn (builder PathBuilder) with_style(style PathStyle) PathBuilder {
	mut owned := builder
	owned.style_ = style
	return owned
}

pub fn (builder PathBuilder) dash_array(dashes &[]f32) PathBuilder {
	mut owned := builder
	count := if dashes.len % 2 == 1 { dashes.len * 2 } else { dashes.len }
	mut copied := []f32{cap: count}
	for value in dashes { copied << value }
	if dashes.len % 2 == 1 { for value in dashes { copied << value } }
	owned.dashes = copied
	owned.has_dash_array = true
	return owned
}

pub fn (builder &'a PathBuilder) raw_path['a]() &'a RawPath { return &builder.raw }
pub fn (builder &'a PathBuilder) style['a]() &'a PathStyle { return &builder.style_ }
pub fn (builder &'a PathBuilder) dash_values['a]() &'a []f32 { return &builder.dashes }
pub fn (builder &PathBuilder) has_dashes() bool { return builder.has_dash_array }

pub fn (mut builder PathBuilder) move_to(to Point) { builder.raw.commands_ << Command{kind: .move_to, to: to} }
pub fn (mut builder PathBuilder) line_to(to Point) { builder.raw.commands_ << Command{kind: .line_to, to: to} }
pub fn (mut builder PathBuilder) curve_to(to Point, control Point) { builder.raw.commands_ << Command{kind: .quadratic, to: to, control_a: control} }
pub fn (mut builder PathBuilder) cubic_bezier_to(to Point, control_a Point, control_b Point) { builder.raw.commands_ << Command{kind: .cubic, to: to, control_a: control_a, control_b: control_b} }
pub fn (mut builder PathBuilder) arc_to(radii Point, x_rotation f32, large_arc bool, sweep bool, to Point) {
	builder.raw.commands_ << Command{kind: .arc_to, radii: radii, rotation_degrees: x_rotation, large_arc: large_arc, sweep: sweep, to: to}
}
pub fn (mut builder PathBuilder) relative_arc_to(radii Point, x_rotation f32, large_arc bool, sweep bool, to Point) {
	builder.raw.commands_ << Command{kind: .relative_arc_to, radii: radii, rotation_degrees: x_rotation, large_arc: large_arc, sweep: sweep, to: to}
}
pub fn (mut builder PathBuilder) add_polygon(points &[]Point, closed bool) {
	start := builder.raw.polygon_points_.len
	for value in points { builder.raw.polygon_points_ << value }
	builder.raw.commands_ << Command{kind: .polygon, polygon_start: start, polygon_len: points.len, closed: closed}
}
pub fn (mut builder PathBuilder) close() { builder.raw.commands_ << Command{kind: .close} }
pub fn (mut builder PathBuilder) transform(transform Transform) { builder.transform_ = transform }
pub fn (mut builder PathBuilder) translate(to Point) {
	previous := builder.transform_ or { Transform{} }
	builder.transform_ = previous.then(Transform{m31: to.x, m32: to.y})
}
pub fn (mut builder PathBuilder) scale(value f32) {
	previous := builder.transform_ or { Transform{} }
	builder.transform_ = previous.then(Transform{m11: value, m22: value})
}
pub fn (mut builder PathBuilder) rotate(angle f32) {
	radians := angle * f32(math.pi / 180.0)
	cosine := math.cosf(radians)
	sine := math.sinf(radians)
	previous := builder.transform_ or { Transform{} }
	builder.transform_ = previous.then(Transform{m11: cosine, m12: sine, m21: -sine, m22: cosine})
}

pub struct BuiltOutline implements Owned {
pub:
	curves []PathCurve
	fill_rule FillRule
}

pub fn (builder PathBuilder) build(api &GeometryApi) !Path {
	outline := builder.outline(api)!
	return path_from_curves(outline.curves, outline.fill_rule)
}

pub fn (builder PathBuilder) outline(api &GeometryApi) !BuiltOutline {
	mut events := api.normalize(&builder.raw)
	if transform := builder.transform_ {
		for mut event in events {
			event.to = transform.point(event.to)
			event.control_a = transform.point(event.control_a)
			event.control_b = transform.point(event.control_b)
		}
	}
	if builder.style_.kind == .stroke {
		curves := stroke_outline(&events, builder.style_.stroke, builder.has_dash_array, &builder.dashes, api)!
		return BuiltOutline{curves: curves, fill_rule: .non_zero}
	}
	curves := fill_outline(&events, api)!
	return BuiltOutline{curves: curves, fill_rule: builder.style_.fill.fill_rule}
}

pub const stroke_resolution_scale = f32(2)

pub fn skia_path(events &[]Event, api &GeometryApi) ?SkiaPath {
	mut segments := []Segment{cap: events.len}
	for event in events {
		match event.kind {
			.begin { segments << Segment{kind: .move_to, to: event.to} }
			.line { segments << Segment{kind: .line_to, to: event.to} }
			.quadratic { segments << Segment{kind: .quadratic, to: event.to, control_a: event.control_a} }
			.cubic { segments << Segment{kind: .cubic, to: event.to, control_a: event.control_a, control_b: event.control_b} }
			.end { if event.close { segments << Segment{kind: .close} } }
		}
	}
	return api.skia_finish(segments)
}

pub fn stroke_outline(events &[]Event, options StrokeOptions, has_dashes bool, dashes &[]f32, api &GeometryApi) ![]PathCurve {
	if initial := skia_path(events, api) {
		mut path := initial
		if has_dashes {
			if dash := api.new_dash(dashes.clone(), 0) {
				if dashed := api.dash(&path, &dash, stroke_resolution_scale) { path = dashed }
			}
		}
		if stroked := api.stroke(&path, options, stroke_resolution_scale) {
			mut output := new_outline()
			for segment in stroked.segments {
				match segment.kind {
					.move_to { output.move_to(segment.to) }
					.line_to { output.line_to(segment.to) }
					.quadratic { output.curve_to(segment.to, segment.control_a, api) }
					.cubic { output.cubic_to(segment.to, segment.control_a, segment.control_b, api) }
					.close { output.close() }
				}
			}
			return output.into_curves()
		}
	}
	return []PathCurve{}
}

pub fn fill_outline(events &[]Event, api &GeometryApi) ![]PathCurve {
	mut output := new_outline()
	for event in events {
		match event.kind {
			.begin { output.move_to(event.to) }
			.line { output.line_to(event.to) }
			.quadratic { output.curve_to(event.to, event.control_a, api) }
			.cubic { output.cubic_to(event.to, event.control_a, event.control_b, api) }
			.end { output.close() }
		}
	}
	return output.into_curves()
}
