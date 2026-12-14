// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

import sync.arc
import math

pub struct Resource implements Owned, Drop {
pub:
	id          u64
	raw_pointer uint
	release     fn (u64) = no_release
mut:
	released bool
}

fn no_release(_ u64) {}

@[markused]
fn (mut resource Resource) drop() {
	if !resource.released {
		resource.released = true
		resource.release(resource.id)
	}
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Size implements Copy {
pub:
	width  f32
	height f32
}

pub struct Bounds implements Copy {
pub:
	origin Point
	size   Size
}

pub struct IntPoint implements Copy {
pub:
	x i32
	y i32
}

pub struct IntSize implements Copy {
pub:
	width  i32
	height i32
}

pub struct IntBounds implements Copy {
pub:
	origin IntPoint
	size   IntSize
}

pub struct Rect implements Copy {
pub:
	x0 f64
	y0 f64
	x1 f64
	y1 f64
}

pub struct TextRange implements Copy {
pub:
	start uint
	end   uint
}

pub struct PopupNotSupportedError {}

pub fn (_ PopupNotSupportedError) msg() string { return 'native popups are not supported on X11' }

pub fn (_ PopupNotSupportedError) code() int { return 0 }

pub enum WindowKind {
	normal
	popup
	floating
	dialog
	anchored_popup
}

pub enum Appearance {
	light
	dark
	vibrant_light
	vibrant_dark
}

pub enum BackgroundAppearance {
	opaque
	transparent
	blurred
}

pub enum Visibility {
	hidden
	occluded
	visible
}

pub enum WindowDecorations {
	server
	client
}

pub enum ResizeEdge {
	top_left
	top
	top_right
	right
	bottom_right
	bottom
	bottom_left
	left
}

pub enum InputKind {
	key_down
	key_up
	other
}

pub enum LogLevel {
	debug
	info
	warning
	error
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub struct PromptButton implements IClone {
pub:
	label string
}

pub struct Tiling implements Copy {
pub:
	top    bool
	right  bool
	bottom bool
	left   bool
}

pub struct Decorations implements Copy {
pub:
	kind   WindowDecorations
	tiling Tiling
}

pub struct WindowBounds implements Copy {
pub:
	maximized bool
	bounds    Bounds
}

pub struct Modifiers implements Copy {
pub:
	bits u8
}

pub const shift_modifier = u8(1)

pub struct FrameOptions implements Copy {
pub:
	force_render bool
}

pub struct GpuSpecs implements IClone {
pub:
	device_name string
	driver_name string
}

pub struct Scene implements Owned {
pub:
	native Resource
}

pub struct TreeUpdate implements Owned {
pub:
	native Resource
}

pub struct ActionRequest implements Owned {
pub:
	native Resource
}

pub struct Input implements IClone {
pub:
	kind      InputKind
	modifiers Modifiers
	key_char  []string
	payload   []arc.Arc[x11window.Resource]
}

fn (input &Input) clone() Input {
	return Input{ kind: input.kind, modifiers: input.modifiers, key_char: input.key_char.clone(), payload: clone_resources(&input.payload) }
}

fn clone_resources(values &[]arc.Arc[x11window.Resource]) []arc.Arc[x11window.Resource] {
	mut result := []arc.Arc[x11window.Resource]{}
	for i := 0; i < values.len; i++ { result << values[i].clone() }
	return result
}

pub struct Image implements IClone {
pub:
	width  u32
	height u32
	pixels [][4]u8
}

pub struct WindowParams implements Owned {
pub:
	kind            WindowKind
	bounds          Bounds
	display_id      ?u64
	title           []string
	window_min_size []Size
	icon            []Image
}

pub struct Visual implements Copy {
pub:
	id       u32
	colormap u32
	depth    u8
}

pub struct VisualType implements Copy {
pub:
	id           u32
	class        u8
	bits_per_rgb u8
	red_mask     u32
	green_mask   u32
	blue_mask    u32
}

pub struct DepthInfo implements IClone {
pub:
	depth   u8
	visuals []VisualType
}

pub struct Screen implements IClone {
pub:
	root             u32
	root_visual      u32
	default_colormap u32
	root_depth       u8
	black_pixel      u32
	allowed_depths   []DepthInfo
}

pub struct VisualSet implements Copy {
pub:
	inherit Visual
pub mut:
	opaque      ?Visual
	transparent ?Visual
pub:
	root        u32
	black_pixel u32
}

pub struct EdgeConstraints implements Copy {
pub:
	top_tiled        bool
	top_resizable    bool
	right_tiled      bool
	right_resizable  bool
	bottom_tiled     bool
	bottom_resizable bool
	left_tiled       bool
	left_resizable   bool
}

pub fn edge_constraints_from_atom(atom u32) EdgeConstraints {
	return EdgeConstraints{ top_tiled: atom & (1 << 0) != 0, top_resizable: atom & (1 << 1) != 0, right_tiled: atom & (1 << 2) != 0, right_resizable: atom & (1 << 3) != 0, bottom_tiled: atom & (1 << 4) != 0, bottom_resizable: atom & (1 << 5) != 0, left_tiled: atom & (1 << 6) != 0, left_resizable: atom & (1 << 7) != 0 }
}

pub fn (edge &EdgeConstraints) to_tiling() Tiling {
	return Tiling{ top: edge.top_tiled, right: edge.right_tiled, bottom: edge.bottom_tiled, left: edge.left_tiled }
}

pub fn resize_edge_to_moveresize(edge ResizeEdge) u32 {
	return match edge {
		.top_left { 0 }
		.top { 1 }
		.top_right { 2 }
		.right { 3 }
		.bottom_right { 4 }
		.bottom { 5 }
		.bottom_left { 6 }
		.left { 7 }
	}
}

pub struct Display implements Owned, Drop {
pub:
	native Resource
	id     u64
}

@[markused]
fn (mut display Display) drop() { display.native.drop() }

pub struct Renderer implements Owned {
pub:
	native         Resource
	connection     arc.Arc[x11window.Resource]
	gpu_context    arc.Arc[x11window.Resource]
	compositor_gpu []arc.Arc[x11window.Resource]
}

pub struct RawIdentifiers implements Copy {
pub:
	connection uint
	screen_id  int
	window_id  u32
	visual_id  u32
}

pub struct RawWindow['a] {
	connection &'a Resource
pub:
	screen_id int
	window_id u32
	visual_id u32
}

pub struct WindowHandle['a] {
	connection &'a Resource
pub:
	window_id u32
	visual_id ?u32
}

pub struct DisplayHandle['a] {
	connection &'a Resource
pub:
	screen_id i32
}

// Keep native connection borrows behind lifetime-bound accessors. Adapters may
// copy a native pointer value, but the V Resource reference stays scoped to its view.
pub fn borrow_raw_window['a](connection &'a Resource, screen_id int, window_id u32, visual_id u32) RawWindow['a] {
	return unsafe { RawWindow{ connection: connection, screen_id: screen_id, window_id: window_id, visual_id: visual_id } }
}

pub fn (raw &'a RawWindow['a]) connection_resource['a]() &'a Resource { return raw.connection }

pub fn (handle &'a WindowHandle['a]) connection_resource['a]() &'a Resource {
	return handle.connection
}

pub fn (handle &'a DisplayHandle['a]) connection_resource['a]() &'a Resource {
	return handle.connection
}

pub fn (raw &'a RawWindow['a]) window_handle['a](host &Host) !WindowHandle['a] {
	if raw.window_id == 0 {
		host.log_message(.error, 'RawWindow.window_id zero when getting window handle.')
		return error('window handle unavailable')
	}
	return WindowHandle{
		connection: raw.connection
		window_id:  raw.window_id
		visual_id:  if raw.visual_id == 0 {
			?u32(none)
		} else {
			?u32(raw.visual_id)
		}
	}
}

pub fn (raw &'a RawWindow['a]) display_handle['a](host &Host) !DisplayHandle['a] {
	if raw.connection.raw_pointer == 0 {
		host.log_message(.error, 'Null RawWindow.connection when getting display handle.')
		return error('display handle unavailable')
	}
	return DisplayHandle{ connection: raw.connection, screen_id: i32(raw.screen_id) }
}

