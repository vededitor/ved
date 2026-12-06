// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

// Every operation below is an imported Wayland, renderer, GPUI, or executor
// operation. Protocol implementations own the real connection and global
// objects. All source-local event/geometry/frame-loop decisions live in V.
pub interface Protocol {
	create_surface() Surface
	surface_destroy(surface &Surface)
	surface_commit(surface &Surface)
	surface_frame(surface &Surface) FrameCallbackHandle
	surface_set_buffer_scale(surface &Surface, scale int)
	surface_set_input_region(surface &Surface, region ?&Region)
	surface_set_opaque_region(surface &Surface, region ?&Region)
	surface_display(surface &Surface) ?voidptr
	create_region() Region
	region_add(region &Region, area IntBounds)
	region_destroy(region &Region)
	get_xdg_surface(surface &Surface) XdgSurface
	get_toplevel(surface &XdgSurface) Toplevel
	xdg_ack_configure(surface &XdgSurface, serial u32)
	xdg_set_geometry(surface &XdgSurface, area IntBounds)
	xdg_destroy(surface &XdgSurface)
	get_layer_surface(surface &Surface, target ?&OutputHandle, layer Layer, namespace &string) LayerSurface
	layer_set_size(surface &LayerSurface, width u32, height u32)
	layer_set_anchor(surface &LayerSurface, anchor Anchor)
	layer_set_keyboard_interactivity(surface &LayerSurface, kind KeyboardInteractivity)
	layer_set_margin(surface &LayerSurface, top int, right int, bottom int, left int)
	layer_set_exclusive_zone(surface &LayerSurface, zone int)
	layer_set_exclusive_edge(surface &LayerSurface, edge Anchor)
	layer_get_popup(surface &LayerSurface, popup &Popup)
	layer_ack_configure(surface &LayerSurface, serial u32)
	layer_destroy(surface &LayerSurface)
	create_positioner() Positioner
	positioner_set_size(positioner &Positioner, size IntSize)
	positioner_set_anchor_rect(positioner &Positioner, rect IntBounds)
	positioner_set_anchor(positioner &Positioner, anchor PopupAnchor)
	positioner_set_gravity(positioner &Positioner, gravity PopupAnchor)
	positioner_set_constraint_adjustment(positioner &Positioner, constraints u32)
	positioner_set_offset(positioner &Positioner, offset IntPoint)
	positioner_destroy(positioner &Positioner)
	get_popup(surface &XdgSurface, parent ?&XdgSurface, positioner &Positioner) Popup
	popup_grab(popup &Popup, seat &Seat, serial u32)
	popup_reposition(popup &Popup, positioner &Positioner, token u32)
	popup_destroy(popup &Popup)
	get_dialog(toplevel &Toplevel) Dialog
	dialog_set_modal(dialog &Dialog)
	dialog_destroy(dialog &Dialog)
	get_decoration(toplevel &Toplevel) Decoration
	decoration_set_mode(decoration &Decoration, mode XdgDecorationMode)
	decoration_destroy(decoration &Decoration)
	toplevel_set_parent(toplevel &Toplevel, parent ?&Toplevel)
	toplevel_set_min_size(toplevel &Toplevel, size IntSize)
	toplevel_set_max_size(toplevel &Toplevel, size IntSize)
	toplevel_set_title(toplevel &Toplevel, title &string)
	toplevel_set_app_id(toplevel &Toplevel, app_id &string)
	toplevel_set_minimized(toplevel &Toplevel)
	toplevel_set_maximized(toplevel &Toplevel)
	toplevel_unset_maximized(toplevel &Toplevel)
	toplevel_set_fullscreen(toplevel &Toplevel, output ?&OutputHandle)
	toplevel_unset_fullscreen(toplevel &Toplevel)
	toplevel_show_window_menu(toplevel &Toplevel, seat &Seat, serial u32, position IntPoint)
	toplevel_move(toplevel &Toplevel, seat &Seat, serial u32)
	toplevel_resize(toplevel &Toplevel, seat &Seat, serial u32, edge XdgResizeEdge)
	toplevel_destroy(toplevel &Toplevel)
	get_fractional_scale(surface &Surface) FractionalScale
	get_viewport(surface &Surface) Viewport
	viewport_set_destination(viewport &Viewport, size IntSize)
	viewport_destroy(viewport &Viewport)
	get_background_effect(surface &Surface) BackgroundEffect
	background_set_blur_region(effect &BackgroundEffect, region ?&Region)
	background_destroy(effect &BackgroundEffect)
	create_blur(surface &Surface) Blur
	blur_commit(blur &Blur)
	blur_release(blur &Blur)
	blur_unset(surface &Surface)
	get_activation_token(surface_id u64) ActivationToken
	activation_set_app_id(token &ActivationToken, app_id &string)
	activation_set_serial(token &ActivationToken, serial u32, seat &Seat)
	activation_set_surface(token &ActivationToken, surface &Surface)
	activation_commit(token &ActivationToken)
	system_bell_ring(surface ?&Surface)
	log_warning(message &string)
	log_info(message &string)
	log_debug(message &string)
	new_renderer(context GpuContext, raw &RawWindow, config RendererConfig, hint ?CompositorGpuHint) !RendererOwner
	new_accessibility(activation TrivialActivationHandler, action TrivialActionHandler, deactivation TrivialDeactivationHandler) AccessibilityOwner
	capture_frame_signal(at i64) ?i64
	now() i64
}

