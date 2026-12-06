// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

import math

// Rust's float-to-integer casts saturate and map NaN to zero. This also avoids
// undefined C casts for protocol geometry supplied by a native caller.
fn integer(value f32) int {
	if math.is_nan(f64(value)) { return 0 }
	if f64(value) >= 2147483647.0 { return 2147483647 }
	if f64(value) <= -2147483648.0 { return -2147483647 - 1 }
	return int(value)
}

fn unsigned_integer(value f32) u32 {
	if math.is_nan(f64(value)) || value <= 0 { return 0 }
	if f64(value) >= 4294967295.0 { return u32(4294967295) }
	return u32(value)
}

fn device_size(value Size, scale f32) IntSize {
	return IntSize{ width: integer(f32(math.round(f64(value.width * scale)))), height: integer(f32(math.round(f64(value.height * scale)))) }
}

fn integer_bounds(value Bounds) IntBounds {
	return IntBounds{ origin: IntPoint{ x: integer(value.origin.x), y: integer(value.origin.y) }, size: IntSize{ width: integer(value.size.width), height: integer(value.size.height) } }
}

fn nonempty_geometry(value Bounds) IntBounds {
	result := integer_bounds(value)
	return IntBounds{ origin: result.origin, size: IntSize{ width: math.max(result.size.width, 1), height: math.max(result.size.height, 1) } }
}

fn local_bounds(value Bounds) Bounds { return Bounds{ size: value.size } }

fn inset_all(value Bounds, inset f32) Bounds { return inset_by_tiling(value, inset, Tiling{}) }

pub fn compute_outer_size(inset f32, new_size ?Size, tiling Tiling) ?Size {
	mut result := new_size or { return none }
	if !tiling.top { result.height += inset }
	if !tiling.bottom { result.height += inset }
	if !tiling.left { result.width += inset }
	if !tiling.right { result.width += inset }
	return result
}

pub fn inset_by_tiling(value Bounds, inset f32, tiling Tiling) Bounds {
	mut result := value
	if !tiling.top {
		result.origin.y += inset
		result.size.height -= inset
	}
	if !tiling.bottom { result.size.height -= inset }
	if !tiling.left {
		result.origin.x += inset
		result.size.width -= inset
	}
	if !tiling.right { result.size.width -= inset }
	return result
}

fn clamped_radius(radius f32, area IntBounds) int {
	return math.min(math.min(math.max(integer(radius), 0), area.size.width / 2), area.size.height / 2)
}

fn corner_inset(radius int, row int) int {
	if row >= radius { return 0 }
	y := f64(radius) - (f64(row) + 0.5)
	x := math.sqrt(f64(radius) * f64(radius) - y * y)
	return int(math.ceil(f64(radius) - x - 0.5))
}

pub interface RectangleSink {
mut:
	add_rectangle(area IntBounds)
}

pub fn add_rounded_rect[S](area IntBounds, radii Corners, mut sink S) {
	if area.size.width <= 0 || area.size.height <= 0 { return }
	top_left := clamped_radius(radii.top_left, area)
	top_right := clamped_radius(radii.top_right, area)
	bottom_left := clamped_radius(radii.bottom_left, area)
	bottom_right := clamped_radius(radii.bottom_right, area)
	for bottom in [false, true] {
		left := if bottom { bottom_left } else { top_left }
		right := if bottom { bottom_right } else { top_right }
		for row in 0 .. math.max(left, right) {
			left_inset := corner_inset(left, row)
			right_inset := corner_inset(right, row)
			width := area.size.width - left_inset - right_inset
			if width <= 0 { continue }
			y := if bottom {
				area.origin.y + area.size.height - row - 1
			} else {
				area.origin.y + row
			}
			sink.add_rectangle(IntBounds{ origin: IntPoint{ x: area.origin.x + left_inset, y: y }, size: IntSize{ width: width, height: 1 } })
		}
	}
	top_height := math.max(top_left, top_right)
	bottom_height := math.max(bottom_left, bottom_right)
	height := area.size.height - top_height - bottom_height
	if height > 0 {
		sink.add_rectangle(IntBounds{ origin: IntPoint{ x: area.origin.x, y: area.origin.y + top_height }, size: IntSize{ width: area.size.width, height: height } })
	}
}

pub interface WindowDecorationsExt {
	to_xdg() XdgDecorationMode
}

pub fn decorations_to_xdg(value &WindowDecorationsExt) XdgDecorationMode { return value.to_xdg() }

pub fn (value WindowDecorations) to_xdg() XdgDecorationMode {
	return if value == .client { .client_side } else { .server_side }
}

pub interface ResizeEdgeWaylandExt {
	to_xdg() XdgResizeEdge
}

pub fn resize_edge_to_xdg(value &ResizeEdgeWaylandExt) XdgResizeEdge { return value.to_xdg() }

pub fn (value ResizeEdge) to_xdg() XdgResizeEdge {
	return match value {
		.top { .top }
		.top_right { .top_right }
		.right { .right }
		.bottom_right { .bottom_right }
		.bottom { .bottom }
		.bottom_left { .bottom_left }
		.left { .left }
		.top_left { .top_left }
	}
}

pub interface StateDecoder[T] {
	decode(value u32) ?T
}

pub fn extract_states[D, T](data &[]u8, decoder &D) []T {
	mut result := []T{}
	for i := 0; i + 4 <= data.len; i += 4 {
		mut value := u32(0)
		unsafe { vmemcpy(&value, &data[i], 4) }
		if parsed := decoder.decode(value) { result << parsed }
	}
	return result
}

pub struct ToplevelStateDecoder {}

pub fn (_ &ToplevelStateDecoder) decode(value u32) ?ToplevelState {
	return match value {
		1 { .maximized }
		2 { .fullscreen }
		3 { .resizing }
		4 { .activated }
		5 { .tiled_left }
		6 { .tiled_right }
		7 { .tiled_top }
		8 { .tiled_bottom }
		9 { .suspended }
		else { none }
	}
}

pub struct WmCapabilityDecoder {}

pub fn (_ &WmCapabilityDecoder) decode(value u32) ?WmCapability {
	return match value {
		1 { .window_menu }
		2 { .maximize }
		3 { .fullscreen }
		4 { .minimize }
		else { none }
	}
}

fn copied_size(value Size) Size { return Size{ width: value.width, height: value.height } }

fn copied_bounds(value Bounds) Bounds {
	return Bounds{ origin: Point{ x: value.origin.x, y: value.origin.y }, size: copied_size(value.size) }
}

fn copied_tiling(value Tiling) Tiling {
	return Tiling{ top: value.top, bottom: value.bottom, left: value.left, right: value.right }
}

fn copied_controls(value WindowControls) WindowControls {
	return WindowControls{ maximize: value.maximize, minimize: value.minimize, fullscreen: value.fullscreen, window_menu: value.window_menu }
}
