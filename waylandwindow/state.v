// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

import math

pub struct RawWindow implements Copy {
pub:
	window  voidptr
	display voidptr
}

pub struct RawWindowHandle['a] {
	owner &'a RawWindow
}

pub struct RawDisplayHandle['a] {
	owner &'a RawWindow
}

pub fn (window &'a RawWindow) window_handle['a]() !RawWindowHandle['a] {
	assert !isnil(window.window)
	return RawWindowHandle['a]{ owner: window }
}

pub fn (window &'a RawWindow) display_handle['a]() !RawDisplayHandle['a] {
	assert !isnil(window.display)
	return RawDisplayHandle['a]{ owner: window }
}

pub fn (value &RawWindowHandle['a]) address['a]() voidptr { return value.owner.window }

pub fn (value &RawDisplayHandle['a]) address['a]() voidptr { return value.owner.display }

pub struct WaylandWindowState implements Owned, Drop {
mut:
	surface_state               WaylandSurfaceState
	parent                      []WaylandWindowStatePtr
	children                    map[u64]bool
	surface                     Surface
	app_id                      ?string
	appearance                  Appearance
	kde_blur                    []Blur
	background_effects          []BackgroundEffect
	viewport                    []Viewport
	outputs                     map[u64]Output
	display                     []OutputEntry
	globals                     Globals
	renderer                    []RendererOwner
	bounds                      Bounds
	scale                       f32 = 1
	input_handler               []InputHandlerOwner
	decorations                 WindowDecorations
	background_appearance       BackgroundAppearance
	fullscreen                  bool
	maximized                   bool
	visibility                  Visibility
	tiling                      Tiling
	window_bounds               Bounds
	client                      ClientLink
	handle                      u64
	active                      bool
	hovered                     bool
	redraw_requested            bool
	presentation                PresentationState
	pending_frame_callback      []FrameCallbackHandle
	in_progress_configure       ?InProgressConfigure
	resize_throttle             bool
	in_progress_window_controls ?WindowControls
	window_controls             WindowControls
	client_inset                ?f32
	client_corner_radii         Corners
	accesskit_adapter           []AccessibilityOwner
	closed                      bool
}

pub fn new_window_state(handle u64, surface Surface, surface_state WaylandSurfaceState, appearance Appearance, viewport []Viewport, client ClientLink, globals Globals, gpu_context GpuContext, hint ?CompositorGpuHint, options WindowParams, parent []WaylandWindowStatePtr) !WaylandWindowState {
	mut role := surface_state
	raw := RawWindow{ window: surface.address(), display: globals.api.get().surface_display(&surface) or { panic('Wayland display is unavailable') } }
	config := RendererConfig{ size: IntSize{ width: integer(options.bounds.size.width), height: integer(options.bounds.size.height) }, transparent: true, prefer_mailbox: true }
	mut renderer := globals.api.get().new_renderer(gpu_context, &raw, config, hint) or {
		role.destroy_decoration()
		role.destroy()
		for value in viewport { globals.api.get().viewport_destroy(value) }
		globals.api.get().surface_destroy(&surface)
		role.drop()
		release_owned(surface)
		release_owned(viewport)
		release_owned(client)
		release_owned(globals)
		release_owned(options)
		release_owned(parent)
		return err
	}
	if role.kind == .xdg {
		toplevel := role.toplevel() or { panic('missing toplevel') }
		set_initial_toplevel_options(&globals.api, toplevel, &options)
		maximum := int(renderer.values[0].max_texture_size())
		globals.api.get().toplevel_set_max_size(toplevel, IntSize{ width: maximum, height: maximum })
	}
	return WaylandWindowState{ surface_state: role, parent: parent, surface: surface, app_id: initial_app_id(&options), appearance: appearance, viewport: viewport, globals: globals, renderer: [renderer], bounds: options.bounds, window_bounds: options.bounds, client: client, handle: handle }
}

pub fn (state &WaylandWindowState) is_transparent() bool {
	return state.decorations == .client || state.background_appearance != .opaque
}

fn (mut state WaylandWindowState) update_subpixel_layout() {
	mut bgr := false
	if state.display.len > 0 {
		if subpixel := state.display[0].output.subpixel { bgr = subpixel == .horizontal_bgr }
	}
	if state.renderer.len > 0 { state.renderer[0].values[0].set_subpixel_layout(bgr) }
}

pub fn (mut state WaylandWindowState) primary_output_scale() int {
	mut scale := 1
	if state.display.len > 0 && state.outputs.len > 0 && state.display[0].id !in state.outputs {
		state.display = []OutputEntry{}
	}
	for id, output in state.outputs {
		if state.display.len == 0 || output.scale > state.display[0].output.scale {
			state.display = [OutputEntry{ id: id, output: output.clone() }]
		}
		scale = math.max(scale, output.scale)
	}
	return scale
}

pub fn (state &WaylandWindowState) inset() f32 {
	return if state.decorations == .server { f32(0) } else { state.client_inset or { f32(0) } }
}

fn (mut state WaylandWindowState) destroy_native() {
	if state.closed { return }
	state.closed = true
	state.renderer = []RendererOwner{}
	for i in 0 .. state.kde_blur.len {
		mut blur := state.kde_blur[i].clone()
		state.globals.api.get().blur_release(&blur)
		blur.drop()
	}
	for i in 0 .. state.background_effects.len {
		mut effect := state.background_effects[i].clone()
		state.globals.api.get().background_destroy(&effect)
		effect.drop()
	}
	state.surface_state.destroy_decoration()
	state.surface_state.destroy()
	for i in 0 .. state.viewport.len {
		mut viewport := state.viewport[i].clone()
		state.globals.api.get().viewport_destroy(&viewport)
		viewport.drop()
	}
	state.globals.api.get().surface_destroy(&state.surface)
}

@[markused]
pub fn (mut state WaylandWindowState) drop() {
	state.destroy_native()
	state.surface_state.drop()
	state.parent = []WaylandWindowStatePtr{}
	state.children = map[u64]bool{}
	state.surface.drop()
	state.app_id = none
	state.kde_blur = []Blur{}
	state.background_effects = []BackgroundEffect{}
	state.viewport = []Viewport{}
	state.outputs = map[u64]Output{}
	state.display = []OutputEntry{}
	state.renderer = []RendererOwner{}
	state.input_handler = []InputHandlerOwner{}
	state.client.drop()
	state.pending_frame_callback = []FrameCallbackHandle{}
	state.accesskit_adapter = []AccessibilityOwner{}
	state.globals.drop()
}

pub fn (value PresentationState) requires_presentation() bool {
	return value == .retry_before_first_present || value == .retry_after_present
}

pub fn (value PresentationState) failed() PresentationState {
	return match value {
		.unpresented, .retry_before_first_present { .retry_before_first_present }
		.presented, .retry_after_present { .retry_after_present }
	}
}

pub struct WaylandWindowStatePtr implements Owned, IClone, Drop {
	state      Cell[WaylandWindowState]
	callbacks  Cell[Callbacks]
	frame_loop Cell[FrameLoop]
	frame_ping PingOwner
}

pub fn (value &WaylandWindowStatePtr) clone() WaylandWindowStatePtr {
	return WaylandWindowStatePtr{ state: value.state.clone(), callbacks: value.callbacks.clone(), frame_loop: value.frame_loop.clone(), frame_ping: value.frame_ping.clone() }
}

@[markused]
pub fn (mut value WaylandWindowStatePtr) drop() {
	value.state.drop()
	value.callbacks.drop()
	value.frame_loop.drop()
	value.frame_ping.drop()
}

pub struct WeakWindowState implements Owned, IClone, Drop {
	state      WeakCell[WaylandWindowState]
	callbacks  WeakCell[Callbacks]
	frame_loop WeakCell[FrameLoop]
	frame_ping Weak[PingHolder]
}

pub fn (value &WaylandWindowStatePtr) downgrade() WeakWindowState {
	return WeakWindowState{ state: value.state.downgrade(), callbacks: value.callbacks.downgrade(), frame_loop: value.frame_loop.downgrade(), frame_ping: value.frame_ping.owner.downgrade() }
}

pub fn (value &WeakWindowState) clone() WeakWindowState {
	return WeakWindowState{ state: value.state.clone(), callbacks: value.callbacks.clone(), frame_loop: value.frame_loop.clone(), frame_ping: value.frame_ping.clone() }
}

pub fn (value &WeakWindowState) upgrade() ?WaylandWindowStatePtr {
	state := value.state.upgrade() or { return none }
	callbacks := value.callbacks.upgrade() or {
		release_owned(state)
		return none
	}
	frame_loop := value.frame_loop.upgrade() or {
		release_owned(state)
		release_owned(callbacks)
		return none
	}
	ping := value.frame_ping.upgrade() or {
		release_owned(state)
		release_owned(callbacks)
		release_owned(frame_loop)
		return none
	}
	return WaylandWindowStatePtr{ state: state, callbacks: callbacks, frame_loop: frame_loop, frame_ping: PingOwner{ owner: ping } }
}

@[markused]
pub fn (mut value WeakWindowState) drop() {
	value.state.drop()
	value.callbacks.drop()
	value.frame_loop.drop()
	value.frame_ping.drop()
}

fn (owner &WaylandWindowStatePtr) frame_state() FrameLoop {
	mut guard := owner.frame_loop.read()
	defer { guard.drop() }
	return *guard.get()
}

fn (owner &WaylandWindowStatePtr) set_frame_state(value FrameLoop) {
	mut guard := owner.frame_loop.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	unsafe { *state = value }
}

pub fn (owner &WaylandWindowStatePtr) handle() u64 {
	mut guard := owner.state.read()
	defer { guard.drop() }
	return guard.get().handle
}

pub fn (owner &WaylandWindowStatePtr) surface() Surface {
	mut guard := owner.state.read()
	defer { guard.drop() }
	return guard.get().surface.clone()
}

pub fn (owner &WaylandWindowStatePtr) toplevel() ?Toplevel {
	mut guard := owner.state.read()
	defer { guard.drop() }
	value := guard.get().surface_state.toplevel() or { return none }
	return value.clone()
}

pub fn (owner &WaylandWindowStatePtr) xdg_surface() ?XdgSurface {
	mut guard := owner.state.read()
	defer { guard.drop() }
	value := guard.get().surface_state.xdg_surface() or { return none }
	return value.clone()
}

pub fn (owner &WaylandWindowStatePtr) layer_surface() ?LayerSurface {
	mut guard := owner.state.read()
	defer { guard.drop() }
	value := guard.get().surface_state.layer_surface() or { return none }
	return value.clone()
}

pub fn (owner &WaylandWindowStatePtr) window_geometry() Bounds {
	mut guard := owner.state.read()
	defer { guard.drop() }
	state := guard.get()
	return inset_by_tiling(local_bounds(state.bounds), state.inset(), state.tiling)
}

pub fn (owner &WaylandWindowStatePtr) ptr_eq(other &WaylandWindowStatePtr) bool {
	return owner.state.ptr_eq(&other.state)
}

pub fn (owner &WaylandWindowStatePtr) add_child(child u64, blocking bool) {
	mut guard := owner.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.children[child] = blocking
}

pub fn (owner &WaylandWindowStatePtr) is_blocked() bool {
	mut guard := owner.state.read()
	defer { guard.drop() }
	for _, blocking in guard.get().children { if blocking { return true } }
	return false
}

pub fn (owner &WaylandWindowStatePtr) primary_output_scale() int {
	mut guard := owner.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	return state.primary_output_scale()
}

fn set_initial_toplevel_options(api &Api, toplevel &Toplevel, options &WindowParams) {
	if title := options.title { api.get().toplevel_set_title(toplevel, &title) }
	if app_id := options.app_id { api.get().toplevel_set_app_id(toplevel, &app_id) }
}

fn initial_app_id(options &WindowParams) ?string {
	if value := options.app_id { return value.clone() }
	return none
}
