// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

__global (
	allocated      [32]int
	released       [32]int
	native_order   []int
	next_native_id u64
)

fn reset_native() {
	for i in 0 .. 32 {
		allocated[i] = 0
		released[i] = 0
	}
	native_order = []int{}
	next_native_id = 1
}

fn release_test_native(pointer voidptr) {
	kind := unsafe { *(&int(pointer)) }
	released[kind]++
	native_order << kind
	unsafe { free(pointer) }
}

fn native_handle(kind int) NativeResource {
	pointer := unsafe { malloc(8) }
	unsafe { *(&int(pointer)) = kind }
	allocated[kind]++
	return native_resource(pointer, release_test_native)
}

fn native_proxy(kind int, version u32) Proxy {
	id := next_native_id
	next_native_id++
	return proxy(native_handle(kind), id, version)
}

struct TestError implements IError, Owned, Drop {
mut:
	native  NativeResource
	message string
}

fn (err &TestError) msg() string { return err.message.clone() }

fn (_ &TestError) code() int { return 1 }

@[markused]
fn (mut err TestError) drop() {
	err.native.drop()
	err.message = ''
}

fn native_error(text string) IError { return TestError{ native: native_handle(25), message: text } }

struct Call implements Owned, IClone {
	name    string
	handle  u64
	other   u64
	numbers []i64
	rect    IntBounds
	text    string
	flag    bool
}

struct TestState implements Owned, Drop {
mut:
	calls           []Call
	jobs            []DeferredJob
	windows         map[u64]WeakWindowState
	fail_renderer   bool
	device_lost     bool
	fail_recover    bool
	draw_ok         bool = true
	needs_redraw    bool
	capture_signal  bool = true
	display_missing bool
	surface_version u32 = 6
	popup_version   u32 = 3
	ime             ?bool
	accepts_text    bool = true
	marked          ?TextRange
	sole_outputs    []OutputEntry
	activation      []ActivationContext
}

@[markused]
fn (mut state TestState) drop() {
	state.jobs = []DeferredJob{}
	state.windows = map[u64]WeakWindowState{}
	state.calls = []Call{}
	state.sole_outputs = []OutputEntry{}
	state.activation = []ActivationContext{}
}

fn record(state &Cell[TestState], call Call) {
	mut guard := state.write()
	defer { guard.drop() }
	mut data := unsafe { guard.get() }
	data.calls << call
}

fn calls(state &Cell[TestState], name string) []Call {
	mut guard := state.read()
	defer { guard.drop() }
	mut found := []Call{}
	for call in guard.get().calls { if call.name == name { found << call.clone() } }
	return found
}

fn names(state &Cell[TestState]) []string {
	mut guard := state.read()
	defer { guard.drop() }
	return guard.get().calls.map(it.name.clone())
}

fn clear_calls(state &Cell[TestState]) {
	mut guard := state.write()
	defer { guard.drop() }
	mut data := unsafe { guard.get() }
	data.calls = []Call{}
}

fn run_jobs(state &Cell[TestState]) {
	for {
		mut guard := state.write()
		mut data := unsafe { guard.get() }
		if data.jobs.len == 0 {
			guard.drop()
			break
		}
		mut jobs := []DeferredJob{}
		for data.jobs.len > 0 { jobs << data.jobs.pop() }
		data.jobs = []DeferredJob{}
		guard.drop()
		for i := jobs.len - 1; i >= 0; i-- { jobs[i].run() }
		release_owned(jobs)
	}
}

fn cancel_jobs(state &Cell[TestState]) {
	mut guard := state.write()
	defer { guard.drop() }
	mut data := unsafe { guard.get() }
	data.jobs = []DeferredJob{}
}

struct TestProtocol implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
}

@[markused]
fn (mut api TestProtocol) drop() {
	api.native.drop()
	api.state.drop()
}

fn (api &TestProtocol) record(call Call) { record(&api.state, call) }

fn (api &TestProtocol) create_surface() Surface {
	mut guard := api.state.read()
	version := guard.get().surface_version
	guard.drop()
	value := Surface{ proxy: native_proxy(0, version) }
	api.record(Call{ name: 'create_surface', handle: value.id() })
	return value
}

fn (api &TestProtocol) surface_destroy(surface &Surface) {
	api.record(Call{ name: 'surface_destroy', handle: surface.id(), numbers: [i64(released[17])] })
}

fn (api &TestProtocol) surface_commit(surface &Surface) {
	api.record(Call{ name: 'surface_commit', handle: surface.id() })
}

fn (api &TestProtocol) surface_frame(surface &Surface) FrameCallbackHandle {
	version := u32(1)
	value := FrameCallbackHandle{ proxy: native_proxy(11, version) }
	api.record(Call{ name: 'surface_frame', handle: surface.id(), flag: true })
	return value
}

fn (api &TestProtocol) surface_set_buffer_scale(surface &Surface, scale int) {
	api.record(Call{ name: 'surface_set_buffer_scale', handle: surface.id(), numbers: [i64(scale)] })
}

fn (api &TestProtocol) surface_set_input_region(surface &Surface, region ?&Region) {
	api.record(Call{ name: 'surface_set_input_region', handle: surface.id(), other: if target_value := region {
		target_value.id()
	} else {
		u64(0)
	} })
}

fn (api &TestProtocol) surface_set_opaque_region(surface &Surface, region ?&Region) {
	api.record(Call{ name: 'surface_set_opaque_region', handle: surface.id(), other: if target_value := region {
		target_value.id()
	} else {
		u64(0)
	} })
}

fn (api &TestProtocol) create_region() Region {
	version := u32(1)
	value := Region{ proxy: native_proxy(12, version) }
	api.record(Call{ name: 'create_region', handle: value.id() })
	return value
}

fn (api &TestProtocol) region_add(region &Region, area IntBounds) {
	api.record(Call{ name: 'region_add', handle: region.id(), rect: area })
}

fn (api &TestProtocol) region_destroy(region &Region) {
	api.record(Call{ name: 'region_destroy', handle: region.id() })
}

fn (api &TestProtocol) get_xdg_surface(surface &Surface) XdgSurface {
	version := u32(1)
	value := XdgSurface{ proxy: native_proxy(1, version) }
	api.record(Call{ name: 'get_xdg_surface', handle: surface.id(), flag: true })
	return value
}

fn (api &TestProtocol) get_toplevel(surface &XdgSurface) Toplevel {
	version := u32(1)
	value := Toplevel{ proxy: native_proxy(2, version) }
	api.record(Call{ name: 'get_toplevel', handle: surface.id(), flag: true })
	return value
}

fn (api &TestProtocol) xdg_ack_configure(surface &XdgSurface, serial u32) {
	api.record(Call{ name: 'xdg_ack_configure', handle: surface.id(), numbers: [i64(serial)] })
}

fn (api &TestProtocol) xdg_set_geometry(surface &XdgSurface, area IntBounds) {
	api.record(Call{ name: 'xdg_set_geometry', handle: surface.id(), rect: area })
}

fn (api &TestProtocol) xdg_destroy(surface &XdgSurface) {
	api.record(Call{ name: 'xdg_destroy', handle: surface.id() })
}

fn (api &TestProtocol) get_layer_surface(surface &Surface, target ?&OutputHandle, layer Layer, namespace &string) LayerSurface {
	version := u32(1)
	value := LayerSurface{ proxy: native_proxy(5, version) }
	api.record(Call{ name: 'get_layer_surface', handle: surface.id(), other: if target_value := target {
		target_value.id()
	} else {
		u64(0)
	}, text: namespace.clone(), numbers: [i64(layer)], flag: true })
	return value
}

fn (api &TestProtocol) layer_set_size(surface &LayerSurface, width u32, height u32) {
	api.record(Call{ name: 'layer_set_size', handle: surface.id(), numbers: [
		i64(width),
		i64(height),
	] })
}

fn (api &TestProtocol) layer_set_anchor(surface &LayerSurface, anchor Anchor) {
	api.record(Call{ name: 'layer_set_anchor', handle: surface.id(), numbers: [i64(anchor.bits)] })
}

fn (api &TestProtocol) layer_set_keyboard_interactivity(surface &LayerSurface, kind KeyboardInteractivity) {
	api.record(Call{ name: 'layer_set_keyboard_interactivity', handle: surface.id(), numbers: [i64(kind)] })
}

fn (api &TestProtocol) layer_set_margin(surface &LayerSurface, top int, right int, bottom int, left int) {
	api.record(Call{ name: 'layer_set_margin', handle: surface.id(), numbers: [
		i64(top),
		i64(right),
		i64(bottom),
		i64(left),
	] })
}

fn (api &TestProtocol) layer_set_exclusive_zone(surface &LayerSurface, zone int) {
	api.record(Call{ name: 'layer_set_exclusive_zone', handle: surface.id(), numbers: [i64(zone)] })
}

fn (api &TestProtocol) layer_set_exclusive_edge(surface &LayerSurface, edge Anchor) {
	api.record(Call{ name: 'layer_set_exclusive_edge', handle: surface.id(), numbers: [i64(edge.bits)] })
}

fn (api &TestProtocol) layer_get_popup(surface &LayerSurface, popup &Popup) {
	api.record(Call{ name: 'layer_get_popup', handle: surface.id(), other: popup.id() })
}

