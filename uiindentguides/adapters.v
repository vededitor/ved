// SPDX-License-Identifier: GPL-3.0-or-later
module uiindentguides

import sync.arc

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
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

pub struct IndexPoint implements Copy {
pub:
	x u64
	y u64
}

pub struct IndexRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct ThemeColors implements Copy {
pub:
	panel_indent_guide        Hsla
	panel_indent_guide_hover  Hsla
	panel_indent_guide_active Hsla
}

pub struct ElementId implements Copy {
pub:
	value u64
}

pub struct SourceLocation {
pub:
	file string
	line u32
}

pub enum HitboxBehavior {
	normal
}

pub enum CursorStyle {
	pointing_hand
}

pub enum DispatchPhase {
	capture
	bubble
}

pub enum MouseButton {
	left
	middle
	right
	back
	forward
}

pub struct MouseDownEvent implements Copy {
pub:
	button   MouseButton
	position Point
}

pub struct MouseMoveEvent implements Copy {
pub:
	position Point
}

pub struct Hitbox implements Copy {
pub:
	id u64
}

pub struct LayoutRequest {
pub:
	default_style bool = true
	children      []u64
}

// The native GPUI window owns event handlers until its frame/event registration
// expires. Geometry snapping, actual hit-testing and painting are native services.
pub interface WindowApi {
	request_layout(arg0 LayoutRequest) u64
	insert_hitbox(arg0 Bounds, arg1 HitboxBehavior) Hitbox
	current_view() u64
	is_hovered(arg0 u64) bool
	pixel_snap_bounds(arg0 Bounds) Bounds
	paint_quad(arg0 Bounds, arg1 Hsla)
	set_cursor_style(arg0 CursorStyle, arg1 Hitbox)
	on_mouse_down(arg0 MouseDownHandler)
	on_mouse_move(arg0 MouseMoveHandler)
	stop_propagation()
	prevent_default()
	notify(arg0 u64)
}

pub struct Window implements IClone {
	api arc.Arc[WindowApi]
}

pub fn new_window(api WindowApi) Window { return Window{arc.new(api)} }

pub fn (window &Window) clone() Window { return Window{window.api.clone()} }

fn missing_layout(_ LayoutRequest) u64 { panic('missing GPUI request_layout adapter') }

fn missing_hitbox(_ Bounds, _ HitboxBehavior) Hitbox { panic('missing GPUI insert_hitbox adapter') }

fn missing_view() u64 { panic('missing GPUI current_view adapter') }

fn missing_hover(_ u64) bool { panic('missing GPUI Hitbox.is_hovered adapter') }

fn missing_snap(_ Bounds) Bounds { panic('missing GPUI pixel_snap_bounds adapter') }

fn missing_paint(_ Bounds, _ Hsla) { panic('missing GPUI paint_quad adapter') }

fn missing_cursor(_ CursorStyle, _ Hitbox) { panic('missing GPUI set_cursor_style adapter') }

fn missing_mouse_down(_ MouseDownHandler) { panic('missing GPUI mouse-down registration adapter') }

fn missing_mouse_move(_ MouseMoveHandler) { panic('missing GPUI mouse-move registration adapter') }

fn missing_stop() { panic('missing App.stop_propagation adapter') }

fn missing_prevent() { panic('missing Window.prevent_default adapter') }

fn missing_notify(_ u64) { panic('missing App.notify adapter') }

// Entity updates are serialized by the GPUI application thread. The captured
// Arc retains the value, and only these typed callback adapters mutate it.
pub struct Entity[T] implements IClone {
	state arc.Arc[T]
}

pub fn new_entity[T](value T) Entity[T] { return Entity[T]{ state: arc.new(value) } }

pub fn (entity &Entity[T]) clone() Entity[T] { return Entity[T]{ state: entity.state.clone() } }

pub fn (entity &'a Entity[T]) read['a]() &'a T { return entity.state.get() }

fn missing_compute(_ IndexRange, _ &Window) []u64 {
	panic('compute_indents_fn is required for UniformListDecoration')
}

fn missing_render(_ RenderIndentGuideParams, _ &Window) []RenderedIndentGuide {
	panic('missing custom indent guide renderer')
}

fn missing_click(_ &IndentGuideLayout, _ &Window) { panic('missing indent guide click callback') }

pub struct MissingWindowServices {}

pub fn (backend &MissingWindowServices) request_layout(arg0 LayoutRequest) u64 {
	return missing_layout(arg0)
}

pub fn (backend &MissingWindowServices) insert_hitbox(arg0 Bounds, arg1 HitboxBehavior) Hitbox {
	return missing_hitbox(arg0, arg1)
}

pub fn (backend &MissingWindowServices) current_view() u64 { return missing_view() }

pub fn (backend &MissingWindowServices) is_hovered(arg0 u64) bool { return missing_hover(arg0) }

pub fn (backend &MissingWindowServices) pixel_snap_bounds(arg0 Bounds) Bounds {
	return missing_snap(arg0)
}

pub fn (backend &MissingWindowServices) paint_quad(arg0 Bounds, arg1 Hsla) {
	missing_paint(arg0, arg1)
}

pub fn (backend &MissingWindowServices) set_cursor_style(arg0 CursorStyle, arg1 Hitbox) {
	missing_cursor(arg0, arg1)
}

pub fn (backend &MissingWindowServices) on_mouse_down(arg0 MouseDownHandler) {
	missing_mouse_down(arg0)
}

pub fn (backend &MissingWindowServices) on_mouse_move(arg0 MouseMoveHandler) {
	missing_mouse_move(arg0)
}

pub fn (backend &MissingWindowServices) stop_propagation() { missing_stop() }

pub fn (backend &MissingWindowServices) prevent_default() { missing_prevent() }

pub fn (backend &MissingWindowServices) notify(arg0 u64) { missing_notify(arg0) }

interface ComputeProvider {
	compute(range IndexRange, window &Window) []u64
}

interface RenderProvider {
	render(params RenderIndentGuideParams, window &Window) []RenderedIndentGuide
}

pub interface ClickCallback {
	click(layout &IndentGuideLayout, window &Window)
}

pub interface ComputeEntityCallback[T] {
	compute(mut value T, range IndexRange, window &Window) []u64
}

pub interface RenderEntityCallback[T] {
	render(mut value T, params RenderIndentGuideParams, window &Window) []RenderedIndentGuide
}

struct MissingProviders {}

fn (provider &MissingProviders) compute(range IndexRange, window &Window) []u64 {
	return missing_compute(range, window)
}

fn (provider &MissingProviders) render(params RenderIndentGuideParams, window &Window) []RenderedIndentGuide {
	return missing_render(params, window)
}

fn (provider &MissingProviders) click(layout &IndentGuideLayout, window &Window) {
	missing_click(layout, window)
}

struct EntityComputer[T] {
	entity   Entity[T]
	callback ComputeEntityCallback[T]
}

fn (provider &EntityComputer[T]) compute(range IndexRange, window &Window) []u64 {
	mut value := unsafe { &T(provider.entity.state.get()) }
	return provider.callback.compute(mut value, range, window)
}

struct EntityRenderer[T] {
	entity   Entity[T]
	callback RenderEntityCallback[T]
}

fn (provider &EntityRenderer[T]) render(params RenderIndentGuideParams, window &Window) []RenderedIndentGuide {
	mut value := unsafe { &T(provider.entity.state.get()) }
	return provider.callback.render(mut value, params, window)
}
