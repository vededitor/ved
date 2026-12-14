// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import modules.gpui.gpuicoreutil

// Logical and scaled coordinates remain f32 as in GPUI. Atlas coordinates use
// separate integer records, so device-pixel truncation is explicit.
pub struct Point {
pub mut:
	x f32
	y f32
}

pub struct Size {
pub mut:
	width  f32
	height f32
}

pub struct Bounds {
pub mut:
	origin Point
	size   Size
}

pub struct Edges {
pub mut:
	top    f32
	right  f32
	bottom f32
	left   f32
}

pub struct Corners {
pub mut:
	top_left     f32
	top_right    f32
	bottom_right f32
	bottom_left  f32
}

pub struct DevicePoint {
pub mut:
	x int
	y int
}

pub struct DeviceSize {
pub mut:
	width  int
	height int
}

pub struct DeviceBounds {
pub mut:
	origin DevicePoint
	size   DeviceSize
}

pub struct ContentMask {
pub mut:
	bounds Bounds
}

pub fn (a Point) add(b Point) Point { return Point{ x: a.x + b.x, y: a.y + b.y } }

pub fn (a Point) sub(b Point) Point { return Point{ x: a.x - b.x, y: a.y - b.y } }

pub fn (a Point) scaled(f f32) Point { return Point{ x: a.x * f, y: a.y * f } }

pub fn (a Size) scaled(f f32) Size { return Size{ width: a.width * f, height: a.height * f } }

pub fn (b Bounds) left() f32 { return b.origin.x }

pub fn (b Bounds) top() f32 { return b.origin.y }

pub fn (b Bounds) right() f32 { return b.origin.x + b.size.width }

pub fn (b Bounds) bottom() f32 { return b.origin.y + b.size.height }

pub fn (b Bounds) center() Point {
	return Point{ x: b.origin.x + b.size.width / 2, y: b.origin.y + b.size.height / 2 }
}

pub fn (b Bounds) bottom_right() Point { return Point{ x: b.right(), y: b.bottom() } }

pub fn (b Bounds) top_right() Point { return Point{ x: b.right(), y: b.top() } }

pub fn (b Bounds) bottom_left() Point { return Point{ x: b.left(), y: b.bottom() } }

pub fn Bounds.from_corners(a Point, b Point) Bounds {
	return Bounds{ origin: a, size: Size{ width: b.x - a.x, height: b.y - a.y } }
}

pub fn (b Bounds) is_empty() bool { return b.size.width <= 0 || b.size.height <= 0 }

pub fn (b Bounds) contains(p Point) bool {
	return p.x >= b.left() && p.x < b.right() && p.y >= b.top() && p.y < b.bottom()
}

pub fn (b Bounds) intersect(other Bounds) Bounds {
	a := Point{ x: f32_max(b.left(), other.left()), y: f32_max(b.top(), other.top()) }
	return Bounds{ origin: a, size: Size{ width: f32_max(0, f32_min(b.right(), other.right()) - a.x), height: f32_max(0, f32_min(b.bottom(), other.bottom()) - a.y) } }
}

pub fn (b Bounds) translated(offset Point) Bounds {
	return Bounds{ origin: b.origin.add(offset), size: b.size }
}

pub fn (b Bounds) dilate(radius f32) Bounds {
	return Bounds{ origin: Point{ x: b.origin.x - radius, y: b.origin.y - radius }, size: Size{ width: b.size.width + radius * 2, height: b.size.height + radius * 2 } }
}

pub fn (b Bounds) extend(edges Edges) Bounds {
	return Bounds{ origin: Point{ x: b.origin.x - edges.left, y: b.origin.y - edges.top }, size: Size{ width: b.size.width + edges.left + edges.right, height: b.size.height + edges.top + edges.bottom } }
}

pub fn (b Bounds) scaled(scale f32) Bounds {
	return Bounds{ origin: b.origin.scaled(scale), size: b.size.scaled(scale) }
}

pub fn (e Edges) scaled(scale f32) Edges {
	return Edges{ top: e.top * scale, right: e.right * scale, bottom: e.bottom * scale, left: e.left * scale }
}

pub fn (r Corners) scaled(scale f32) Corners {
	return Corners{ top_left: r.top_left * scale, top_right: r.top_right * scale, bottom_right: r.bottom_right * scale, bottom_left: r.bottom_left * scale }
}

pub fn (r Corners) clamp_radii_for_quad_size(size Size) Corners {
	limit := f32_min(size.width, size.height) / 2
	return Corners{ top_left: f32_min(r.top_left, limit), top_right: f32_min(r.top_right, limit), bottom_right: f32_min(r.bottom_right, limit), bottom_left: f32_min(r.bottom_left, limit) }
}

pub fn (b DeviceBounds) is_zero() bool { return b.size.width == 0 || b.size.height == 0 }

pub fn (p DevicePoint) scaled_point() Point { return Point{ x: f32(p.x), y: f32(p.y) } }

pub fn (s DeviceSize) scaled_size() Size {
	return Size{ width: f32(s.width), height: f32(s.height) }
}

pub fn (mask ContentMask) scale(scale f32) ContentMask {
	return ContentMask{ bounds: mask.bounds.scaled(scale) }
}

pub fn (mask ContentMask) intersect(other ContentMask) ContentMask {
	return ContentMask{ bounds: mask.bounds.intersect(other.bounds) }
}

fn f32_max(a f32, b f32) f32 { return if a > b { a } else { b } }

fn f32_min(a f32, b f32) f32 { return if a < b { a } else { b } }

fn f32_clamp(v f32, lo f32, hi f32) f32 { return f32_min(f32_max(v, lo), hi) }