fn (api &TestProtocol) layer_ack_configure(surface &LayerSurface, serial u32) {
	api.record(Call{ name: 'layer_ack_configure', handle: surface.id(), numbers: [i64(serial)] })
}

fn (api &TestProtocol) layer_destroy(surface &LayerSurface) {
	api.record(Call{ name: 'layer_destroy', handle: surface.id() })
}

fn (api &TestProtocol) create_positioner() Positioner {
	version := u32(1)
	value := Positioner{ proxy: native_proxy(7, version) }
	api.record(Call{ name: 'create_positioner', handle: value.id() })
	return value
}

fn (api &TestProtocol) positioner_set_size(positioner &Positioner, size IntSize) {
	api.record(Call{ name: 'positioner_set_size', handle: positioner.id(), rect: IntBounds{ size: size } })
}

fn (api &TestProtocol) positioner_set_anchor_rect(positioner &Positioner, rect IntBounds) {
	api.record(Call{ name: 'positioner_set_anchor_rect', handle: positioner.id(), rect: rect })
}

fn (api &TestProtocol) positioner_set_anchor(positioner &Positioner, anchor PopupAnchor) {
	api.record(Call{ name: 'positioner_set_anchor', handle: positioner.id(), numbers: [i64(anchor)] })
}

fn (api &TestProtocol) positioner_set_gravity(positioner &Positioner, gravity PopupAnchor) {
	api.record(Call{ name: 'positioner_set_gravity', handle: positioner.id(), numbers: [i64(gravity)] })
}

fn (api &TestProtocol) positioner_set_constraint_adjustment(positioner &Positioner, constraints u32) {
	api.record(Call{ name: 'positioner_set_constraint_adjustment', handle: positioner.id(), numbers: [i64(constraints)] })
}

fn (api &TestProtocol) positioner_set_offset(positioner &Positioner, offset IntPoint) {
	api.record(Call{ name: 'positioner_set_offset', handle: positioner.id(), rect: IntBounds{ origin: offset } })
}

fn (api &TestProtocol) positioner_destroy(positioner &Positioner) {
	api.record(Call{ name: 'positioner_destroy', handle: positioner.id() })
}

fn (api &TestProtocol) get_popup(surface &XdgSurface, parent ?&XdgSurface, positioner &Positioner) Popup {
	mut guard := api.state.read()
	version := guard.get().popup_version
	guard.drop()
	value := Popup{ proxy: native_proxy(6, version) }
	api.record(Call{ name: 'get_popup', handle: surface.id(), other: if target_value := parent {
		target_value.id()
	} else {
		u64(0)
	}, numbers: [i64(positioner.id())], flag: true })
	return value
}

fn (api &TestProtocol) popup_grab(popup &Popup, seat &Seat, serial u32) {
	api.record(Call{ name: 'popup_grab', handle: popup.id(), other: seat.id(), numbers: [i64(serial)] })
}

fn (api &TestProtocol) popup_reposition(popup &Popup, positioner &Positioner, token u32) {
	api.record(Call{ name: 'popup_reposition', handle: popup.id(), other: positioner.id(), numbers: [i64(token)] })
}

fn (api &TestProtocol) popup_destroy(popup &Popup) {
	api.record(Call{ name: 'popup_destroy', handle: popup.id() })
}

fn (api &TestProtocol) get_dialog(toplevel &Toplevel) Dialog {
	version := u32(1)
	value := Dialog{ proxy: native_proxy(4, version) }
	api.record(Call{ name: 'get_dialog', handle: toplevel.id(), flag: true })
	return value
}

fn (api &TestProtocol) dialog_set_modal(dialog &Dialog) {
	api.record(Call{ name: 'dialog_set_modal', handle: dialog.id() })
}

fn (api &TestProtocol) dialog_destroy(dialog &Dialog) {
	api.record(Call{ name: 'dialog_destroy', handle: dialog.id() })
}

fn (api &TestProtocol) get_decoration(toplevel &Toplevel) Decoration {
	version := u32(1)
	value := Decoration{ proxy: native_proxy(3, version) }
	api.record(Call{ name: 'get_decoration', handle: toplevel.id(), flag: true })
	return value
}

fn (api &TestProtocol) decoration_set_mode(decoration &Decoration, mode XdgDecorationMode) {
	api.record(Call{ name: 'decoration_set_mode', handle: decoration.id(), numbers: [i64(mode)] })
}

fn (api &TestProtocol) decoration_destroy(decoration &Decoration) {
	api.record(Call{ name: 'decoration_destroy', handle: decoration.id(), numbers: [i64(released[17])] })
}

fn (api &TestProtocol) toplevel_set_parent(toplevel &Toplevel, parent ?&Toplevel) {
	api.record(Call{ name: 'toplevel_set_parent', handle: toplevel.id(), other: if target_value := parent {
		target_value.id()
	} else {
		u64(0)
	} })
}

fn (api &TestProtocol) toplevel_set_min_size(toplevel &Toplevel, size IntSize) {
	api.record(Call{ name: 'toplevel_set_min_size', handle: toplevel.id(), rect: IntBounds{ size: size } })
}

fn (api &TestProtocol) toplevel_set_max_size(toplevel &Toplevel, size IntSize) {
	api.record(Call{ name: 'toplevel_set_max_size', handle: toplevel.id(), rect: IntBounds{ size: size } })
}

fn (api &TestProtocol) toplevel_set_title(toplevel &Toplevel, title &string) {
	api.record(Call{ name: 'toplevel_set_title', handle: toplevel.id(), text: title.clone() })
}

fn (api &TestProtocol) toplevel_set_app_id(toplevel &Toplevel, app_id &string) {
	api.record(Call{ name: 'toplevel_set_app_id', handle: toplevel.id(), text: app_id.clone() })
}

fn (api &TestProtocol) toplevel_set_minimized(toplevel &Toplevel) {
	api.record(Call{ name: 'toplevel_set_minimized', handle: toplevel.id() })
}

fn (api &TestProtocol) toplevel_set_maximized(toplevel &Toplevel) {
	api.record(Call{ name: 'toplevel_set_maximized', handle: toplevel.id() })
}

fn (api &TestProtocol) toplevel_unset_maximized(toplevel &Toplevel) {
	api.record(Call{ name: 'toplevel_unset_maximized', handle: toplevel.id() })
}

fn (api &TestProtocol) toplevel_set_fullscreen(toplevel &Toplevel, output ?&OutputHandle) {
	api.record(Call{ name: 'toplevel_set_fullscreen', handle: toplevel.id(), other: if target_value := output {
		target_value.id()
	} else {
		u64(0)
	} })
}

fn (api &TestProtocol) toplevel_unset_fullscreen(toplevel &Toplevel) {
	api.record(Call{ name: 'toplevel_unset_fullscreen', handle: toplevel.id() })
}

fn (api &TestProtocol) toplevel_show_window_menu(toplevel &Toplevel, seat &Seat, serial u32, position IntPoint) {
	api.record(Call{ name: 'toplevel_show_window_menu', handle: toplevel.id(), other: seat.id(), rect: IntBounds{ origin: position }, numbers: [i64(serial)] })
}

fn (api &TestProtocol) toplevel_move(toplevel &Toplevel, seat &Seat, serial u32) {
	api.record(Call{ name: 'toplevel_move', handle: toplevel.id(), other: seat.id(), numbers: [i64(serial)] })
}

fn (api &TestProtocol) toplevel_resize(toplevel &Toplevel, seat &Seat, serial u32, edge XdgResizeEdge) {
	api.record(Call{ name: 'toplevel_resize', handle: toplevel.id(), other: seat.id(), numbers: [
		i64(serial),
		i64(edge),
	] })
}

fn (api &TestProtocol) toplevel_destroy(toplevel &Toplevel) {
	api.record(Call{ name: 'toplevel_destroy', handle: toplevel.id() })
}

fn (api &TestProtocol) get_fractional_scale(surface &Surface) FractionalScale {
	version := u32(1)
	value := FractionalScale{ proxy: native_proxy(16, version) }
	api.record(Call{ name: 'get_fractional_scale', handle: surface.id(), flag: true })
	return value
}

fn (api &TestProtocol) get_viewport(surface &Surface) Viewport {
	version := u32(1)
	value := Viewport{ proxy: native_proxy(8, version) }
	api.record(Call{ name: 'get_viewport', handle: surface.id(), flag: true })
	return value
}

fn (api &TestProtocol) viewport_set_destination(viewport &Viewport, size IntSize) {
	api.record(Call{ name: 'viewport_set_destination', handle: viewport.id(), rect: IntBounds{ size: size } })
}

fn (api &TestProtocol) viewport_destroy(viewport &Viewport) {
	api.record(Call{ name: 'viewport_destroy', handle: viewport.id() })
}

fn (api &TestProtocol) get_background_effect(surface &Surface) BackgroundEffect {
	version := u32(1)
	value := BackgroundEffect{ proxy: native_proxy(10, version) }
	api.record(Call{ name: 'get_background_effect', handle: surface.id(), flag: true })
	return value
}

fn (api &TestProtocol) background_set_blur_region(effect &BackgroundEffect, region ?&Region) {
	api.record(Call{ name: 'background_set_blur_region', handle: effect.id(), other: if target_value := region {
		target_value.id()
	} else {
		u64(0)
	} })
}

