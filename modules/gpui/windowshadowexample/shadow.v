// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui/examples/window_shadow.rs.
module windowshadowexample

import modules.gpui.gpuicolor

pub struct Point implements Copy { pub: x f32 y f32 }
pub struct Size implements Copy { pub: width f32 height f32 }
pub struct Bounds implements Copy { pub: origin Point size Size }
pub struct Tiling implements Copy {
pub:
	top bool
	right bool
	bottom bool
	left bool
}
pub fn (tiling Tiling) is_tiled() bool { return tiling.top || tiling.right || tiling.bottom || tiling.left }
pub enum DecorationKind { server client }
pub struct Decorations implements Copy { pub: kind DecorationKind tiling Tiling }
pub enum ResizeEdge { top bottom left right top_left top_right bottom_left bottom_right }
pub enum Cursor { arrow resize_up_down resize_left_right resize_up_left_down_right resize_up_right_down_left }
pub enum MouseButton { left right middle }
pub enum Target { backdrop content titlebar }
pub enum Direction { none row column }
pub enum ShadowPreset { none large }
pub struct BoxShadow implements Copy { pub: offset Point color gpuicolor.Hsla blur_radius f32 }
pub struct Style implements Copy {
pub:
	size_full bool
	width_full bool
	absolute bool
	width_pixels ?f32
	height_pixels ?f32
	background ?gpuicolor.Hsla
	text_color ?gpuicolor.Hsla
	text_xl bool
	cursor ?Cursor
	direction Direction
	justify_around bool
	justify_center bool
	items_center bool
	padding [4]f32
	borders [4]f32
	border_color ?gpuicolor.Hsla
	top_left_radius f32
	top_right_radius f32
	shadow_preset ShadowPreset
}
pub struct Node implements Owned {
pub:
	id string
	text string
	style Style
	shadows []BoxShadow
	children []Node
	hitbox_canvas bool
	refresh_on_move bool
	stop_move_propagation bool
	resize_or_move_on_left_down bool
	move_on_left_down bool
	window_menu_on_right_click bool
}
pub struct View implements Owned {
pub:
	root Node
	decorations Decorations
	client_inset f32 = 10
}
pub interface WindowHost {
mut:
	window_decorations() !Decorations
	set_client_inset(inset f32) !
	window_size() !Size
	mouse_position() !Point
	insert_normal_hitbox(bounds Bounds) !u64
	set_cursor_style(cursor Cursor, hitbox u64) !
	start_window_resize(edge ResizeEdge) !
	start_window_move() !
	show_window_menu(position Point) !
	refresh() !
	stop_propagation()
}
pub struct WindowShadow {}
pub fn (_ &WindowShadow) render(mut host WindowHost) !View {
	decorations := host.window_decorations()!
	host.set_client_inset(10)!
	return render_decorations(decorations)
}
// Rendering metadata is separated from the host calls so every branch is
// inspectable; the native renderer consumes the resulting owned tree.
pub fn render_decorations(decorations Decorations) View {
	client := decorations.kind == .client
	tiling := decorations.tiling
	mut padding := [f32(0), 0, 0, 0]!
	mut borders := [f32(0), 0, 0, 0]!
	mut radius_left := f32(0)
	mut radius_right := f32(0)
	mut outer_children := []Node{}
	mut shadows := []BoxShadow{}
	if client {
		outer_children << Node{style: Style{size_full: true, absolute: true}, hitbox_canvas: true}
		if !(tiling.top || tiling.left) { radius_left = 10 }
		if !(tiling.top || tiling.right) { radius_right = 10 }
		for index, tiled in [tiling.top, tiling.right, tiling.bottom, tiling.left] {
			if !tiled { padding[index] = 10; borders[index] = 1 }
		}
		if !tiling.is_tiled() { shadows << BoxShadow{color: gpuicolor.hsla(0, 0, 0, 0.4), blur_radius: 5} }
	}
	hello := Node{
		id: 'hello'
		text: if client { 'this is the custom titlebar' } else { '' }
		style: Style{width_pixels: f32(200), height_pixels: f32(100), background: gpuicolor.green(),
			text_color: if client { ?gpuicolor.Hsla(gpuicolor.black()) } else { none }}
		shadows: [BoxShadow{color: gpuicolor.hsla(0, 0, 0, 1), blur_radius: 20}]
		move_on_left_down: client
		window_menu_on_right_click: client
	}
	box := Node{
		style: Style{direction: .row, background: gpuicolor.white(), width_pixels: f32(300), height_pixels: f32(300),
			justify_center: true, items_center: true, shadow_preset: .large, borders: [f32(1), 1, 1, 1]!,
			border_color: gpuicolor.hsla_from_rgba(gpuicolor.rgb(0x0000ff)), text_xl: true, text_color: gpuicolor.white()}
		children: [hello]
	}
	content := Node{
		style: Style{cursor: Cursor.arrow, border_color: if client { ?gpuicolor.Hsla(gpuicolor.hsla_from_rgba(gpuicolor.rgb(0x808080))) } else { none },
			top_left_radius: radius_left, top_right_radius: radius_right, borders: borders,
			background: gpuicolor.hsla_from_rgba(gpuicolor.rgb(0xccccff)), size_full: true, direction: .column, justify_around: true}
		shadows: shadows
		stop_move_propagation: true
		children: [Node{style: Style{width_full: true, direction: .row, justify_around: true}, children: [box]}]
	}
	outer_children << content
	return View{
		decorations: decorations
		root: Node{id: 'window-backdrop', style: Style{background: gpuicolor.transparent_black(), size_full: true,
			padding: padding, top_left_radius: radius_left, top_right_radius: radius_right}, children: outer_children,
			refresh_on_move: client, resize_or_move_on_left_down: client}
	}
}
pub struct OptionalId implements Copy { pub: value ?u64 }
pub fn (view &View) prepaint_resize_canvas(mut host WindowHost) !OptionalId {
	if view.decorations.kind != .client { return OptionalId{} }
	size := host.window_size()!
	return OptionalId{value: host.insert_normal_hitbox(Bounds{size: size})!}
}
pub fn (view &View) paint_resize_canvas(hitbox u64, mut host WindowHost) ! {
	if view.decorations.kind != .client { return }
	mouse := host.mouse_position()!
	size := host.window_size()!
	edge := resize_edge(mouse, 10, size) or { return }
	cursor := match edge {
		.top, .bottom { Cursor.resize_up_down }
		.left, .right { Cursor.resize_left_right }
		.top_left, .bottom_right { Cursor.resize_up_left_down_right }
		.top_right, .bottom_left { Cursor.resize_up_right_down_left }
	}
	host.set_cursor_style(cursor, hitbox)!
}
// These methods dispatch the callback at the named element. The host retains
// GPUI's normal event bubbling between elements and mouse-button filtering.
pub fn (view &View) mouse_move(target Target, mut host WindowHost) ! {
	if target == .content { host.stop_propagation() }
	if target == .backdrop && view.decorations.kind == .client { host.refresh()! }
}
pub fn (view &View) mouse_down(target Target, button MouseButton, position Point, mut host WindowHost) ! {
	if button != .left || view.decorations.kind != .client { return }
	if target == .titlebar { host.start_window_move()! }
	if target == .backdrop {
		size := host.window_size()!
		if edge := resize_edge(position, 10, size) { host.start_window_resize(edge)! }
		else { host.start_window_move()! }
	}
}
pub fn (view &View) click(target Target, is_right_click bool, position Point, mut host WindowHost) ! {
	if target == .titlebar && view.decorations.kind == .client && is_right_click { host.show_window_menu(position)! }
}
pub fn resize_edge(pos Point, shadow_size f32, size Size) ?ResizeEdge {
	return if pos.y < shadow_size && pos.x < shadow_size { ResizeEdge.top_left }
	else if pos.y < shadow_size && pos.x > size.width - shadow_size { ResizeEdge.top_right }
	else if pos.y < shadow_size { ResizeEdge.top }
	else if pos.y > size.height - shadow_size && pos.x < shadow_size { ResizeEdge.bottom_left }
	else if pos.y > size.height - shadow_size && pos.x > size.width - shadow_size { ResizeEdge.bottom_right }
	else if pos.y > size.height - shadow_size { ResizeEdge.bottom }
	else if pos.x < shadow_size { ResizeEdge.left }
	else if pos.x > size.width - shadow_size { ResizeEdge.right }
	else { none }
}
pub struct WindowOptions implements Copy {
pub:
	centered bool = true
	size Size = Size{width: 600, height: 600}
	opaque_background bool = true
	client_decorations bool = true
}
pub struct AppearanceObserver implements Copy {}
pub fn (_ AppearanceObserver) changed(mut host WindowHost) ! { host.refresh()! }
pub struct WindowFactory implements Copy {}
pub interface LaunchContext {
mut:
	load_fonts() !bool
	open_window(options WindowOptions, factory WindowFactory) !u64
	observe_appearance_detached(window_id u64, observer AppearanceObserver) !
}
pub fn (_ WindowFactory) create(window_id u64, mut context LaunchContext) !WindowShadow {
	context.observe_appearance_detached(window_id, AppearanceObserver{})!
	return WindowShadow{}
}
pub struct StartupTask implements Copy {}
pub fn (_ StartupTask) run(mut context LaunchContext) !OptionalId {
	if !context.load_fonts()! { return OptionalId{} }
	return OptionalId{value: context.open_window(WindowOptions{}, WindowFactory{})!}
}
pub interface ApplicationHost {
mut:
	run_application(task StartupTask) !
	web_init() !
}
pub fn run_example(mut host ApplicationHost) ! { host.run_application(StartupTask{})! }
pub fn main_example(mut host ApplicationHost) ! { run_example(mut host)! }
pub fn start(mut host ApplicationHost) ! {
	host.web_init()!
	run_example(mut host)!
}