fn rust_i32(value f32) i32 {
	if math.is_nan(f64(value)) { return 0 }
	if value >= f32(2147483647) { return 2147483647 }
	if value <= f32(-2147483648) { return -2147483648 }
	return i32(value)
}

fn rust_u32(value f32) u32 {
	if math.is_nan(f64(value)) || value <= 0 { return 0 }
	if value >= f32(u32(0xffffffff)) { return 0xffffffff }
	return u32(value)
}

fn rust_i16(value f32) i16 {
	if math.is_nan(f64(value)) { return 0 }
	if value >= 32767 { return 32767 }
	if value <= -32768 { return -32768 }
	return i16(value)
}

fn scaled_bounds(value Bounds, scale f32) Bounds {
	return Bounds{ origin: Point{ x: value.origin.x * scale, y: value.origin.y * scale }, size: Size{ width: value.size.width * scale, height: value.size.height * scale } }
}

fn logical_bounds(value IntBounds, scale f32) Bounds {
	return Bounds{ origin: Point{ x: f32(value.origin.x) / scale, y: f32(value.origin.y) / scale }, size: Size{ width: f32(value.size.width) / scale, height: f32(value.size.height) / scale } }
}

fn device_bounds(value Bounds, scale f32) IntBounds {
	return IntBounds{ origin: IntPoint{ x: rust_i32(f32(math.round(f64(value.origin.x * scale)))), y: rust_i32(f32(math.round(f64(value.origin.y * scale)))) }, size: IntSize{ width: rust_i32(f32(math.round(f64(value.size.width * scale)))), height: rust_i32(f32(math.round(f64(value.size.height * scale)))) } }
}