fn (api &TestProtocol) background_destroy(effect &BackgroundEffect) {
	api.record(Call{ name: 'background_destroy', handle: effect.id() })
}

fn (api &TestProtocol) create_blur(surface &Surface) Blur {
	version := u32(1)
	value := Blur{ proxy: native_proxy(9, version) }
	api.record(Call{ name: 'create_blur', handle: surface.id(), flag: true })
	return value
}

fn (api &TestProtocol) blur_commit(blur &Blur) {
	api.record(Call{ name: 'blur_commit', handle: blur.id() })
}

fn (api &TestProtocol) blur_release(blur &Blur) {
	api.record(Call{ name: 'blur_release', handle: blur.id() })
}

fn (api &TestProtocol) blur_unset(surface &Surface) {
	api.record(Call{ name: 'blur_unset', handle: surface.id() })
}

fn (api &TestProtocol) get_activation_token(surface_id u64) ActivationToken {
	version := u32(1)
	value := ActivationToken{ proxy: native_proxy(13, version) }
	api.record(Call{ name: 'get_activation_token', numbers: [i64(surface_id)], handle: value.id() })
	return value
}

fn (api &TestProtocol) activation_set_app_id(token &ActivationToken, app_id &string) {
	api.record(Call{ name: 'activation_set_app_id', handle: token.id(), text: app_id.clone() })
}

fn (api &TestProtocol) activation_set_serial(token &ActivationToken, serial u32, seat &Seat) {
	api.record(Call{ name: 'activation_set_serial', handle: token.id(), other: seat.id(), numbers: [i64(serial)] })
}

fn (api &TestProtocol) activation_set_surface(token &ActivationToken, surface &Surface) {
	api.record(Call{ name: 'activation_set_surface', handle: token.id(), other: surface.id() })
}

fn (api &TestProtocol) activation_commit(token &ActivationToken) {
	api.record(Call{ name: 'activation_commit', handle: token.id() })
}

fn (api &TestProtocol) system_bell_ring(surface ?&Surface) {
	api.record(Call{ name: 'system_bell_ring', other: if target_value := surface {
		target_value.id()
	} else {
		u64(0)
	} })
}

fn (api &TestProtocol) log_warning(message &string) {
	api.record(Call{ name: 'log_warning', text: message.clone() })
}

fn (api &TestProtocol) log_info(message &string) {
	api.record(Call{ name: 'log_info', text: message.clone() })
}

fn (api &TestProtocol) log_debug(message &string) {
	api.record(Call{ name: 'log_debug', text: message.clone() })
}

fn (api &TestProtocol) surface_display(_ &Surface) ?voidptr {
	mut guard := api.state.read()
	defer { guard.drop() }
	if guard.get().display_missing { return none }
	return api.native.address()
}

fn (api &TestProtocol) capture_frame_signal(at i64) ?i64 {
	mut guard := api.state.read()
	defer { guard.drop() }
	if !guard.get().capture_signal { return none }
	return at
}

fn (_ &TestProtocol) now() i64 { return 4242 }

fn (api &TestProtocol) new_renderer(context GpuContext, raw &RawWindow, config RendererConfig, hint ?CompositorGpuHint) !RendererOwner {
	assert !isnil(raw.window) && !isnil(raw.display)
	api.record(Call{ name: 'new_renderer', rect: IntBounds{ size: config.size }, flag: config.transparent, numbers: [i64(int(config.prefer_mailbox))] })
	mut guard := api.state.read()
	failed := guard.get().fail_renderer
	guard.drop()
	release_owned(hint)
	if failed {
		release_owned(context)
		return native_error('renderer construction failed')
	}
	return renderer(TestRenderer{ state: api.state.clone(), native: native_handle(17), context: context, atlas: shared(PlatformAtlas{ native: native_handle(24) }) })
}

struct TestRenderer implements Owned, Drop {
mut:
	state   Cell[TestState]
	native  NativeResource
	context GpuContext
	atlas   Shared[PlatformAtlas]
}

@[markused]
fn (mut renderer TestRenderer) drop() {
	renderer.native.drop()
	renderer.context.native.drop()
	renderer.atlas.drop()
	renderer.state.drop()
}

fn (_ &TestRenderer) max_texture_size() u32 { return 8192 }

fn (mut renderer TestRenderer) set_subpixel_layout(bgr bool) {
	record(&renderer.state, Call{ name: 'renderer_subpixel', flag: bgr })
}

fn (mut renderer TestRenderer) update_drawable_size(size IntSize) {
	record(&renderer.state, Call{ name: 'renderer_size', rect: IntBounds{ size: size } })
}

fn (mut renderer TestRenderer) update_transparency(transparent bool) {
	record(&renderer.state, Call{ name: 'renderer_transparency', flag: transparent })
}

fn (mut renderer TestRenderer) device_lost() bool {
	mut guard := renderer.state.read()
	defer { guard.drop() }
	return guard.get().device_lost
}

fn (mut renderer TestRenderer) recover(_ &RawWindow) !RecoveryCompleted {
	record(&renderer.state, Call{ name: 'renderer_recover' })
	mut guard := renderer.state.read()
	failed := guard.get().fail_recover
	guard.drop()
	if failed { return native_error('recover failed') }
	return RecoveryCompleted{}
}

fn (mut renderer TestRenderer) draw(scene &Scene) bool {
	record(&renderer.state, Call{ name: 'renderer_draw', text: scene.payload.clone() })
	mut guard := renderer.state.read()
	defer { guard.drop() }
	return guard.get().draw_ok
}

fn (mut renderer TestRenderer) needs_redraw() bool {
	mut guard := renderer.state.read()
	defer { guard.drop() }
	return guard.get().needs_redraw
}

fn (mut renderer TestRenderer) sprite_atlas() Shared[PlatformAtlas] {
	return renderer.atlas.clone()
}

fn (_ &TestRenderer) gpu_specs() ?GpuSpecs { return GpuSpecs{ payload: 'GPU'.repeat(2) } }

struct TestInput implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
	owner  WeakWindowState
}

@[markused]
fn (mut handler TestInput) drop() {
	handler.native.drop()
	handler.owner.drop()
	handler.state.drop()
}

fn (mut handler TestInput) query_accepts_text_input() bool {
	if mut owner := handler.owner.upgrade() {
		assert owner.handle() > 0
		owner.drop()
	}
	record(&handler.state, Call{ name: 'query_accepts_text_input' })
	mut guard := handler.state.read()
	defer { guard.drop() }
	return guard.get().accepts_text
}

fn (mut handler TestInput) replace_text_in_range(range ?TextRange, text &string) {
	record(&handler.state, Call{ name: 'replace_text', text: text.clone(), numbers: if r := range {
		[i64(r.start), i64(r.end)]
	} else {
		[]i64{}
	} })
}

fn (mut handler TestInput) replace_and_mark_text_in_range(_ ?TextRange, text &string, _ ?TextRange) {
	record(&handler.state, Call{ name: 'replace_marked', text: text.clone() })
}

fn (mut handler TestInput) unmark_text() { record(&handler.state, Call{ name: 'unmark_text' }) }

fn (mut handler TestInput) marked_text_range() ?TextRange {
	mut guard := handler.state.read()
	defer { guard.drop() }
	if range := guard.get().marked { return TextRange{ start: range.start, end: range.end } }
	return none
}

fn (_ &TestInput) ime_candidate_bounds() ?Bounds {
	return Bounds{ origin: Point{ x: 4, y: 5 }, size: Size{ width: 6, height: 7 } }
}

struct TestAccessibility implements Owned, Drop {
mut:
	state        Cell[TestState]
	native       NativeResource
	activation   TrivialActivationHandler
	action       TrivialActionHandler
	deactivation TrivialDeactivationHandler
	active       bool
}

@[markused]
fn (mut adapter TestAccessibility) drop() {
	adapter.native.drop()
	adapter.activation.drop()
	adapter.action.drop()
	adapter.deactivation.drop()
	adapter.state.drop()
}

fn (mut adapter TestAccessibility) update_window_focus_state(focus bool) {
	adapter.active = focus
	record(&adapter.state, Call{ name: 'a11y_focus', flag: focus })
}

fn (mut adapter TestAccessibility) update_if_active(update TreeUpdate) {
	if adapter.active {
		record(&adapter.state, Call{ name: 'a11y_tree', text: update.payload.clone() })
	}
	release_owned(update)
}

fn (api &TestProtocol) new_accessibility(activation TrivialActivationHandler, action TrivialActionHandler, deactivation TrivialDeactivationHandler) AccessibilityOwner {
	return accessibility(TestAccessibility{ state: api.state.clone(), native: native_handle(26), activation: activation, action: action, deactivation: deactivation })
}

struct TestClient implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
}

@[markused]
fn (mut client TestClient) drop() {
	client.native.drop()
	client.state.drop()
}

fn (client &TestClient) drop_window(id u64) {
	record(&client.state, Call{ name: 'drop_window', handle: id })
	mut guard := client.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.windows.delete(id)
}

fn (client &TestClient) window(id u64) ?WaylandWindowStatePtr {
	mut guard := client.state.read()
	defer { guard.drop() }
	if id !in guard.get().windows { return none }
	return guard.get().windows[id].upgrade()
}