// Explicit unbound placeholders permit independent compilation. No native
// creation or operation reports success without an installed implementation.
pub struct ProtocolDefaults {}

pub fn (_ &ProtocolDefaults) create_surface() Surface {
	panic('Wayland Protocol.create_surface is unbound')
}

pub fn (_ &ProtocolDefaults) surface_destroy(surface &Surface) {
	panic('Wayland Protocol.surface_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) surface_commit(surface &Surface) {
	panic('Wayland Protocol.surface_commit is unbound')
}

pub fn (_ &ProtocolDefaults) surface_frame(surface &Surface) FrameCallbackHandle {
	panic('Wayland Protocol.surface_frame is unbound')
}

pub fn (_ &ProtocolDefaults) surface_set_buffer_scale(surface &Surface, scale int) {
	panic('Wayland Protocol.surface_set_buffer_scale is unbound')
}

pub fn (_ &ProtocolDefaults) surface_set_input_region(surface &Surface, region ?&Region) {
	panic('Wayland Protocol.surface_set_input_region is unbound')
}

pub fn (_ &ProtocolDefaults) surface_set_opaque_region(surface &Surface, region ?&Region) {
	panic('Wayland Protocol.surface_set_opaque_region is unbound')
}

pub fn (_ &ProtocolDefaults) surface_display(surface &Surface) ?voidptr {
	panic('Wayland Protocol.surface_display is unbound')
}

pub fn (_ &ProtocolDefaults) create_region() Region {
	panic('Wayland Protocol.create_region is unbound')
}

pub fn (_ &ProtocolDefaults) region_add(region &Region, area IntBounds) {
	panic('Wayland Protocol.region_add is unbound')
}

pub fn (_ &ProtocolDefaults) region_destroy(region &Region) {
	panic('Wayland Protocol.region_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) get_xdg_surface(surface &Surface) XdgSurface {
	panic('Wayland Protocol.get_xdg_surface is unbound')
}

pub fn (_ &ProtocolDefaults) get_toplevel(surface &XdgSurface) Toplevel {
	panic('Wayland Protocol.get_toplevel is unbound')
}

pub fn (_ &ProtocolDefaults) xdg_ack_configure(surface &XdgSurface, serial u32) {
	panic('Wayland Protocol.xdg_ack_configure is unbound')
}

pub fn (_ &ProtocolDefaults) xdg_set_geometry(surface &XdgSurface, area IntBounds) {
	panic('Wayland Protocol.xdg_set_geometry is unbound')
}

pub fn (_ &ProtocolDefaults) xdg_destroy(surface &XdgSurface) {
	panic('Wayland Protocol.xdg_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) get_layer_surface(surface &Surface, target ?&OutputHandle, layer Layer, namespace &string) LayerSurface {
	panic('Wayland Protocol.get_layer_surface is unbound')
}

pub fn (_ &ProtocolDefaults) layer_set_size(surface &LayerSurface, width u32, height u32) {
	panic('Wayland Protocol.layer_set_size is unbound')
}

pub fn (_ &ProtocolDefaults) layer_set_anchor(surface &LayerSurface, anchor Anchor) {
	panic('Wayland Protocol.layer_set_anchor is unbound')
}

pub fn (_ &ProtocolDefaults) layer_set_keyboard_interactivity(surface &LayerSurface, kind KeyboardInteractivity) {
	panic('Wayland Protocol.layer_set_keyboard_interactivity is unbound')
}

pub fn (_ &ProtocolDefaults) layer_set_margin(surface &LayerSurface, top int, right int, bottom int, left int) {
	panic('Wayland Protocol.layer_set_margin is unbound')
}

pub fn (_ &ProtocolDefaults) layer_set_exclusive_zone(surface &LayerSurface, zone int) {
	panic('Wayland Protocol.layer_set_exclusive_zone is unbound')
}

pub fn (_ &ProtocolDefaults) layer_set_exclusive_edge(surface &LayerSurface, edge Anchor) {
	panic('Wayland Protocol.layer_set_exclusive_edge is unbound')
}

pub fn (_ &ProtocolDefaults) layer_get_popup(surface &LayerSurface, popup &Popup) {
	panic('Wayland Protocol.layer_get_popup is unbound')
}

pub fn (_ &ProtocolDefaults) layer_ack_configure(surface &LayerSurface, serial u32) {
	panic('Wayland Protocol.layer_ack_configure is unbound')
}

pub fn (_ &ProtocolDefaults) layer_destroy(surface &LayerSurface) {
	panic('Wayland Protocol.layer_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) create_positioner() Positioner {
	panic('Wayland Protocol.create_positioner is unbound')
}

pub fn (_ &ProtocolDefaults) positioner_set_size(positioner &Positioner, size IntSize) {
	panic('Wayland Protocol.positioner_set_size is unbound')
}

pub fn (_ &ProtocolDefaults) positioner_set_anchor_rect(positioner &Positioner, rect IntBounds) {
	panic('Wayland Protocol.positioner_set_anchor_rect is unbound')
}

pub fn (_ &ProtocolDefaults) positioner_set_anchor(positioner &Positioner, anchor PopupAnchor) {
	panic('Wayland Protocol.positioner_set_anchor is unbound')
}

pub fn (_ &ProtocolDefaults) positioner_set_gravity(positioner &Positioner, gravity PopupAnchor) {
	panic('Wayland Protocol.positioner_set_gravity is unbound')
}

pub fn (_ &ProtocolDefaults) positioner_set_constraint_adjustment(positioner &Positioner, constraints u32) {
	panic('Wayland Protocol.positioner_set_constraint_adjustment is unbound')
}

pub fn (_ &ProtocolDefaults) positioner_set_offset(positioner &Positioner, offset IntPoint) {
	panic('Wayland Protocol.positioner_set_offset is unbound')
}

pub fn (_ &ProtocolDefaults) positioner_destroy(positioner &Positioner) {
	panic('Wayland Protocol.positioner_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) get_popup(surface &XdgSurface, parent ?&XdgSurface, positioner &Positioner) Popup {
	panic('Wayland Protocol.get_popup is unbound')
}

pub fn (_ &ProtocolDefaults) popup_grab(popup &Popup, seat &Seat, serial u32) {
	panic('Wayland Protocol.popup_grab is unbound')
}

pub fn (_ &ProtocolDefaults) popup_reposition(popup &Popup, positioner &Positioner, token u32) {
	panic('Wayland Protocol.popup_reposition is unbound')
}

pub fn (_ &ProtocolDefaults) popup_destroy(popup &Popup) {
	panic('Wayland Protocol.popup_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) get_dialog(toplevel &Toplevel) Dialog {
	panic('Wayland Protocol.get_dialog is unbound')
}

pub fn (_ &ProtocolDefaults) dialog_set_modal(dialog &Dialog) {
	panic('Wayland Protocol.dialog_set_modal is unbound')
}

pub fn (_ &ProtocolDefaults) dialog_destroy(dialog &Dialog) {
	panic('Wayland Protocol.dialog_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) get_decoration(toplevel &Toplevel) Decoration {
	panic('Wayland Protocol.get_decoration is unbound')
}

pub fn (_ &ProtocolDefaults) decoration_set_mode(decoration &Decoration, mode XdgDecorationMode) {
	panic('Wayland Protocol.decoration_set_mode is unbound')
}

pub fn (_ &ProtocolDefaults) decoration_destroy(decoration &Decoration) {
	panic('Wayland Protocol.decoration_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_set_parent(toplevel &Toplevel, parent ?&Toplevel) {
	panic('Wayland Protocol.toplevel_set_parent is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_set_min_size(toplevel &Toplevel, size IntSize) {
	panic('Wayland Protocol.toplevel_set_min_size is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_set_max_size(toplevel &Toplevel, size IntSize) {
	panic('Wayland Protocol.toplevel_set_max_size is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_set_title(toplevel &Toplevel, title &string) {
	panic('Wayland Protocol.toplevel_set_title is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_set_app_id(toplevel &Toplevel, app_id &string) {
	panic('Wayland Protocol.toplevel_set_app_id is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_set_minimized(toplevel &Toplevel) {
	panic('Wayland Protocol.toplevel_set_minimized is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_set_maximized(toplevel &Toplevel) {
	panic('Wayland Protocol.toplevel_set_maximized is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_unset_maximized(toplevel &Toplevel) {
	panic('Wayland Protocol.toplevel_unset_maximized is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_set_fullscreen(toplevel &Toplevel, output ?&OutputHandle) {
	panic('Wayland Protocol.toplevel_set_fullscreen is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_unset_fullscreen(toplevel &Toplevel) {
	panic('Wayland Protocol.toplevel_unset_fullscreen is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_show_window_menu(toplevel &Toplevel, seat &Seat, serial u32, position IntPoint) {
	panic('Wayland Protocol.toplevel_show_window_menu is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_move(toplevel &Toplevel, seat &Seat, serial u32) {
	panic('Wayland Protocol.toplevel_move is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_resize(toplevel &Toplevel, seat &Seat, serial u32, edge XdgResizeEdge) {
	panic('Wayland Protocol.toplevel_resize is unbound')
}

pub fn (_ &ProtocolDefaults) toplevel_destroy(toplevel &Toplevel) {
	panic('Wayland Protocol.toplevel_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) get_fractional_scale(surface &Surface) FractionalScale {
	panic('Wayland Protocol.get_fractional_scale is unbound')
}

pub fn (_ &ProtocolDefaults) get_viewport(surface &Surface) Viewport {
	panic('Wayland Protocol.get_viewport is unbound')
}

pub fn (_ &ProtocolDefaults) viewport_set_destination(viewport &Viewport, size IntSize) {
	panic('Wayland Protocol.viewport_set_destination is unbound')
}

pub fn (_ &ProtocolDefaults) viewport_destroy(viewport &Viewport) {
	panic('Wayland Protocol.viewport_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) get_background_effect(surface &Surface) BackgroundEffect {
	panic('Wayland Protocol.get_background_effect is unbound')
}

pub fn (_ &ProtocolDefaults) background_set_blur_region(effect &BackgroundEffect, region ?&Region) {
	panic('Wayland Protocol.background_set_blur_region is unbound')
}

pub fn (_ &ProtocolDefaults) background_destroy(effect &BackgroundEffect) {
	panic('Wayland Protocol.background_destroy is unbound')
}

pub fn (_ &ProtocolDefaults) create_blur(surface &Surface) Blur {
	panic('Wayland Protocol.create_blur is unbound')
}

pub fn (_ &ProtocolDefaults) blur_commit(blur &Blur) {
	panic('Wayland Protocol.blur_commit is unbound')
}

pub fn (_ &ProtocolDefaults) blur_release(blur &Blur) {
	panic('Wayland Protocol.blur_release is unbound')
}

pub fn (_ &ProtocolDefaults) blur_unset(surface &Surface) {
	panic('Wayland Protocol.blur_unset is unbound')
}

pub fn (_ &ProtocolDefaults) get_activation_token(surface_id u64) ActivationToken {
	panic('Wayland Protocol.get_activation_token is unbound')
}

pub fn (_ &ProtocolDefaults) activation_set_app_id(token &ActivationToken, app_id &string) {
	panic('Wayland Protocol.activation_set_app_id is unbound')
}

pub fn (_ &ProtocolDefaults) activation_set_serial(token &ActivationToken, serial u32, seat &Seat) {
	panic('Wayland Protocol.activation_set_serial is unbound')
}

pub fn (_ &ProtocolDefaults) activation_set_surface(token &ActivationToken, surface &Surface) {
	panic('Wayland Protocol.activation_set_surface is unbound')
}

pub fn (_ &ProtocolDefaults) activation_commit(token &ActivationToken) {
	panic('Wayland Protocol.activation_commit is unbound')
}

pub fn (_ &ProtocolDefaults) system_bell_ring(surface ?&Surface) {
	panic('Wayland Protocol.system_bell_ring is unbound')
}

pub fn (_ &ProtocolDefaults) log_warning(message &string) {
	panic('Wayland Protocol.log_warning is unbound')
}

pub fn (_ &ProtocolDefaults) log_info(message &string) {
	panic('Wayland Protocol.log_info is unbound')
}

pub fn (_ &ProtocolDefaults) log_debug(message &string) {
	panic('Wayland Protocol.log_debug is unbound')
}

pub fn (_ &ProtocolDefaults) new_renderer(context GpuContext, raw &RawWindow, config RendererConfig, hint ?CompositorGpuHint) !RendererOwner {
	panic('Wayland Protocol.new_renderer is unbound')
}

pub fn (_ &ProtocolDefaults) new_accessibility(activation TrivialActivationHandler, action TrivialActionHandler, deactivation TrivialDeactivationHandler) AccessibilityOwner {
	panic('Wayland Protocol.new_accessibility is unbound')
}

pub fn (_ &ProtocolDefaults) capture_frame_signal(at i64) ?i64 {
	panic('Wayland Protocol.capture_frame_signal is unbound')
}

pub fn (_ &ProtocolDefaults) now() i64 { panic('Wayland Protocol.now is unbound') }

struct ProtocolHolder implements Owned {
	values []Protocol
}

pub struct Api implements Owned, IClone, Drop {
	owner Shared[ProtocolHolder]
}

pub fn protocol[B](bindings B) Api {
	return Api{ owner: shared(ProtocolHolder{ values: [Protocol(bindings)] }) }
}

pub fn (value &Api) clone() Api { return Api{ owner: value.owner.clone() } }

pub fn (value &'a Api) get['a]() &'a Protocol { return &value.owner.get().values[0] }

@[markused]
pub fn (mut value Api) drop() { value.owner.drop() }

pub interface Renderer {
mut:
	max_texture_size() u32
	set_subpixel_layout(bgr bool)
	update_drawable_size(size IntSize)
	update_transparency(transparent bool)
	device_lost() bool
	recover(raw &RawWindow) !RecoveryCompleted
	draw(scene &Scene) bool
	needs_redraw() bool
	sprite_atlas() Shared[PlatformAtlas]
	gpu_specs() ?GpuSpecs
}

pub struct RendererOwner implements Owned, Drop {
mut:
	values []Renderer
}

pub fn renderer[R](value R) RendererOwner { return RendererOwner{ values: [Renderer(value)] } }

@[markused]
pub fn (mut value RendererOwner) drop() { value.values = []Renderer{} }

pub interface InputHandler {
mut:
	query_accepts_text_input() bool
	replace_text_in_range(range ?TextRange, text &string)
	replace_and_mark_text_in_range(range ?TextRange, text &string, selected ?TextRange)
	unmark_text()
	marked_text_range() ?TextRange
	ime_candidate_bounds() ?Bounds
}

pub struct InputHandlerOwner implements Owned, Drop {
mut:
	values []InputHandler
}

pub fn input_handler[H](value H) InputHandlerOwner {
	return InputHandlerOwner{ values: [InputHandler(value)] }
}

@[markused]
pub fn (mut value InputHandlerOwner) drop() { value.values = []InputHandler{} }

pub interface Accessibility {
mut:
	update_window_focus_state(focused bool)
	update_if_active(update TreeUpdate)
}

pub struct AccessibilityOwner implements Owned, Drop {
mut:
	values []Accessibility
}

pub fn accessibility[A](value A) AccessibilityOwner {
	return AccessibilityOwner{ values: [Accessibility(value)] }
}

@[markused]
pub fn (mut value AccessibilityOwner) drop() { value.values = []Accessibility{} }

pub interface Client {
	drop_window(id u64)
	window(id u64) ?WaylandWindowStatePtr
	schedule_frame_retry(id u64)
	ime_enabled() ?bool
	enable_ime()
	disable_ime()
	sole_output() ?OutputEntry
	mouse_location() ?Point
	modifiers() Modifiers
	capslock() Capslock
	activation_context() ?ActivationContext
	mouse_press_serial() u32
	start_external_drag(surface &Surface, payload &ExternalDragPayload) bool
	update_ime_position(bounds Bounds)
	supports_dual_source_blending() bool
}

struct ClientHolder implements Owned {
	values []Client
}

pub struct ClientOwner implements Owned, IClone, Drop {
	owner Shared[ClientHolder]
}

pub fn client[C](value C) ClientOwner {
	return ClientOwner{ owner: shared(ClientHolder{ values: [Client(value)] }) }
}

pub fn (value &ClientOwner) clone() ClientOwner { return ClientOwner{ owner: value.owner.clone() } }

pub fn (value &'a ClientOwner) get['a]() &'a Client { return &value.owner.get().values[0] }

pub fn (value &ClientOwner) downgrade() ClientLink {
	return ClientLink{ owner: value.owner.downgrade() }
}

@[markused]
pub fn (mut value ClientOwner) drop() { value.owner.drop() }

pub struct ClientLink implements Owned, IClone, Drop {
	owner Weak[ClientHolder]
}

pub fn (value &ClientLink) clone() ClientLink { return ClientLink{ owner: value.owner.clone() } }

pub fn (value &ClientLink) upgrade() ?ClientOwner {
	if owner := value.owner.upgrade() { return ClientOwner{ owner: owner } }
	return none
}

pub fn (value &ClientLink) require() ClientOwner {
	return value.upgrade() or { panic('Wayland client is unavailable') }
}

@[markused]
pub fn (mut value ClientLink) drop() { value.owner.drop() }

pub interface Executor {
	// Enqueue for a later UI turn. The executor owns and drops cancelled jobs.
	enqueue(job DeferredJob)
}

struct ExecutorHolder implements Owned {
	values []Executor
}

pub struct ExecutorOwner implements Owned, IClone, Drop {
	owner Shared[ExecutorHolder]
}

pub fn executor[E](value E) ExecutorOwner {
	return ExecutorOwner{ owner: shared(ExecutorHolder{ values: [Executor(value)] }) }
}

pub fn (value &ExecutorOwner) clone() ExecutorOwner {
	return ExecutorOwner{ owner: value.owner.clone() }
}

pub fn (value &ExecutorOwner) enqueue(job DeferredJob) { value.owner.get().values[0].enqueue(job) }

@[markused]
pub fn (mut value ExecutorOwner) drop() { value.owner.drop() }

pub interface FramePing {
	ping()
}

struct PingHolder implements Owned {
	values []FramePing
}

pub struct PingOwner implements Owned, IClone, Drop {
	owner Shared[PingHolder]
}

pub fn frame_ping[P](value P) PingOwner {
	return PingOwner{ owner: shared(PingHolder{ values: [FramePing(value)] }) }
}

pub fn (value &PingOwner) clone() PingOwner { return PingOwner{ owner: value.owner.clone() } }

pub fn (value &PingOwner) ping() { value.owner.get().values[0].ping() }

@[markused]
pub fn (mut value PingOwner) drop() { value.owner.drop() }

pub struct Globals implements Owned, IClone, Drop {
pub:
	api                        Api
	executor                   ExecutorOwner
	frame_ping                 PingOwner
	seat                       Seat
	layer_shell                bool
	dialog                     bool
	decoration_manager         bool
	fractional_scale_manager   bool
	viewporter                 bool
	background_effects_manager bool
	kde_blur_manager           bool
	activation                 bool
	system_bell                bool
}

@[markused]
pub fn (mut value Globals) drop() {
	value.api.drop()
	value.executor.drop()
	value.frame_ping.drop()
	value.seat.drop()
}

pub fn (value &Globals) clone() Globals {
	return Globals{ api: value.api.clone(), executor: value.executor.clone(), frame_ping: value.frame_ping.clone(), seat: value.seat.clone(), layer_shell: value.layer_shell, dialog: value.dialog, decoration_manager: value.decoration_manager, fractional_scale_manager: value.fractional_scale_manager, viewporter: value.viewporter, background_effects_manager: value.background_effects_manager, kde_blur_manager: value.kde_blur_manager, activation: value.activation, system_bell: value.system_bell }
}