fn round_half_toward_zero(value f32) f32 {
	return gpuicoreutil.round_half_toward_zero(value)
}

fn round_half_toward_zero_f64(value f64) f64 {
	return gpuicoreutil.round_half_toward_zero_f64(value)
}

pub struct Hsla {
pub mut:
	h f32
	s f32
	l f32
	a f32
}

pub fn (color Hsla) opacity(factor f32) Hsla {
	return Hsla{ h: color.h, s: color.s, l: color.l, a: color.a * f32_clamp(factor, 0, 1) }
}

pub fn (color Hsla) is_transparent() bool { return color.a == 0 }

pub fn (color Hsla) is_opaque() bool { return color.a == 1 }

pub enum BackgroundTag {
	solid
	linear_gradient
	pattern_slash
	checkerboard
}

pub enum ColorSpace {
	srgb
	oklab
}

pub struct LinearColorStop {
pub mut:
	color      Hsla
	percentage f32
}

pub struct Background {
pub mut:
	tag                              BackgroundTag
	color_space                      ColorSpace
	solid                            Hsla
	gradient_angle_or_pattern_height f32
	colors                           [2]LinearColorStop
}

pub fn Background.from_color(color Hsla) Background { return Background{ solid: color } }

pub fn (b Background) opacity(factor f32) Background {
	return Background{
		...b
		solid:  b.solid.opacity(factor)
		colors: [
			LinearColorStop{ color: b.colors[0].color.opacity(factor), percentage: b.colors[0].percentage },
			LinearColorStop{ color: b.colors[1].color.opacity(factor), percentage: b.colors[1].percentage },
		]!
	}
}

pub fn (b Background) is_transparent() bool {
	return if b.tag == .linear_gradient {
		b.colors[0].color.is_transparent() && b.colors[1].color.is_transparent()
	} else {
		b.solid.is_transparent()
	}
}

pub enum BorderStyle {
	solid
	dashed
}

pub struct PaintQuad {
pub mut:
	bounds        Bounds
	corner_radii  Corners
	background    Background
	border_widths Edges
	border_color  Hsla
	border_style  BorderStyle
}

pub struct BoxShadow {
pub mut:
	inset         bool
	offset        Point
	spread_radius f32
	blur_radius   f32
	color         Hsla
}

pub struct UnderlineStyle {
pub mut:
	thickness f32
	color     ?Hsla
	wavy      bool
}

pub struct StrikethroughStyle {
pub mut:
	thickness f32
	color     ?Hsla
}

pub struct ScalarRange {
pub mut:
	start f32
	end   f32
}

pub fn (window &Window) pixel_snap(value f32) f32 {
	return round_half_toward_zero(value * window.state.scale_factor) / window.state.scale_factor
}

pub fn (window &Window) pixel_snap_f64(value f64) f64 {
	return round_half_toward_zero_f64(value * f64(window.state.scale_factor)) / f64(window.state.scale_factor)
}

pub fn (window &Window) pixel_snap_bounds(bounds Bounds) Bounds {
	return Bounds{ origin: window.pixel_snap_point(bounds.origin), size: Size{ width: window.pixel_snap(bounds.size.width), height: window.pixel_snap(bounds.size.height) } }
}

pub fn (window &Window) pixel_snap_point(point Point) Point {
	return Point{ x: window.pixel_snap(point.x), y: window.pixel_snap(point.y) }
}

pub fn (window &Window) snap_bounds(bounds Bounds) Bounds {
	scale := window.state.scale_factor
	left := round_half_toward_zero(bounds.left() * scale)
	top := round_half_toward_zero(bounds.top() * scale)
	right := f32_max(left, round_half_toward_zero(bounds.right() * scale))
	bottom := f32_max(top, round_half_toward_zero(bounds.bottom() * scale))
	return Bounds.from_corners(Point{ x: left, y: top }, Point{ x: right, y: bottom })
}

pub fn (window &Window) snap_stroke(value f32) f32 {
	return gpuicoreutil.round_stroke_to_device_pixel(value, window.state.scale_factor)
}

pub fn (window &Window) snap_border_widths(edges Edges) Edges {
	return Edges{ top: window.snap_stroke(edges.top), right: window.snap_stroke(edges.right), bottom: window.snap_stroke(edges.bottom), left: window.snap_stroke(edges.left) }
}

pub fn (window &Window) cover_bounds(bounds Bounds) Bounds {
	scale := window.state.scale_factor
	left := gpuicoreutil.floor_to_device_pixel(bounds.left(), scale)
	top := gpuicoreutil.floor_to_device_pixel(bounds.top(), scale)
	// Outward rounding must not turn an empty or negative-size region into a strip.
	if bounds.is_empty() { return Bounds{ origin: Point{ x: left, y: top } } }
	right := f32_max(left, gpuicoreutil.ceil_to_device_pixel(bounds.right(), scale))
	bottom := f32_max(top, gpuicoreutil.ceil_to_device_pixel(bounds.bottom(), scale))
	return Bounds.from_corners(Point{ x: left, y: top }, Point{ x: right, y: bottom })
}

pub fn (window &Window) snapped_content_mask(cx &App) ContentMask {
	return ContentMask{ bounds: window.cover_bounds(window.content_mask(cx).bounds) }
}

pub fn (window &Window) underline_bounds(origin Point, width f32, style &UnderlineStyle) Bounds {
	thickness := window.snap_stroke(style.thickness)
	return Bounds{
		origin: Point{ x: round_half_toward_zero(origin.x * window.state.scale_factor), y: round_half_toward_zero(origin.y * window.state.scale_factor) }
		size:   Size{
			width:  window.snap_stroke(width)
			height: if style.wavy {
				thickness * 3
			} else {
				thickness
			}
		}
	}
}