fn (client &TestClient) schedule_frame_retry(id u64) {
	record(&client.state, Call{ name: 'retry', handle: id })
}

fn (client &TestClient) ime_enabled() ?bool {
	mut guard := client.state.read()
	defer { guard.drop() }
	if value := guard.get().ime { return value }
	return none
}

fn (client &TestClient) enable_ime() {
	record(&client.state, Call{ name: 'enable_ime' })
	mut guard := client.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.ime = true
}

fn (client &TestClient) disable_ime() {
	record(&client.state, Call{ name: 'disable_ime' })
	mut guard := client.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.ime = false
}

fn (client &TestClient) sole_output() ?OutputEntry {
	mut guard := client.state.read()
	defer { guard.drop() }
	if guard.get().sole_outputs.len == 0 { return none }
	return guard.get().sole_outputs[0].clone()
}

fn (_ &TestClient) mouse_location() ?Point { return Point{ x: 12, y: 34 } }

fn (_ &TestClient) modifiers() Modifiers { return Modifiers{ shift: true } }

fn (_ &TestClient) capslock() Capslock { return Capslock{ on: true } }

fn (client &TestClient) activation_context() ?ActivationContext {
	mut guard := client.state.read()
	defer { guard.drop() }
	if guard.get().activation.len == 0 { return none }
	value := &guard.get().activation[0]
	return ActivationContext{ serial: value.serial, requesting_surface: value.requesting_surface.clone() }
}

fn (_ &TestClient) mouse_press_serial() u32 { return 99 }

fn (client &TestClient) start_external_drag(surface &Surface, payload &ExternalDragPayload) bool {
	record(&client.state, Call{ name: 'external_drag', handle: surface.id(), text: payload.payload.clone() })
	return true
}

fn (client &TestClient) update_ime_position(bounds Bounds) {
	record(&client.state, Call{ name: 'ime_position', rect: integer_bounds(bounds) })
}

fn (_ &TestClient) supports_dual_source_blending() bool { return true }

struct TestExecutor implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
}

@[markused]
fn (mut executor TestExecutor) drop() {
	executor.native.drop()
	executor.state.drop()
}

fn (executor &TestExecutor) enqueue(job DeferredJob) {
	mut guard := executor.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.jobs << job
}

struct TestPing implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
}

@[markused]
fn (mut ping TestPing) drop() {
	ping.native.drop()
	ping.state.drop()
}

fn (ping &TestPing) ping() { record(&ping.state, Call{ name: 'ping' }) }

struct Environment implements Owned, Drop {
mut:
	state    Cell[TestState]
	globals  Globals
	client   ClientOwner
	disposed bool
}

struct Features implements Copy {
	layer      bool = true
	dialog     bool = true
	decoration bool = true
	fractional bool
	viewporter bool = true
	background bool
	kde        bool
}

fn environment() Environment { return environment_with(Features{}) }

fn environment_with(features Features) Environment {
	state := cell(TestState{})
	return Environment{ state: state.clone(), client: client(TestClient{ state: state.clone(), native: native_handle(22) }), globals: Globals{ api: protocol(TestProtocol{ state: state.clone(), native: native_handle(19) }), executor: executor(TestExecutor{ state: state.clone(), native: native_handle(20) }), frame_ping: frame_ping(TestPing{ state: state, native: native_handle(21) }), seat: Seat{ proxy: native_proxy(14, 1) }, layer_shell: features.layer, dialog: features.dialog, decoration_manager: features.decoration, fractional_scale_manager: features.fractional, viewporter: features.viewporter, background_effects_manager: features.background, kde_blur_manager: features.kde, activation: true, system_bell: true } }
}

@[markused]
fn (mut env Environment) drop() {
	if env.disposed { return }
	env.disposed = true
	cancel_jobs(&env.state)
	env.globals.drop()
	env.client.drop()
	env.state.drop()
}

fn parameters(kind WindowKind) WindowParams {
	return WindowParams{ kind: kind, bounds: Bounds{ origin: Point{ x: 30, y: 40 }, size: Size{ width: 100, height: 80 } }, title: 'heap title ${next_native_id}', app_id: 'zed.${next_native_id}', layer: LayerOptions{ namespace: 'layer'.repeat(3), anchor: Anchor{ bits: 5 } }, window_min_size: Size{ width: 20, height: 10 } }
}

fn make_window(env &Environment, params WindowParams, parents []WaylandWindowStatePtr) !WaylandWindow {
	created := new_window(7, env.globals.clone(), GpuContext{ native: native_handle(23) }, CompositorGpuHint{ payload: 'hint'.repeat(3) }, env.client.downgrade(), params, .dark, parents, []PopupGrab{}, []OutputHandle{})!
	mut guard := env.state.write()
	mut state := unsafe { guard.get() }
	state.windows[created.id] = created.window.owner.downgrade()
	guard.drop()
	return created.take_window()
}

fn finish_window(mut window WaylandWindow, env &Environment) {
	window.drop()
	run_jobs(&env.state)
}

fn assert_all_released() {
	for i in 0 .. 32 {
		assert released[i] == allocated[i], 'native kind ${i}: released ${released[i]} of ${allocated[i]}'
	}
}

struct TestFrame implements Owned, Drop {
mut:
	state      Cell[TestState]
	owner      WeakWindowState
	native     NativeResource
	draw       bool
	reschedule bool
}

@[markused]
fn (mut callback TestFrame) drop() {
	callback.native.drop()
	callback.owner.drop()
	callback.state.drop()
}

fn (mut callback TestFrame) call(options RequestFrameOptions) {
	record(&callback.state, Call{ name: 'frame_callback', flag: options.force_render, numbers: [
		i64(int(options.require_presentation)),
		options.signal_at or { i64(-1) },
		i64(options.signal_source),
	] })
	if mut owner := callback.owner.upgrade() {
		if callback.reschedule { owner.schedule_frame() }
		if callback.draw { owner.draw_scene(&Scene{ payload: 'scene'.repeat(3) }) }
		owner.drop()
	}
}

struct TestVoid implements Owned, Drop {
mut:
	state   Cell[TestState]
	owner   WeakWindowState
	native  NativeResource
	name    string
	reenter bool
}

@[markused]
fn (mut callback TestVoid) drop() {
	callback.native.drop()
	callback.owner.drop()
	callback.state.drop()
	callback.name = ''
}

fn (mut callback TestVoid) call() {
	record(&callback.state, Call{ name: callback.name.clone() })
	if callback.reenter {
		if mut owner := callback.owner.upgrade() {
			assert owner.handle() == 7
			owner.schedule_frame()
			owner.drop()
		}
	}
}

struct TestResize implements Owned, Drop {
mut:
	state  Cell[TestState]
	owner  WeakWindowState
	native NativeResource
}

@[markused]
fn (mut callback TestResize) drop() {
	callback.native.drop()
	callback.owner.drop()
	callback.state.drop()
}

fn (mut callback TestResize) call(size Size, scale f32) {
	record(&callback.state, Call{ name: 'resize_callback', rect: IntBounds{ size: device_size(size, 1) }, numbers: [i64(scale * 100)] })
	if mut owner := callback.owner.upgrade() {
		assert owner.handle() == 7
		assert owner.window_geometry().size.width >= 0
		owner.drop()
	}
}

struct TestBool implements Owned, Drop {
mut:
	state  Cell[TestState]
	owner  WeakWindowState
	native NativeResource
	name   string
}

@[markused]
fn (mut callback TestBool) drop() {
	callback.native.drop()
	callback.owner.drop()
	callback.state.drop()
	callback.name = ''
}

fn (mut callback TestBool) call(value bool) {
	record(&callback.state, Call{ name: callback.name.clone(), flag: value })
	if mut owner := callback.owner.upgrade() {
		assert owner.handle() == 7
		owner.drop()
	}
}

struct TestVisibility implements Owned, Drop {
mut:
	state  Cell[TestState]
	owner  WeakWindowState
	native NativeResource
}

@[markused]
fn (mut callback TestVisibility) drop() {
	callback.native.drop()
	callback.owner.drop()
	callback.state.drop()
}

fn (mut callback TestVisibility) call(value Visibility) {
	record(&callback.state, Call{ name: 'visibility_callback', numbers: [i64(value)] })
	if mut owner := callback.owner.upgrade() {
		assert owner.handle() == 7
		owner.drop()
	}
}

struct TestInputCallback implements Owned, Drop {
mut:
	state     Cell[TestState]
	owner     WeakWindowState
	native    NativeResource
	propagate bool = true
}

@[markused]
fn (mut callback TestInputCallback) drop() {
	callback.native.drop()
	callback.owner.drop()
	callback.state.drop()
}

fn (mut callback TestInputCallback) call(input PlatformInput) DispatchResult {
	record(&callback.state, Call{ name: 'input_callback', text: input_text(&input) })
	release_owned(input)
	if mut owner := callback.owner.upgrade() {
		assert owner.handle() == 7
		owner.drop()
	}
	return DispatchResult{ propagate: callback.propagate }
}

struct TestShouldClose implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
	result bool
}

@[markused]
fn (mut callback TestShouldClose) drop() {
	callback.native.drop()
	callback.state.drop()
}

fn (mut callback TestShouldClose) call() bool {
	record(&callback.state, Call{ name: 'should_close' })
	return callback.result
}

struct TestHit implements Owned, Drop {
mut:
	native NativeResource
}

@[markused]
fn (mut callback TestHit) drop() { callback.native.drop() }

fn (_ &TestHit) call() ?WindowControlArea { return none }

struct TestActivation implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
}

@[markused]
fn (mut callback TestActivation) drop() {
	callback.native.drop()
	callback.state.drop()
}

fn (callback &TestActivation) call() ?TreeUpdate {
	record(&callback.state, Call{ name: 'a11y_activation' })
	return TreeUpdate{ payload: 'initial'.repeat(3) }
}

struct TestAction implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
}

@[markused]
fn (mut callback TestAction) drop() {
	callback.native.drop()
	callback.state.drop()
}

fn (callback &TestAction) call(request ActionRequest) {
	record(&callback.state, Call{ name: 'a11y_action', text: request.payload.clone() })
	release_owned(request)
}

struct TestDeactivation implements Owned, Drop {
mut:
	state  Cell[TestState]
	native NativeResource
}

@[markused]
fn (mut callback TestDeactivation) drop() {
	callback.native.drop()
	callback.state.drop()
}

fn (callback &TestDeactivation) call() {
	record(&callback.state, Call{ name: 'a11y_deactivation' })
}

fn void_callback(env &Environment, owner &WaylandWindowStatePtr, name string) TestVoid {
	return TestVoid{ state: env.state.clone(), owner: owner.downgrade(), native: native_handle(27), name: name, reenter: true }
}

fn install_frame(env &Environment, window &WaylandWindow, draw bool, reschedule bool) {
	window.on_request_frame(TestFrame{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(27), draw: draw, reschedule: reschedule })
}

fn configure(window &WaylandWindow) {
	window.owner.handle_xdg_surface_event(XdgSurfaceEvent{ configure: true, serial: 42 })
}

fn state_bytes(values []u32) []u8 {
	mut bytes := []u8{len: values.len * 4}
	for i, value in values {
		unsafe { vmemcpy(&bytes[i * 4], &value, 4) }
	}
	release_owned(values)
	return bytes
}

struct Rectangles {
mut:
	values []IntBounds
}

fn (mut sink Rectangles) add_rectangle(value IntBounds) { sink.values << value }

fn input_text(value &PlatformInput) string {
	if text := value.key_char { return text.clone() }
	return ''
}

fn test_geometry_rounding_insets_rounded_corners_and_native_endian_states() {
	assert compute_outer_size(3, Size{ width: 10, height: 20 }, Tiling{ top: true, left: true }) or { panic('missing') } == Size{ width: 13, height: 23 }
	assert compute_outer_size(3, none, Tiling{}) == none
	assert inset_by_tiling(Bounds{ origin: Point{ x: 1, y: 2 }, size: Size{ width: 20, height: 30 } }, 3, Tiling{ bottom: true, right: true }) == Bounds{ origin: Point{ x: 4, y: 5 }, size: Size{ width: 17, height: 27 } }
	assert device_size(Size{ width: 1.2, height: 1.7 }, 1) == IntSize{ width: 1, height: 2 }
	mut sink := Rectangles{}
	add_rounded_rect(IntBounds{ origin: IntPoint{ x: 10, y: 20 }, size: IntSize{ width: 8, height: 8 } }, Corners{ top_left: 4, bottom_right: 4 }, mut sink)
	assert sink.values == [
		IntBounds{ origin: IntPoint{ x: 12, y: 20 }, size: IntSize{ width: 6, height: 1 } },
		IntBounds{ origin: IntPoint{ x: 11, y: 21 }, size: IntSize{ width: 7, height: 1 } },
		IntBounds{ origin: IntPoint{ x: 10, y: 22 }, size: IntSize{ width: 8, height: 1 } },
		IntBounds{ origin: IntPoint{ x: 10, y: 23 }, size: IntSize{ width: 8, height: 1 } },
		IntBounds{ origin: IntPoint{ x: 10, y: 27 }, size: IntSize{ width: 6, height: 1 } },
		IntBounds{ origin: IntPoint{ x: 10, y: 26 }, size: IntSize{ width: 7, height: 1 } },
		IntBounds{ origin: IntPoint{ x: 10, y: 25 }, size: IntSize{ width: 8, height: 1 } },
		IntBounds{ origin: IntPoint{ x: 10, y: 24 }, size: IntSize{ width: 8, height: 1 } },
	]
	mut square := Rectangles{}
	add_rounded_rect(IntBounds{ size: IntSize{ width: 8, height: 6 } }, Corners{ top_left: -1 }, mut square)
	assert square.values == [IntBounds{ size: IntSize{ width: 8, height: 6 } }]
	mut empty := Rectangles{}
	add_rounded_rect(IntBounds{ size: IntSize{ width: 0, height: 5 } }, Corners{ top_left: 4 }, mut empty)
	assert empty.values.len == 0
	mut data := state_bytes([u32(1), 999, 9])
	data << u8(10)
	assert extract_states[ToplevelStateDecoder, ToplevelState](&data, &ToplevelStateDecoder{}) == [
		ToplevelState.maximized,
		.suspended,
	]
	capabilities := state_bytes([u32(1), 3, 7])
	assert extract_states[WmCapabilityDecoder, WmCapability](&capabilities, &WmCapabilityDecoder{}) == [
		WmCapability.window_menu,
		.fullscreen,
	]
	assert WindowDecorations.client.to_xdg() == .client_side && WindowDecorations.server.to_xdg() == .server_side
	assert ResizeEdge.bottom_left.to_xdg() == .bottom_left
	assert PresentationState.unpresented.failed() == .retry_before_first_present
	assert PresentationState.presented.failed() == .retry_after_present
	assert PresentationState.retry_after_present.requires_presentation()
}

fn test_constructor_heap_strings_protocol_configuration_and_native_destruction_order() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	assert calls(&env.state, 'toplevel_set_title')[0].text.starts_with('heap title ')
	assert calls(&env.state, 'toplevel_set_app_id')[0].text.starts_with('zed.')
	assert calls(&env.state, 'toplevel_set_min_size')[0].rect.size == IntSize{ width: 20, height: 10 }
	assert calls(&env.state, 'toplevel_set_max_size')[0].rect.size == IntSize{ width: 8192, height: 8192 }
	assert calls(&env.state, 'new_renderer')[0].flag && calls(&env.state, 'new_renderer')[0].numbers == [i64(1)]
	assert window.bounds() == Bounds{ origin: Point{ x: 30, y: 40 }, size: Size{ width: 100, height: 80 } }
	assert (window.window_handle() or { panic(err) }).address() != unsafe { nil }
	assert (window.display_handle() or { panic(err) }).address() != unsafe { nil }
	mut owner := window.state_ptr()
	mut weak := owner.downgrade()
	assert owner.ptr_eq(&window.owner)
	clear_calls(&env.state)
	window.drop()
	assert released[17] == 1 && released[23] == 1
	assert names(&env.state) == ['decoration_destroy', 'toplevel_destroy', 'xdg_destroy',
		'viewport_destroy', 'surface_destroy', 'drop_window']
	assert calls(&env.state, 'decoration_destroy')[0].numbers == [i64(1)]
	assert released[0] == 0
	owner.drop()
	run_jobs(&env.state)
	assert weak.upgrade() == none
	weak.drop()
	env.drop()
	assert_all_released()
}

fn test_renderer_construction_error_releases_all_native_owners_and_error() {
	reset_native()
	mut env := environment()
	mut guard := env.state.write()
	mut state := unsafe { guard.get() }
	state.fail_renderer = true
	guard.drop()
	make_window(&env, parameters(.normal), []) or {
		assert err.msg() == 'renderer construction failed'
		release_owned[IError](err)
	}
	assert released[25] == 1 && released[23] == 1
	assert calls(&env.state, 'decoration_destroy').len == 1 && calls(&env.state, 'surface_destroy').len == 1
	env.drop()
	assert_all_released()
}

fn test_unsupported_layer_and_missing_popup_parent_release_new_surface_on_error() {
	reset_native()
	mut env := environment_with(Features{ layer: false })
	make_window(&env, parameters(.layer_shell), []) or {
		assert err.msg() == 'layer shell is not supported'
		release_owned[IError](err)
	}
	make_window(&env, parameters(.anchored_popup), []) or {
		assert err.msg() == 'popup parent window not found'
		release_owned[IError](err)
	}
	assert calls(&env.state, 'new_renderer').len == 0
	assert calls(&env.state, 'surface_destroy').len == 2
	env.drop()
	assert_all_released()
}

fn test_cancelled_deferred_close_releases_native_state_and_callback_without_invoking() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	window.on_close(void_callback(&env, &window.owner, 'close_callback'))
	mut weak := window.owner.downgrade()
	window.drop()
	assert released[17] == 1 && released[27] == 0 && released[0] == 0
	if mut alive := weak.upgrade() {
		assert alive.handle() == 7
		alive.drop()
	} else {
		panic('queued close lost its capture')
	}
	cancel_jobs(&env.state)
	assert weak.upgrade() == none
	assert calls(&env.state, 'close_callback').len == 0
	assert released[27] == 1 && released[0] == 1
	weak.drop()
	env.drop()
	assert_all_released()
}

fn test_deferred_close_after_client_teardown_invokes_once_and_releases_native_capture() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	window.on_close(void_callback(&env, &window.owner, 'close_callback'))
	mut owner := window.state_ptr()
	window.drop()
	env.client.drop()
	assert released[22] == 1
	run_jobs(&env.state)
	owner.close()
	assert calls(&env.state, 'close_callback').len == 1
	owner.drop()
	assert released[27] == 1
	env.drop()
	assert_all_released()
}

fn test_frame_first_failure_retries_then_presented_failure_uses_compositor_callback() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	install_frame(&env, &window, true, false)
	mut guard := env.state.write()
	mut state := unsafe { guard.get() }
	state.draw_ok = false
	guard.drop()
	configure(&window)
	assert window.owner.frame_state() == .retry_scheduled
	assert calls(&env.state, 'retry').len == 1 && calls(&env.state, 'surface_frame').len == 1
	window.owner.frame_callback_fired(7)
	assert calls(&env.state, 'frame_callback').len == 1
	mut next := env.state.write()
	mut current := unsafe { next.get() }
	current.draw_ok = true
	next.drop()
	window.owner.retry_timer_fired(55)
	assert window.owner.frame_state() == .awaiting_callback
	assert calls(&env.state, 'frame_callback')[1].numbers == [i64(1), 55,
		i64(FrameRequestSource.local_schedule)]
	mut again := env.state.write()
	mut flags := unsafe { again.get() }
	flags.draw_ok = false
	again.drop()
	clear_calls(&env.state)
	window.owner.frame_callback_fired(66)
	assert window.owner.frame_state() == .awaiting_callback
	assert calls(&env.state, 'retry').len == 0 && calls(&env.state, 'surface_commit').len == 1
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_redraw_remains_latched_when_tick_skips_draw_and_schedule_requests_coalesce() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	configure(&window)
	assert window.owner.frame_state() == .parked
	window.owner.request_redraw()
	window.schedule_frame()
	window.schedule_frame()
	assert calls(&env.state, 'ping').len == 1
	install_frame(&env, &window, false, false)
	window.owner.scheduled_frame_fired()
	assert calls(&env.state, 'frame_callback')[0].flag
	assert calls(&env.state, 'frame_callback')[0].numbers[1] == 4242
	assert window.owner.frame_state() == .retry_scheduled
	install_frame(&env, &window, true, false)
	window.owner.retry_timer_fired(90)
	assert window.owner.frame_state() == .awaiting_callback
	mut guard := window.borrow()
	assert !guard.get().redraw_requested
	guard.drop()
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_device_loss_recovery_error_releases_native_error_and_preserves_redraw_request() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	install_frame(&env, &window, true, false)
	mut guard := env.state.write()
	mut state := unsafe { guard.get() }
	state.device_lost = true
	state.fail_recover = true
	guard.drop()
	configure(&window)
	assert calls(&env.state, 'renderer_recover').len == 1 && calls(&env.state, 'renderer_draw').len == 0
	assert released[25] == 1 && window.owner.frame_state() == .retry_scheduled
	mut state_guard := window.borrow()
	assert state_guard.get().redraw_requested
	state_guard.drop()
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_reentrant_callback_owners_replacement_and_reschedule_without_draw() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	window.on_moved(void_callback(&env, &window.owner, 'moved_old'))
	window.on_moved(void_callback(&env, &window.owner, 'moved_new'))
	assert released[27] == 1
	window.on_resize(TestResize{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(27) })
	window.owner.resize(Size{ width: 120, height: 90 })
	assert calls(&env.state, 'resize_callback').len == 1
	window.owner.invoke_moved()
	assert calls(&env.state, 'moved_new').len == 1
	install_frame(&env, &window, false, true)
	configure(&window)
	assert window.owner.frame_state() == .retry_scheduled
	window.on_hit_test_window_control(TestHit{ native: native_handle(27) })
	assert released[27] >= 2
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_popup_positioner_clamps_anchor_and_size_and_destroys_native_positioner() {
	reset_native()
	mut env := environment()
	mut positioner := build_popup_positioner(&env.globals, &PopupOptions{ anchor_rect: Bounds{ origin: Point{ x: 999, y: -5 }, size: Size{ width: 30, height: 0 } }, anchor: .bottom_right, gravity: .top_left, offset: Point{ x: -2.8, y: 3.9 }, constraint_adjustment: 7 }, Size{ width: 0, height: -5 }, Bounds{ origin: Point{ x: 10, y: 20 }, size: Size{ width: 80, height: 60 } })
	assert calls(&env.state, 'positioner_set_size')[0].rect.size == IntSize{ width: 1, height: 1 }
	assert calls(&env.state, 'positioner_set_anchor_rect')[0].rect == IntBounds{ origin: IntPoint{ x: 79, y: 0 }, size: IntSize{ width: 1, height: 1 } }
	assert calls(&env.state, 'positioner_set_offset')[0].rect.origin == IntPoint{ x: -2, y: 3 }
	env.globals.api.get().positioner_destroy(&positioner)
	positioner.drop()
	assert released[7] == 1
	env.drop()
	assert_all_released()
}

fn test_layer_parent_popups_are_nonblocking_and_resize_waits_for_configure() {
	reset_native()
	mut env := environment()
	mut parent := make_window(&env, parameters(.layer_shell), []) or { panic(err) }
	mut popup := make_window(&env, parameters(.anchored_popup), [parent.owner.clone()]) or { panic(err) }
	assert !parent.owner.is_blocked() && calls(&env.state, 'layer_get_popup').len == 1
	assert calls(&env.state, 'get_popup')[0].other == 0
	assert released[7] == 1
	popup.resize(Size{ width: 20, height: 30 })
	assert calls(&env.state, 'popup_reposition').len == 0
	configure(&popup)
	popup.resize(Size{ width: 20, height: 30 })
	assert calls(&env.state, 'popup_reposition').len == 1
	assert popup.content_size() == Size{ width: 100, height: 80 }
	assert !popup.owner.handle_popup_event(PopupEvent{ kind: .configure, width: 20, height: 30, x: 999, y: 999 })
	popup.owner.handle_xdg_surface_event(XdgSurfaceEvent{ configure: true, serial: 51 })
	assert popup.content_size() == Size{ width: 20, height: 30 }
	assert popup.owner.handle_popup_event(PopupEvent{ kind: .popup_done })
	assert !popup.owner.handle_popup_event(PopupEvent{ kind: .repositioned, token: 5 })
	finish_window(mut popup, &env)
	finish_window(mut parent, &env)
	env.drop()
	assert_all_released()
}

fn test_popup_reposition_version_gate_token_wrap_and_xdg_parent_reference() {
	reset_native()
	mut env := environment()
	mut parent := make_window(&env, parameters(.normal), []) or { panic(err) }
	mut popup := make_window(&env, parameters(.anchored_popup), [parent.owner.clone()]) or { panic(err) }
	assert calls(&env.state, 'get_popup')[0].other != 0
	configure(&popup)
	mut guard := popup.owner.state.write()
	mut state := unsafe { guard.get() }
	state.surface_state.popup[0].next_reposition_token = u32(4294967295)
	guard.drop()
	popup.resize(Size{ width: 21, height: 22 })
	popup.resize(Size{ width: 23, height: 24 })
	assert calls(&env.state, 'popup_reposition').map(it.numbers[0]) == [
		i64(4294967295),
		0,
	]
	finish_window(mut popup, &env)
	mut host_guard := env.state.write()
	mut host := unsafe { host_guard.get() }
	host.popup_version = 2
	host_guard.drop()
	mut older := make_window(&env, parameters(.anchored_popup), [parent.owner.clone()]) or { panic(err) }
	configure(&older)
	clear_calls(&env.state)
	older.resize(Size{ width: 25, height: 26 })
	assert calls(&env.state, 'popup_reposition').len == 0
	finish_window(mut older, &env)
	finish_window(mut parent, &env)
	env.drop()
	assert_all_released()
}

fn test_layer_exclusive_edge_validation_and_input_region_none_empty_rectangles() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.layer_shell), []) or { panic(err) }
	clear_calls(&env.state)
	window.set_exclusive_edge(Anchor{ bits: 3 })
	window.set_exclusive_edge(Anchor{ bits: 8 })
	assert calls(&env.state, 'log_warning').len == 2 && calls(&env.state, 'surface_commit').len == 0
	window.set_exclusive_edge(Anchor{ bits: 1 })
	window.set_exclusive_zone(5.9)
	assert calls(&env.state, 'layer_set_exclusive_edge')[0].numbers == [i64(1)]
	assert calls(&env.state, 'layer_set_exclusive_zone')[0].numbers == [i64(5)]
	assert calls(&env.state, 'surface_commit').len == 2
	window.set_input_region(none)
	empty := []Bounds{}
	window.set_input_region(&empty)
	rects := [Bounds{ origin: Point{ x: -1.9, y: 3.9 }, size: Size{ width: 5.1, height: 6.9 } }]
	window.set_input_region(&rects)
	regions := calls(&env.state, 'surface_set_input_region')
	assert regions.len == 3 && regions[0].other == 0 && regions[1].other != 0 && regions[2].other != 0
	assert calls(&env.state, 'region_add')[0].rect == IntBounds{ origin: IntPoint{ x: -1, y: 3 }, size: IntSize{ width: 5, height: 6 } }
	assert released[12] == allocated[12]
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_configure_modes_restore_windowed_size_throttle_resizes_and_commit_controls() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	window.set_client_inset(4)
	window.on_resize(TestResize{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(27) })
	window.on_moved(void_callback(&env, &window.owner, 'moved'))
	window.on_appearance_changed(void_callback(&env, &window.owner, 'appearance'))
	window.on_visibility_change(TestVisibility{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(27) })
	assert !window.owner.handle_toplevel_event(ToplevelEvent{ kind: .wm_capabilities, capabilities: state_bytes([
		u32(2),
		4,
		999,
	]) })
	assert window.window_controls().fullscreen
	window.owner.handle_toplevel_event(ToplevelEvent{ kind: .configure, width: 200, height: 150, states: state_bytes([
		u32(1),
		9,
	]) })
	configure(&window)
	assert window.is_maximized() && window.visibility() == .hidden
	assert window.content_size() == Size{ width: 200, height: 150 }
	assert !window.window_controls().fullscreen && window.window_controls().maximize && window.window_controls().minimize
	window.owner.handle_toplevel_event(ToplevelEvent{ kind: .configure, width: 60, height: 70 })
	window.owner.handle_xdg_surface_event(XdgSurfaceEvent{ configure: true, serial: 43 })
	assert window.content_size() == Size{ width: 100, height: 80 }
	window.owner.handle_toplevel_event(ToplevelEvent{ kind: .configure, width: 92, height: 72, states: state_bytes([u32(3)]) })
	window.owner.handle_xdg_surface_event(XdgSurfaceEvent{ configure: true, serial: 44 })
	before := calls(&env.state, 'resize_callback').len
	window.owner.handle_toplevel_event(ToplevelEvent{ kind: .configure, width: 300, height: 250, states: state_bytes([u32(3)]) })
	window.owner.handle_xdg_surface_event(XdgSurfaceEvent{ configure: true, serial: 45 })
	assert calls(&env.state, 'resize_callback').len == before
	assert calls(&env.state, 'xdg_ack_configure').last().numbers == [i64(45)]
	window.owner.frame(none, .native_callback)
	window.owner.handle_toplevel_event(ToplevelEvent{ kind: .configure, width: 300, height: 250, states: state_bytes([u32(3)]) })
	window.owner.handle_xdg_surface_event(XdgSurfaceEvent{ configure: true, serial: 46 })
	assert window.content_size() == Size{ width: 308, height: 258 }
	assert calls(&env.state, 'appearance').len == 1 && calls(&env.state, 'visibility_callback').len == 2
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_output_selection_last_left_display_fractional_precedence_and_live_output_updates() {
	reset_native()
	mut env := environment_with(Features{ fractional: true })
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	window.on_display_changed(void_callback(&env, &window.owner, 'display_changed'))
	output1 := Output{ name: 'one'.repeat(2), bounds: IntBounds{ size: IntSize{ width: 800, height: 600 } }, scale: 1 }
	output2 := Output{ name: 'two'.repeat(2), bounds: IntBounds{ size: IntSize{ width: 1600, height: 1200 } }, scale: 2, subpixel: .horizontal_bgr }
	window.owner.handle_surface_event(SurfaceEvent{ kind: .enter, output: 1 }, {
		u64(1): output1.clone()
	})
	window.owner.handle_surface_event(SurfaceEvent{ kind: .enter, output: 2 }, {
		u64(2): output2.clone()
	})
	assert window.owner.primary_output_scale() == 2
	assert calls(&env.state, 'renderer_subpixel').last().flag
	assert window.scale_factor() == 1
	window.owner.handle_surface_event(SurfaceEvent{ kind: .preferred_buffer_scale, factor: 3 }, map[u64]Output{})
	assert calls(&env.state, 'surface_set_buffer_scale').len == 0
	window.owner.handle_fractional_scale_event(FractionalScaleEvent{ preferred_scale: true, scale: 180 })
	assert window.scale_factor() == 1.5
	window.owner.handle_surface_event(SurfaceEvent{ kind: .leave, output: 2 }, map[u64]Output{})
	assert window.owner.primary_output_scale() == 1
	window.owner.handle_surface_event(SurfaceEvent{ kind: .leave, output: 1 }, map[u64]Output{})
	mut display := window.display() or { panic('missing retained display') }
	assert display.get().id == 1
	display.drop()
	window.owner.handle_surface_event(SurfaceEvent{ kind: .enter, output: 2 }, {
		u64(2): output2.clone()
	})
	updated := Output{ name: 'renamed'.repeat(2), bounds: IntBounds{ size: IntSize{ width: 2000, height: 1000 } }, scale: 2 }
	window.owner.handle_output_changed(2, &updated)
	mut renamed := window.display() or { panic('missing display') }
	assert renamed.get().name == 'renamed'.repeat(2)
	renamed.drop()
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_legacy_surface_scale_and_sole_output_before_mapping() {
	reset_native()
	mut env := environment()
	mut guard := env.state.write()
	mut state := unsafe { guard.get() }
	state.surface_version = 5
	state.sole_outputs = [OutputEntry{ id: 9, output: Output{ name: 'sole', bounds: IntBounds{ origin: IntPoint{ x: 20, y: 30 }, size: IntSize{ width: 1600, height: 1200 } }, scale: 2 } }]
	guard.drop()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	mut display := window.display() or { panic('missing sole output') }
	assert display.get().id == 9
	display.drop()
	window.owner.handle_surface_event(SurfaceEvent{ kind: .enter, output: 9 }, {
		u64(9): Output{ name: 'sole', scale: 2 }
	})
	assert window.scale_factor() == 2 && calls(&env.state, 'surface_set_buffer_scale').last().numbers == [i64(2)]
	window.owner.handle_surface_event(SurfaceEvent{ kind: .preferred_buffer_scale, factor: 3 }, map[u64]Output{})
	assert window.scale_factor() == 3
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_ime_reentrant_native_handler_blocked_input_propagation_and_owned_take() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	window.set_input_handler(input_handler(TestInput{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(18) }))
	window.on_input(TestInputCallback{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(27) })
	window.on_active_status_change(TestBool{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(27), name: 'focus' })
	window.on_hover_status_change(TestBool{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(27), name: 'hover' })
	window.owner.set_focused(true)
	window.owner.update_ime_enabled()
	window.owner.update_ime_enabled()
	assert calls(&env.state, 'enable_ime').len == 1 && window.is_active()
	window.owner.handle_ime(ImeInput{ kind: .insert_text, text: 'insert'.repeat(3) })
	window.owner.handle_ime(ImeInput{ kind: .set_marked_text, text: 'marked'.repeat(3) })
	window.owner.handle_ime(ImeInput{ kind: .unmark_text })
	mut guard := env.state.write()
	mut state := unsafe { guard.get() }
	state.marked = TextRange{ start: 2, end: 5 }
	guard.drop()
	window.owner.handle_ime(ImeInput{ kind: .delete_text })
	assert calls(&env.state, 'replace_text')[1].numbers == [i64(2), 5]
	assert window.owner.get_ime_area() or { panic('missing bounds') } == Bounds{ origin: Point{ x: 4, y: 5 }, size: Size{ width: 6, height: 7 } }
	window.owner.handle_input(PlatformInput{ kind: .key_down, key_char: 'a'.repeat(2), modifiers: Modifiers{ shift: true } })
	window.owner.handle_input(PlatformInput{ kind: .key_down, key_char: 'b'.repeat(2), modifiers: Modifiers{ control: true } })
	assert calls(&env.state, 'input_callback').len == 2 && calls(&env.state, 'replace_text').len == 3
	window.on_input(TestInputCallback{ state: env.state.clone(), owner: window.owner.downgrade(), native: native_handle(27), propagate: false })
	window.owner.handle_input(PlatformInput{ kind: .key_down, key_char: 'blocked' })
	assert calls(&env.state, 'replace_text').len == 3
	window.owner.add_child(999, true)
	window.owner.handle_input(PlatformInput{ kind: .key_down, key_char: 'dialog-blocked' })
	window.owner.handle_ime(ImeInput{ kind: .insert_text, text: 'dialog-blocked' })
	assert calls(&env.state, 'input_callback').len == 3 && calls(&env.state, 'replace_text').len == 3
	window.owner.set_hovered(true)
	assert calls(&env.state, 'hover').last().flag
	mut handler := window.take_input_handler() or { panic('missing input owner') }
	assert released[18] == 0
	handler.drop()
	assert released[18] == 1
	window.owner.update_ime_enabled()
	assert calls(&env.state, 'disable_ime').len == 1
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_dialogs_block_parent_and_child_close_runs_before_parent_close_once() {
	reset_native()
	mut env := environment()
	mut parent := make_window(&env, parameters(.normal), []) or { panic(err) }
	mut child := make_window(&env, parameters(.dialog), [parent.owner.clone()]) or { panic(err) }
	assert parent.owner.is_blocked()
	assert calls(&env.state, 'dialog_set_modal').len == 1 && calls(&env.state, 'toplevel_set_parent').len == 1
	parent.on_close(void_callback(&env, &parent.owner, 'parent_close'))
	child.on_close(void_callback(&env, &child.owner, 'child_close'))
	clear_calls(&env.state)
	parent.owner.close()
	parent.owner.close()
	assert names(&env.state) == ['child_close', 'parent_close']
	child.on_should_close(TestShouldClose{ state: env.state.clone(), native: native_handle(27), result: false })
	assert !child.owner.handle_toplevel_event(ToplevelEvent{ kind: .close })
	child.on_should_close(TestShouldClose{ state: env.state.clone(), native: native_handle(27), result: true })
	assert child.owner.handle_toplevel_event(ToplevelEvent{ kind: .close })
	clear_calls(&env.state)
	finish_window(mut child, &env)
	assert !parent.owner.is_blocked()
	order := names(&env.state)
	assert order.index('decoration_destroy') < order.index('dialog_destroy')
	assert order.index('dialog_destroy') < order.index('toplevel_destroy') && order.index('toplevel_destroy') < order.index('xdg_destroy')
	finish_window(mut parent, &env)
	env.drop()
	assert_all_released()
}

fn test_background_effect_protocol_preference_rounded_region_and_native_replacement() {
	reset_native()
	mut env := environment_with(Features{ background: true, kde: true })
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	window.set_client_corner_radii(Corners{ top_left: 4, bottom_right: 4 })
	window.set_client_inset(3)
	window.set_background_appearance(.blurred)
	assert calls(&env.state, 'get_background_effect').len == 1 && calls(&env.state, 'create_blur').len == 0
	assert calls(&env.state, 'background_set_blur_region').len == 1
	assert calls(&env.state, 'surface_set_opaque_region').last().other == 0
	window.set_background_appearance(.opaque)
	assert calls(&env.state, 'background_destroy').len == 1 && released[10] == 1
	window.request_decorations(.server)
	assert calls(&env.state, 'surface_set_opaque_region').last().other != 0
	assert calls(&env.state, 'renderer_transparency').last().flag == false
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
	reset_native()
	mut kde_env := environment_with(Features{ kde: true })
	mut kde := make_window(&kde_env, parameters(.normal), []) or { panic(err) }
	kde.set_background_appearance(.blurred)
	assert calls(&kde_env.state, 'create_blur').len == 1 && calls(&kde_env.state, 'blur_commit').len == 1
	kde.set_background_appearance(.transparent)
	assert calls(&kde_env.state, 'blur_unset').len == 1 && released[9] == 1
	finish_window(mut kde, &kde_env)
	kde_env.drop()
	assert_all_released()
}

fn test_platform_forwarders_raw_handles_and_atlas_owner_survive_renderer_release() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	assert window.mouse_position() == Point{ x: 12, y: 34 } && window.modifiers().shift && window.capslock().on
	assert window.appearance() == .dark && window.is_subpixel_rendering_supported()
	window.set_client_inset(3)
	assert window.inner_window_bounds().bounds == Bounds{ origin: Point{ x: 33, y: 43 }, size: Size{ width: 94, height: 74 } }
	title := 'changed title '.repeat(3)
	app_id := 'changed.app.'.repeat(3)
	window.set_title(&title)
	window.set_app_id(&app_id)
	window.activate()
	assert calls(&env.state, 'activation_set_surface').len == 1 && calls(&env.state, 'activation_set_serial').len == 0
	mut guard := env.state.write()
	mut state := unsafe { guard.get() }
	state.activation = [ActivationContext{ serial: 123, requesting_surface: window.owner.surface() }]
	guard.drop()
	window.activate()
	assert calls(&env.state, 'activation_set_serial').last().numbers == [i64(123)]
	window.minimize()
	window.zoom()
	window.toggle_fullscreen()
	window.show_window_menu(Point{ x: 5.9, y: 6.9 })
	window.start_window_move()
	window.start_window_resize(.bottom_right)
	assert calls(&env.state, 'toplevel_show_window_menu')[0].rect.origin == IntPoint{ x: 5, y: 6 }
	assert calls(&env.state, 'toplevel_resize')[0].numbers == [i64(99),
		i64(XdgResizeEdge.bottom_right)]
	assert window.can_start_external_drag() && window.start_external_drag(&ExternalDragPayload{ payload: 'drag'.repeat(3) })
	window.play_system_bell()
	assert calls(&env.state, 'system_bell_ring')[0].other != 0
	window.update_ime_position(Bounds{})
	assert calls(&env.state, 'ime_position').len == 0
	window.owner.set_focused(true)
	window.update_ime_position(Bounds{ size: Size{ width: 3, height: 4 } })
	assert calls(&env.state, 'ime_position').len == 1
	mut atlas := window.sprite_atlas()
	assert atlas.strong_count() == 2
	mut missing := env.state.write()
	mut flags := unsafe { missing.get() }
	flags.display_missing = true
	missing.drop()
	window.display_handle() or {
		assert err.msg() == 'handle unavailable'
		release_owned[IError](err)
	}
	finish_window(mut window, &env)
	assert released[24] == 0
	atlas.drop()
	assert released[24] == 1
	env.drop()
	assert_all_released()
}

fn test_accessibility_owned_callbacks_forward_and_release_after_replacement() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	mut activation := activation_handler(TestActivation{ state: env.state.clone(), native: native_handle(27) })
	update := activation.request_initial_tree() or { panic('missing initial tree') }
	assert update.payload == 'initial'.repeat(3)
	release_owned(update)
	mut action := action_handler(TestAction{ state: env.state.clone(), native: native_handle(27) })
	action.do_action(ActionRequest{ payload: 'action'.repeat(3) })
	mut deactivation := deactivation_handler(TestDeactivation{ state: env.state.clone(), native: native_handle(27) })
	deactivation.deactivate_accessibility()
	window.a11y_init(A11yCallbacks{ activation: activation, action: action, deactivation: deactivation })
	window.a11y_tree_update(TreeUpdate{ payload: 'inactive'.repeat(2) })
	assert calls(&env.state, 'a11y_tree').len == 0
	window.owner.set_focused(true)
	window.a11y_tree_update(TreeUpdate{ payload: 'active'.repeat(2) })
	assert calls(&env.state, 'a11y_tree').last().text == 'active'.repeat(2)
	window.a11y_update_window_bounds()
	finish_window(mut window, &env)
	assert released[26] == 1 && released[27] == 3
	env.drop()
	assert_all_released()
}

fn test_layer_construction_options_target_output_and_configure_close_events() {
	reset_native()
	mut env := environment()
	params := WindowParams{ kind: .layer_shell, bounds: Bounds{ size: Size{ width: 100, height: 80 } }, layer: LayerOptions{ layer: .overlay, namespace: 'heap namespace'.repeat(3), anchor: Anchor{ bits: 5 }, keyboard_interactivity: .on_demand, margin: Margins{ top: 1.9, right: -2.9, bottom: 3.1, left: 4.1 }, exclusive_zone: 7.9, exclusive_edge: Anchor{ bits: 1 } } }
	created := new_window(7, env.globals.clone(), GpuContext{ native: native_handle(23) }, none, env.client.downgrade(), params, .light, [], [], [OutputHandle{ proxy: native_proxy(15, 1) }]) or { panic(err) }
	mut window := created.take_window()
	assert calls(&env.state, 'get_layer_surface')[0].other != 0 && released[15] == 1
	assert calls(&env.state, 'layer_set_margin')[0].numbers == [i64(1), -2, 3, 4]
	assert calls(&env.state, 'layer_set_exclusive_zone')[0].numbers == [i64(7)]
	assert !window.owner.handle_layersurface_event(LayerEvent{ kind: .configure, width: 120, height: 90, serial: 77 })
	assert window.content_size() == Size{ width: 120, height: 90 }
	assert calls(&env.state, 'layer_ack_configure').last().numbers == [i64(77)]
	assert window.owner.handle_layersurface_event(LayerEvent{ kind: .closed })
	finish_window(mut window, &env)
	env.drop()
	assert_all_released()
}

fn test_popup_grab_borrows_seat_only_during_creation_and_releases_owned_grab() {
	reset_native()
	mut env := environment()
	mut parent := make_window(&env, parameters(.normal), []) or { panic(err) }
	created := new_window(7, env.globals.clone(), GpuContext{ native: native_handle(23) }, none, env.client.downgrade(), parameters(.anchored_popup), .light, [parent.owner.clone()], [PopupGrab{ serial: 321, seat: Seat{ proxy: native_proxy(14, 1) } }], []) or { panic(err) }
	mut popup := created.take_window()
	assert calls(&env.state, 'popup_grab')[0].numbers == [i64(321)]
	assert released[14] == 1 && released[7] == 1
	finish_window(mut popup, &env)
	finish_window(mut parent, &env)
	env.drop()
	assert_all_released()
}

fn test_deferred_resize_retains_state_until_cancellation_and_native_cleanup() {
	reset_native()
	mut env := environment()
	mut window := make_window(&env, parameters(.normal), []) or { panic(err) }
	window.resize(Size{ width: 125, height: 95 })
	assert window.content_size() == Size{ width: 100, height: 80 }
	run_jobs(&env.state)
	assert window.content_size() == Size{ width: 125, height: 95 }
	window.resize(Size{ width: 135, height: 105 })
	mut weak := window.owner.downgrade()
	window.drop()
	assert released[0] == 0
	cancel_jobs(&env.state)
	assert weak.upgrade() == none && released[0] == 1
	weak.drop()
	env.drop()
	assert_all_released()
}
