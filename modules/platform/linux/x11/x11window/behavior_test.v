module x11window

import sync.arc

enum LeaseKind {
	connection
	client
	executor
	gpu
	hint
	atlas
	renderer
	display
	callback
	input_handler
	scene
	accessibility
	tree
	action
	request
	task
}

struct RequestRecord implements IClone {
	kind          RequestKind
	window        u32
	root          u32
	property      u32
	type_atom     u32
	format        u8
	data8         []u8
	data32        []u32
	position      IntPoint
	size          IntSize
	attributes    WindowAttributes
	configure     Configure
	size_hints    SizeHints
	message       ClientMessage
	device_id     u16
	xinput_mask   u32
	counter_value SyncValue
	volume        i8
}

struct PendingRequest implements Owned {
	token u64
mut:
	values []XRequest
}

struct A11yRecord implements Owned {
	token    u64
	handlers A11yHandlers
}

struct Fixture {
mut:
	owners               []arc.Arc[x11window.Resource]
	windows              []WindowPtr
	requests             []RequestRecord
	pending              []PendingRequest
	jobs                 []CloseJob
	job_ids              []u64
	detached             []Resource
	a11y                 []A11yRecord
	trace                []string
	frames               []FrameOptions
	input_kinds          []InputOperation
	input_texts          []string
	input_ranges         []TextRange
	resize_sizes         []Size
	resize_scales        []f32
	render_updates       []RendererUpdate
	last_outer           Rect
	last_inner           Rect
	last_renderer_config RendererConfig
	last_raw             RawIdentifiers
	atoms                Atoms
	geometry             GeometryReply
	pointer              PointerReply
	coordinates          CoordinatesReply
	screen               Screen
	wm_states            []u32
	edge_bits            []u32
	has_hints            bool
	hints                WmHints
	next_id              u32 = 400
	next_resource        u64 = 1
	fail_request         []RequestKind
	fail_check           []RequestKind
	fail_reply           []RequestKind
	fail_property        u32
	fail_renderer        bool
	fail_display         bool
	fail_flush           bool
	recovery_error       bool
	device_lost          bool
	needs_redraw         bool
	propagate            bool = true
	allow_close          bool = true
	input_reentry        bool
	callback_reentry     bool
	marked               bool = true
	selected             bool = true
	a11y_active          bool = true
	client_state         ClientSnapshot
}

__global (
	fx          Fixture
	created     [32768]int
	released    [32768]int
	lease_kinds [32768]LeaseKind
)

fn release_native(id u64) {
	released[int(id)]++
	fx.trace << 'drop:${lease_kinds[int(id)]}'
	for i := 0; i < fx.pending.len; i++ {
		if fx.pending[i].token == id {
			fx.pending.delete(i)
			return
		}
	}
	for i := 0; i < fx.job_ids.len; i++ {
		if fx.job_ids[i] == id {
			fx.job_ids.delete(i)
			fx.jobs.delete(i)
			return
		}
	}
	for i := 0; i < fx.a11y.len; i++ {
		if fx.a11y[i].token == id {
			fx.a11y.delete(i)
			return
		}
	}
}

fn native(kind LeaseKind) Resource {
	id := fx.next_resource
	fx.next_resource++
	created[int(id)]++
	lease_kinds[int(id)] = kind
	return Resource{ id: id, raw_pointer: uint(id + 4096), release: release_native }
}

fn entity(index int) arc.Arc[x11window.Resource] { return fx.owners[index].clone() }

fn cleanup() {
	fx.detached = []Resource{}
	fx.jobs = []CloseJob{}
	fx.job_ids = []u64{}
	fx.windows = []WindowPtr{}
	fx.pending = []PendingRequest{}
	fx.a11y = []A11yRecord{}
	fx.owners = []arc.Arc[x11window.Resource]{}
}

fn finish() {
	cleanup()
	for id in 0 .. created.len {
		assert created[id] == released[id], 'native ${id} (${lease_kinds[id]}): created ${created[id]}, released ${released[id]}; ${fx.trace}'
	}
}

fn reset() {
	cleanup()
	created = [32768]int{}
	released = [32768]int{}
	lease_kinds = [32768]LeaseKind{}
	fx.next_resource = 1
	fx.next_id = 400
	fx.requests = []RequestRecord{}
	fx.trace = []string{}
	fx.frames = []FrameOptions{}
	fx.input_kinds = []InputOperation{}
	fx.input_texts = []string{}
	fx.input_ranges = []TextRange{}
	fx.resize_sizes = []Size{}
	fx.resize_scales = []f32{}
	fx.render_updates = []RendererUpdate{}
	fx.fail_request = []RequestKind{}
	fx.fail_check = []RequestKind{}
	fx.fail_reply = []RequestKind{}
	fx.fail_property = 0
	fx.fail_renderer = false
	fx.fail_display = false
	fx.fail_flush = false
	fx.recovery_error = false
	fx.device_lost = false
	fx.needs_redraw = false
	fx.propagate = true
	fx.allow_close = true
	fx.input_reentry = false
	fx.callback_reentry = false
	fx.marked = true
	fx.selected = true
	fx.a11y_active = true
	fx.has_hints = false
	fx.hints = WmHints{}
	fx.wm_states = []u32{}
	fx.edge_bits = []u32{}
	fx.geometry = GeometryReply{ x: 10, y: 20, width: 800, height: 600 }
	fx.pointer = PointerReply{ root_x: -3, root_y: 40, win_x: 10, win_y: 12 }
	fx.coordinates = CoordinatesReply{ dst_x: -10, dst_y: 30 }
	fx.client_state = ClientSnapshot{ modifiers: Modifiers{ bits: 3 }, capslock: true, has_gpu: true, dual_source_blending: true }
	mut values := [52]u32{}
	for i in 0 .. 52 { values[i] = u32(100 + i) }
	fx.atoms = Atoms{ values: values }
	fx.screen = Screen{
		root:             9
		root_visual:      22
		default_colormap: 55
		root_depth:       24
		black_pixel:      0x1234
		allowed_depths:   [
			DepthInfo{ depth: 24, visuals: [VisualType{ id: 24, red_mask: 0xff0000, green_mask: 0xff00, blue_mask: 0xff }] },
			DepthInfo{ depth: 32, visuals: [VisualType{ id: 32, red_mask: 0xff0000, green_mask: 0xff00, blue_mask: 0xff }] },
		]
	}
	for kind in [LeaseKind.connection, .client, .executor, .gpu, .hint, .atlas] {
		fx.owners << arc.new(native(kind))
	}
}

fn record_request(message &XRequest) RequestRecord {
	return RequestRecord{ kind: message.kind, window: message.window, root: message.root, property: message.property, type_atom: message.type_atom, format: message.format, data8: message.value8.clone(), data32: message.value32.clone(), position: message.position, size: message.size, attributes: message.attributes, configure: message.configure, size_hints: message.size_hints, message: message.message, device_id: message.device_id, xinput_mask: message.xinput_mask, counter_value: message.counter_value, volume: message.volume }
}

fn request_mock(_ &arc.Arc[x11window.Resource], message XRequest) RequestOutcome {
	fx.trace << 'request:${message.kind}'
	fx.requests << record_request(&message)
	if fx.fail_request.len > 0 && fx.fail_request[0] == message.kind && (fx.fail_property == 0 || message.property == fx.fail_property) {
		fx.fail_request.delete(0)
		drop_owned(message)
		return RequestOutcome{ failures: [ConnectionFailure{ kind: .io, detail: 'request failure' }] }
	}
	token := native(.request)
	fx.pending << PendingRequest{ token: token.id, values: [message] }
	return RequestOutcome{ tokens: [token] }
}

fn pending_index(id u64) int {
	for i := 0; i < fx.pending.len; i++ { if fx.pending[i].token == id { return i } }
	panic('missing native cookie')
}

fn copied_hints(hints WmHints) WmHints { return hints }

fn check_mock(token &Resource) ! {
	request := &fx.pending[pending_index(token.id)].values[0]
	fx.trace << 'check:${request.kind}'
	if fx.fail_check.len > 0 && fx.fail_check[0] == request.kind && (fx.fail_property == 0 || request.property == fx.fail_property) {
		fx.fail_check.delete(0)
		return error('check failure')
	}
	if request.kind == .set_wm_hints {
		fx.has_hints = true
		fx.hints = copied_hints(request.hints)
	}
}

fn atom_bytes(values &[]u32) []u8 {
	mut result := []u8{len: values.len * 4}
	for i := 0; i < values.len; i++ {
		value := values[i]
		unsafe { C.memcpy(&result[i * 4], &value, 4) }
	}
	return result
}

fn reply_mock(token &Resource) !XReply {
	request := &fx.pending[pending_index(token.id)].values[0]
	fx.trace << 'reply:${request.kind}'
	if fx.fail_reply.len > 0 && fx.fail_reply[0] == request.kind {
		fx.fail_reply.delete(0)
		return error('reply failure')
	}
	return match request.kind {
		.get_geometry { XReply{ geometry: fx.geometry } }
		.query_pointer { XReply{ pointer: fx.pointer } }
		.translate_coordinates { XReply{ coordinates: fx.coordinates } }
		.get_wm_hints { XReply{ has_wm_hints: fx.has_hints, wm_hints: fx.hints } }
		.get_property {
			values := if request.property == fx.atoms.get(.net_wm_state) {
				fx.wm_states.clone()
			} else {
				fx.edge_bits.clone()
			}
			XReply{ property: PropertyReply{ value_len: u32(values.len), value: atom_bytes(&values) } }
		}
		else { XReply{} }
	}
}

fn flush_mock(_ &arc.Arc[x11window.Resource]) []ConnectionFailure {
	fx.trace << 'flush'
	if fx.fail_flush { return [ConnectionFailure{ kind: .io, detail: 'flush failure' }] }
	return []ConnectionFailure{}
}

fn screen_mock(_ &arc.Arc[x11window.Resource], _ int) !Screen { return fx.screen.clone() }

fn id_mock(_ &arc.Arc[x11window.Resource]) !u32 {
	value := fx.next_id
	fx.next_id++
	return value
}

fn pid_mock() u32 { return 77 }

fn log_mock(level LogLevel, message &string) { fx.trace << '${level}:${*message}' }

fn display_mock(_ &arc.Arc[x11window.Resource], _ f32, screen int) !Display {
	if fx.fail_display { return error('display failure') }
	return Display{ native: native(.display), id: u64(screen) }
}

fn renderer_mock(_ &arc.Arc[x11window.Resource], raw RawIdentifiers, config RendererConfig, _ &[]arc.Arc[x11window.Resource]) !Resource {
	fx.last_raw = raw
	fx.last_renderer_config = config
	if fx.fail_renderer { return error('renderer failure') }
	return native(.renderer)
}

fn renderer_update_mock(_ &Resource, update RendererUpdate) {
	fx.trace << 'renderer:${update.kind}:${update.enabled}'
	fx.render_updates << update
}

fn renderer_query_mock(_ &Resource, query RendererQuery) bool {
	return if query == .device_lost { fx.device_lost } else { fx.needs_redraw }
}

fn renderer_max_mock(_ &Resource) u32 { return 4096 }

fn recover_mock(_ &Resource, raw RawIdentifiers) ! {
	fx.last_raw = raw
	fx.trace << 'recover'
	if fx.recovery_error { return error('lost') }
}

fn draw_mock(_ &Resource, _ &Scene) { fx.trace << 'draw' }

fn atlas_mock(_ &Resource) arc.Arc[x11window.Resource] { return entity(5) }

fn specs_mock(_ &Resource) ?GpuSpecs {
	return GpuSpecs{ device_name: 'fixture GPU'.to_owned(), driver_name: 'fixture driver'.to_owned() }
}

fn client_mock(_ &arc.Arc[x11window.Resource]) ClientSnapshot { return fx.client_state }

fn child_mock(_ &arc.Arc[x11window.Resource], id u32) WindowLookup {
	for i := 0; i < fx.windows.len; i++ {
		if fx.windows[i].window_id == id { return WindowLookup{ windows: [fx.windows[i].clone()] } }
	}
	return WindowLookup{}
}

fn drop_window_mock(_ &arc.Arc[x11window.Resource], id u32) {
	fx.trace << 'client-drop:${id}'
	for i := 0; i < fx.windows.len; i++ {
		if fx.windows[i].window_id == id {
			fx.windows.delete(i)
			return
		}
	}
}

fn ime_position_mock(_ &arc.Arc[x11window.Resource], bounds Bounds) {
	fx.trace << 'ime-position:${bounds.origin.x}'
}

fn input_mock(_ &Resource, request InputRequest) InputReply {
	defer { drop_owned(request) }
	fx.input_kinds << request.kind
	fx.input_texts << request.text.clone()
	if range := request.range { fx.input_ranges << range }
	if fx.input_reentry && fx.windows.len > 0 {
		fx.input_reentry = false
		fx.windows[0].set_visibility(.visible)
		mut replacement := [InputHandler{ native: native(.input_handler) }]
		restore_handlers(&fx.windows[0], mut replacement)
		drop_owned(replacement)
	}
	return match request.kind {
		.marked_range {
			InputReply{
				range: if fx.marked {
					?TextRange(TextRange{ start: 2, end: 4 })
				} else {
					?TextRange(none)
				}
			}
		}
		.selected_range {
			InputReply{
				range: if fx.selected {
					?TextRange(TextRange{ start: 3, end: 3 })
				} else {
					?TextRange(none)
				}
			}
		}
		.bounds_for_range {
			InputReply{ bounds: Bounds{ origin: Point{ x: 2, y: 3 }, size: Size{ width: 4, height: 5 } } }
		}
		else { InputReply{} }
	}
}

fn enqueue_mock(_ &arc.Arc[x11window.Resource], job CloseJob) !Resource {
	task := native(.task)
	fx.job_ids << task.id
	fx.jobs << job
	return task
}

fn detach_mock(task Resource) { fx.detached << task }

fn pop_job() CloseJob { return fx.jobs.pop() }

fn drain_jobs() {
	for fx.jobs.len > 0 {
		fx.jobs.reverse_in_place()
		fx.job_ids.reverse_in_place()
		job := pop_job()
		fx.job_ids.pop()
		fx.jobs.reverse_in_place()
		fx.job_ids.reverse_in_place()
		run_close_job(job)
	}
}

fn a11y_new_mock(handlers A11yHandlers) Resource {
	adapter := native(.accessibility)
	fx.a11y << A11yRecord{ token: adapter.id, handlers: handlers }
	return adapter
}

fn a11y_focus_mock(_ &Resource, focus bool) { fx.trace << 'a11y-focus:${focus}' }

fn a11y_update_mock(_ &Resource, update TreeUpdate) {
	fx.trace << 'a11y-update:${fx.a11y_active}'
	drop_owned(update)
}

fn a11y_bounds_mock(_ &Resource, outer Rect, inner Rect) {
	fx.last_outer = outer
	fx.last_inner = inner
}

fn callback_mock(_ &Resource, event CallbackEvent) CallbackReply {
	defer { drop_owned(event) }
	fx.trace << 'callback:${event.kind}'
	if event.kind == .request_frame { fx.frames << event.frame }
	if event.kind == .resize {
		fx.resize_sizes << event.size
		fx.resize_scales << event.scale_factor
	}
	if fx.callback_reentry && event.kind == .input && fx.windows.len > 0 {
		fx.callback_reentry = false
		fx.windows[0].set_visibility(.visible)
	}
	if event.kind == .activation {
		return CallbackReply{ trees: [TreeUpdate{ native: native(.tree) }] }
	}
	return CallbackReply{ propagate: fx.propagate, should_close: fx.allow_close }
}

fn callback() Callback { return Callback{ native: native(.callback), call: callback_mock } }

fn fixture_host() Host {
	return Host{ request: request_mock, check: check_mock, reply: reply_mock, flush: flush_mock, screen: screen_mock, generate_id: id_mock, process_id: pid_mock, log: log_mock, display_new: display_mock, renderer_new: renderer_mock, renderer_update: renderer_update_mock, renderer_query: renderer_query_mock, renderer_max_texture_size: renderer_max_mock, renderer_recover: recover_mock, renderer_draw: draw_mock, renderer_atlas: atlas_mock, renderer_specs: specs_mock, client_snapshot: client_mock, client_get_window: child_mock, client_drop_window: drop_window_mock, client_ime_position: ime_position_mock, input: input_mock, enqueue_close: enqueue_mock, detach: detach_mock, a11y_new: a11y_new_mock, a11y_focus: a11y_focus_mock, a11y_update_if_active: a11y_update_mock, a11y_bounds: a11y_bounds_mock }
}

fn create_info(id u32, kind WindowKind, scale f32, parents []WindowPtr) WindowCreateInfo {
	return WindowCreateInfo{
		handle:                       id
		client:                       fx.owners[1].downgrade()
		executor:                     entity(2)
		gpu_context:                  entity(3)
		compositor_gpu:               [entity(4)]
		params:                       WindowParams{
			kind:            kind
			bounds:          Bounds{ origin: Point{ x: 5, y: 8 }, size: Size{ width: 400, height: 300 } }
			title:           ['Window'.to_owned()]
			window_min_size: [Size{ width: 10.9, height: 20.2 }]
			icon:            [Image{
				width:  1
				height: 1
				pixels: [[
					u8(1),
					2,
					3,
					4,
				]!]
			}]
		}
		client_decorations_supported: true
		main_screen_index:            2
		window_id:                    id
		atoms:                        fx.atoms
		scale_factor:                 scale
		parents:                      parents
		supports_xinput_gestures:     true
		is_bgr:                       true
	}
}

fn make_window(id u32, kind WindowKind, scale f32, parents []WindowPtr) X11Window {
	host := fixture_host()
	connection := entity(0)
	window := new_window(create_info(id, kind, scale, parents), &connection, &host) or { panic(err) }
	drop_owned(connection)
	fx.windows << window.state_ptr()
	return window
}

fn clear_observations() {
	fx.trace = []string{}
	fx.requests = []RequestRecord{}
	fx.frames = []FrameOptions{}
	fx.input_kinds = []InputOperation{}
	fx.input_texts = []string{}
	fx.input_ranges = []TextRange{}
	fx.resize_sizes = []Size{}
	fx.resize_scales = []f32{}
	fx.render_updates = []RendererUpdate{}
}

fn request_count(kind RequestKind) int {
	mut n := 0
	for i := 0; i < fx.requests.len; i++ { if fx.requests[i].kind == kind { n++ } }
	return n
}

fn last_request(kind RequestKind) RequestRecord {
	for i := fx.requests.len - 1; i >= 0; i-- {
		if fx.requests[i].kind == kind { return fx.requests[i].clone() }
	}
	panic('missing request ${kind}')
}

fn count_lease(kind LeaseKind, counts &[32768]int) int {
	mut n := 0
	for i in 0 .. counts.len { if lease_kinds[i] == kind { n += counts[i] } }
	return n
}

fn test_visual_selection_edge_bits_raw_handles_and_pixel_rounding() {
	reset()
	host := fixture_host()
	connection := entity(0)
	visuals := find_visuals(&host, &connection, 0) or { panic(err) }
	assert (visuals.opaque or { panic('opaque') }).id == 24
	assert (visuals.transparent or { panic('transparent') }).id == 32
	assert visuals.inherit.id == 22 && visuals.inherit.colormap == 55
	fx.screen = Screen{ root: 9, root_visual: 22, default_colormap: 55, root_depth: 24, allowed_depths: [DepthInfo{ depth: 32, visuals: [VisualType{ id: 90, red_mask: 3, green_mask: 4, blue_mask: 5 }] }] }
	fallback := find_visuals(&host, &connection, 0) or { panic(err) }
	assert fallback.opaque == none && fallback.transparent == none
	for value in 0 .. 256 {
		edge := edge_constraints_from_atom(u32(value))
		assert edge.top_tiled == (value & 1 != 0) && edge.top_resizable == (value & 2 != 0)
		assert edge.right_tiled == (value & 4 != 0) && edge.right_resizable == (value & 8 != 0)
		assert edge.bottom_tiled == (value & 16 != 0) && edge.bottom_resizable == (value & 32 != 0)
		assert edge.left_tiled == (value & 64 != 0) && edge.left_resizable == (value & 128 != 0)
		assert edge.to_tiling().top == edge.top_tiled
	}
	for i, edge in [ResizeEdge.top_left, .top, .top_right, .right, .bottom_right, .bottom,
		.bottom_left, .left] {
		assert resize_edge_to_moveresize(edge) == u32(i)
	}
	{
		raw := RawWindow{ connection: connection.get(), screen_id: 3, window_id: 11, visual_id: 32 }
		window_handle := raw.window_handle(&host) or { panic(err) }
		display_handle := raw.display_handle(&host) or { panic(err) }
		assert window_handle.window_id == 11 && window_handle.visual_id == ?u32(u32(32))
		assert display_handle.screen_id == 3
	}
	physical := device_bounds(Bounds{ origin: Point{ x: -1.25, y: 1.25 }, size: Size{ width: 2.25, height: 0.25 } }, 2)
	assert physical.origin.x == -3 && physical.origin.y == 3 && physical.size.width == 5 && physical.size.height == 1
	assert rust_u32(-2) == 0 && rust_i16(40000) == 32767
	drop_owned(connection)
	finish()
}

fn test_constructor_protocols_gpu_hints_icon_and_deferred_destruction() {
	reset()
	fx.geometry = GeometryReply{ width: 800, height: 600 }
	window := make_window(21, .normal, 2, []WindowPtr{})
	window.on_close(callback())
	window.on_request_frame(callback())
	owner := window.state_ptr()
	weak := owner.state.downgrade()
	assert window.bounds().origin == Point{ x: 6, y: 8 }
	assert window.content_size() == Size{ width: 400, height: 300 }
	assert window.visibility() == .hidden && !window.is_hovered()
	assert fx.last_renderer_config.size == IntSize{ width: 800, height: 600 } && !fx.last_renderer_config.transparent
	assert fx.last_raw.visual_id == 32 && fx.last_raw.screen_id == 2
	creation := last_request(.create_window)
	assert creation.position == IntPoint{ x: 12, y: 16 } && creation.size == IntSize{ width: 800, height: 600 }
	assert creation.attributes.border_pixel == 0x1234 && !creation.attributes.override_redirect
	assert creation.attributes.event_mask == creation_event_mask
	drop_owned(creation)
	hints := last_request(.set_size_hints)
	assert (hints.size_hints.min_size or { panic('min') }) == IntSize{ width: 10, height: 20 }
	assert (hints.size_hints.max_size or { panic('max') }) == IntSize{ width: 4096, height: 4096 }
	drop_owned(hints)
	mut saw_icon := false
	mut saw_protocols := false
	mut saw_gestures := false
	for i := 0; i < fx.requests.len; i++ {
		request := &fx.requests[i]
		if request.property == fx.atoms.get(.net_wm_icon) {
			assert request.data32 == [u32(1), 1, 0x04010203]
			saw_icon = true
		}
		if request.property == fx.atoms.get(.wm_protocols) {
			assert request.data32 == [fx.atoms.get(.wm_delete_window),
				fx.atoms.get(.net_wm_sync_request)]
			saw_protocols = true
		}
		if request.kind == .select_xinput_events && request.device_id == xinput_all_device_groups {
			assert request.xinput_mask == pointer_event_mask | gesture_event_mask
			saw_gestures = true
		}
	}
	assert saw_icon && saw_protocols && saw_gestures
	assert fx.owners[0].strong_count() == 5
	clear_observations()
	drop_owned(window)
	assert count_lease(.renderer, &released) == 1
	assert fx.trace.index('drop:renderer') < fx.trace.index('request:destroy_window')
	assert fx.trace.index('request:destroy_window') < fx.trace.index('client-drop:21')
	assert !('callback:close' in fx.trace) && fx.jobs.len == 1
	drop_owned(owner)
	retained := weak.upgrade() or { panic('close job must retain the state') }
	drop_owned(retained)
	drain_jobs()
	assert 'callback:close' in fx.trace && weak.upgrade() == none
	drop_owned(weak)
	assert fx.owners[0].strong_count() == 1 && fx.owners[3].strong_count() == 1
	finish()
}

fn expect_constructor_failure(connection &arc.Arc[x11window.Resource], kind WindowKind) string {
	host := fixture_host()
	value := new_window(create_info(30, kind, 1, []WindowPtr{}), connection, &host) or { return err.msg() }
	drop_owned(value)
	panic('constructor unexpectedly succeeded')
}

fn test_constructor_zero_size_popup_and_setup_error_cleanup() {
	reset()
	host := fixture_host()
	connection := entity(0)
	for failure in [RequestKind.change_property, .sync_create_counter, .set_size_hints] {
		clear_observations()
		fx.fail_check = [failure]
		assert expect_constructor_failure(&connection, .normal).contains('check failure')
		assert request_count(.destroy_window) == 1 && fx.pending.len == 0
		assert fx.owners[3].strong_count() == 1 && count_lease(.renderer, &created) == count_lease(.renderer, &released)
	}
	for fail_renderer in [true, false] {
		clear_observations()
		fx.fail_renderer = fail_renderer
		fx.fail_display = !fail_renderer
		assert expect_constructor_failure(&connection, .normal).contains('failure')
		assert request_count(.destroy_window) == 1 && count_lease(.renderer, &created) == count_lease(.renderer, &released)
	}
	fx.fail_renderer = false
	fx.fail_display = false
	clear_observations()
	assert expect_constructor_failure(&connection, .anchored_popup).contains('not supported')
	assert fx.requests.len == 0
	info := WindowCreateInfo{ client: fx.owners[1].downgrade(), executor: entity(2), gpu_context: entity(3), params: WindowParams{ kind: .popup, bounds: Bounds{ size: Size{ width: 0, height: 20 } } }, window_id: 33, atoms: fx.atoms, scale_factor: 2 }
	window := new_window(info, &connection, &host) or { panic(err) }
	creation := last_request(.create_window)
	assert creation.size == IntSize{ width: 800, height: 600 } && creation.attributes.override_redirect
	drop_owned(creation)
	assert window.content_size() == Size{ width: 400, height: 300 }
	drop_owned(window)
	drain_jobs()
	drop_owned(connection)
	finish()
}

fn test_dialog_parent_ownership_blocking_and_close_once() {
	reset()
	parent := make_window(40, .normal, 1, []WindowPtr{})
	parent.on_close(callback())
	child := make_window(41, .dialog, 1, [parent.state_ptr()])
	child.on_close(callback())
	parent_ptr := parent.state_ptr()
	assert parent_ptr.is_blocked()
	mut transient := false
	mut modal := false
	for i := 0; i < fx.requests.len; i++ {
		request := &fx.requests[i]
		if request.kind == .change_property && request.window == 41 && request.property == fx.atoms.get(.wm_transient_for) {
			assert request.data32 == [u32(40)]
			transient = true
		}
		if request.kind == .change_property && request.window == 41 && request.property == fx.atoms.get(.net_wm_state) {
			assert request.data32 == [fx.atoms.get(.net_wm_state_modal)]
			modal = true
		}
	}
	assert transient && modal
	clear_observations()
	parent_ptr.close()
	assert fx.trace.filter(it == 'callback:close').len == 2
	parent_ptr.close()
	assert fx.trace.filter(it == 'callback:close').len == 2
	drop_owned(child)
	assert !parent_ptr.is_blocked()
	drop_owned(parent_ptr)
	drop_owned(parent)
	drain_jobs()
	finish()
}

fn test_wm_properties_focus_urgency_maximize_hidden_and_fullscreen_callbacks() {
	reset()
	window := make_window(50, .normal, 2, []WindowPtr{})
	window.on_moved(callback())
	window.on_resize(callback())
	window.on_active_status_change(callback())
	owner := window.state_ptr()
	fx.has_hints = true
	fx.hints = WmHints{ urgent: true, input: true, window_group: 77 }
	fx.wm_states = [fx.atoms.get(.net_wm_state_focused), fx.atoms.get(.net_wm_state_maximized_vert),
		fx.atoms.get(.net_wm_state_maximized_horz)]
	clear_observations()
	owner.property_notify(fx.atoms.get(.net_wm_state)) or { panic(err) }
	assert window.is_active() && window.is_maximized() && !fx.hints.urgent
	assert fx.hints.window_group == ?u32(u32(77)) && 'callback:moved' in fx.trace && fx.resize_sizes.len == 0
	fx.wm_states << fx.atoms.get(.net_wm_state_hidden)
	clear_observations()
	owner.property_notify(fx.atoms.get(.net_wm_state)) or { panic(err) }
	assert !window.is_maximized() && !('callback:moved' in fx.trace)
	assert request_count(.get_wm_hints) == 0
	fx.wm_states = [fx.atoms.get(.net_wm_state_fullscreen)]
	clear_observations()
	owner.property_notify(fx.atoms.get(.net_wm_state)) or { panic(err) }
	assert window.is_fullscreen() && !window.is_active() && fx.resize_sizes == [Size{ width: 400, height: 300 }]
	assert fx.resize_scales == [f32(2)]
	owner.set_active(true)
	assert !window.is_active() // The source's focus notification does not replace WM property state.
	assert 'callback:active' in fx.trace
	before := fx.requests.len
	owner.property_notify(90000) or { panic(err) }
	assert fx.requests.len == before
	drop_owned(owner)
	drop_owned(window)
	drain_jobs()
	finish()
}

fn test_wm_urgency_preserves_hints_skips_clear_and_logs_read_write_errors() {
	reset()
	host := fixture_host()
	connection := entity(0)
	set_wm_hints_urgency(&host, &connection, 60, false)
	assert request_count(.set_wm_hints) == 0 && !('flush' in fx.trace)
	fx.has_hints = true
	fx.hints = WmHints{ input: false, initial_state: 3, icon_pixmap: 101, icon_window: 102, icon_position: IntPoint{ x: 9, y: 8 }, icon_mask: 103, window_group: 104 }
	set_wm_hints_urgency(&host, &connection, 60, true)
	assert fx.hints.urgent && fx.hints.icon_window == ?u32(u32(102)) && fx.hints.icon_mask == ?u32(u32(103))
	assert fx.hints.input == ?bool(false) && fx.hints.icon_position == ?IntPoint(IntPoint{ x: 9, y: 8 })
	set_wm_hints_urgency(&host, &connection, 60, false)
	assert !fx.hints.urgent
	clear_observations()
	fx.fail_request = [.get_wm_hints]
	set_wm_hints_urgency(&host, &connection, 60, false)
	assert request_count(.set_wm_hints) == 0
	fx.fail_reply = [.get_wm_hints]
	fx.fail_check = [.set_wm_hints]
	fx.fail_flush = true
	set_wm_hints_urgency(&host, &connection, 60, true)
	assert request_count(.set_wm_hints) == 1 && fx.pending.len == 0
	assert fx.trace.any(it.contains('failed to read X11 WM_HINTS')) && fx.trace.any(it.contains('X11 flush failed'))
	failure := ConnectionFailure{ kind: .parse, detail: 'detail'.to_owned() }
	assert handle_connection_error(&failure) == 'Parse error in X11 response: detail'
	drop_owned(failure)
	assert handle_connection_error(&ConnectionFailure{ kind: .unknown }) == 'X11 connection: Unknown error'
	assert handle_connection_error(&ConnectionFailure{ kind: .unsupported_extension }) == 'X11 connection: Unsupported extension'
	assert handle_connection_error(&ConnectionFailure{ kind: .maximum_request_length }) == 'X11 connection: Maximum request length exceeded'
	drop_owned(connection)
	finish()
}

fn test_resize_geometry_sync_acknowledgement_and_error_order() {
	reset()
	window := make_window(70, .normal, 2, []WindowPtr{})
	window.on_resize(callback())
	window.on_moved(callback())
	owner := window.state_ptr()
	owner.set_sync_counter(SyncValue{ lo: 7, hi: 2 })
	fx.geometry = GeometryReply{ width: 1000, height: 700 }
	clear_observations()
	owner.set_bounds(IntBounds{ origin: IntPoint{ x: 999, y: 777 }, size: IntSize{ width: 1000, height: 700 } }) or { panic(err) }
	assert window.bounds() == Bounds{ origin: Point{ x: 5, y: 8 }, size: Size{ width: 500, height: 350 } }
	assert request_count(.sync_set_counter) == 1 && !('callback:moved' in fx.trace)
	ack := last_request(.sync_set_counter)
	assert ack.counter_value == SyncValue{ lo: 7, hi: 2 }
	drop_owned(ack)
	assert fx.render_updates[0].size == IntSize{ width: 1000, height: 700 }
	clear_observations()
	owner.set_bounds(IntBounds{ origin: IntPoint{ x: 20, y: 30 }, size: IntSize{ width: 1000, height: 700 } }) or { panic(err) }
	assert window.bounds().origin == Point{ x: 10, y: 15 } && 'callback:moved' in fx.trace
	assert request_count(.sync_set_counter) == 0 && fx.resize_sizes.len == 1
	clear_observations()
	owner.set_sync_counter(SyncValue{ lo: 9 })
	fx.fail_reply = [.get_geometry]
	owner.set_bounds(IntBounds{ size: IntSize{ width: 1100, height: 800 } }) or { assert err.msg().contains('GetGeometry') }
	assert window.content_size().width == 550 && fx.resize_sizes.len == 0
	{
		guard := owner.state.get().borrow_mut()
		assert guard.data.last_sync_counter != none
		drop_owned(guard)
	}
	fx.fail_check = [.sync_set_counter]
	owner.set_bounds(IntBounds{ size: IntSize{ width: 1100, height: 800 } }) or { assert err.msg().contains('SetCounter') }
	assert fx.resize_sizes.len == 0
	{
		guard := owner.state.get().borrow_mut()
		assert guard.data.last_sync_counter == none
		drop_owned(guard)
	}
	drop_owned(owner)
	drop_owned(window)
	drain_jobs()
	finish()
}

fn test_input_propagation_modifier_filter_ime_and_reentrant_restoration() {
	reset()
	window := make_window(80, .normal, 2, []WindowPtr{})
	window.on_input(callback())
	window.on_visibility_change(callback())
	window.set_input_handler(InputHandler{ native: native(.input_handler) })
	owner := window.state_ptr()
	clear_observations()
	fx.propagate = false
	owner.handle_input(Input{ kind: .key_down, key_char: ['blocked'.to_owned()], payload: [entity(5)] })
	assert fx.input_kinds.len == 0 && fx.owners[5].strong_count() == 1
	fx.propagate = true
	owner.handle_input(Input{ kind: .key_down, modifiers: Modifiers{ bits: 2 }, key_char: ['control'.to_owned()] })
	assert fx.input_kinds.len == 0
	fx.callback_reentry = true
	fx.input_reentry = true
	owner.handle_input(Input{ kind: .key_down, modifiers: Modifiers{ bits: shift_modifier }, key_char: ['A'.to_owned()] })
	assert fx.input_kinds == [InputOperation.replace_text] && fx.input_texts == ['A']
	assert count_lease(.input_handler, &created) == 2 && count_lease(.input_handler, &released) == 1
	owner.handle_input(Input{ kind: .key_down })
	assert fx.input_kinds.len == 1
	owner.handle_ime_commit('commit'.to_owned())
	owner.handle_ime_preedit('preedit'.to_owned())
	owner.handle_ime_unmark()
	owner.handle_ime_delete()
	assert fx.input_kinds == [InputOperation.replace_text, .replace_text, .replace_and_mark, .unmark,
		.marked_range, .replace_text]
	assert fx.input_ranges == [TextRange{ start: 2, end: 4 }]
	area := owner.get_ime_area() or { panic('IME area') }
	assert area == Bounds{ origin: Point{ x: 4, y: 6 }, size: Size{ width: 8, height: 10 } }
	fx.selected = false
	assert owner.get_ime_area() == none
	fx.marked = false
	owner.handle_ime_delete()
	assert fx.input_kinds.last() == .marked_range
	before := fx.input_kinds.len
	owner.add_child(999)
	owner.handle_input(Input{ kind: .key_down, key_char: ['no'.to_owned()], payload: [entity(5)] })
	owner.handle_ime_commit('no'.to_owned())
	owner.handle_ime_preedit('no'.to_owned())
	owner.handle_ime_unmark()
	owner.handle_ime_delete()
	assert fx.input_kinds.len == before && fx.owners[5].strong_count() == 1
	mut handlers := window.take_input_handler()
	assert handlers.len == 1
	handler := pop_handler(mut handlers)
	window.set_input_handler(handler)
	drop_owned(handlers)
	drop_owned(owner)
	drop_owned(window)
	drain_jobs()
	finish()
}

fn test_gpu_recovery_refresh_force_render_and_shared_atlas_owners() {
	reset()
	window := make_window(90, .normal, 1, []WindowPtr{})
	owner := window.state_ptr()
	scene := Scene{ native: native(.scene) }
	fx.device_lost = true
	fx.recovery_error = true
	clear_observations()
	window.draw(&scene)
	assert 'recover' in fx.trace && !('draw' in fx.trace)
	owner.refresh(FrameOptions{}) // An absent callback must not consume the recovery flag.
	window.on_request_frame(callback())
	owner.refresh(FrameOptions{})
	owner.refresh(FrameOptions{})
	assert fx.frames == [FrameOptions{ force_render: true }, FrameOptions{}]
	fx.recovery_error = false
	window.draw(&scene)
	owner.refresh(FrameOptions{})
	assert fx.frames.last().force_render
	fx.device_lost = false
	fx.needs_redraw = true
	window.draw(&scene)
	owner.refresh(FrameOptions{})
	assert 'draw' in fx.trace && fx.frames.last().force_render
	atlas := window.sprite_atlas()
	assert atlas.strong_count() == 2
	drop_owned(atlas)
	assert fx.owners[5].strong_count() == 1
	specs := window.gpu_specs() or { panic('specs') }
	assert specs.device_name == 'fixture GPU'
	drop_owned(specs)
	display := window.display() or { panic('display') }
	assert display.get().id == 2 && display.strong_count() == 2
	drop_owned(display)
	window.set_background_appearance(.transparent)
	owner.set_appearance(.dark)
	assert window.background_appearance() == .transparent && window.appearance() == .dark
	assert fx.render_updates.last().kind == .transparency && fx.render_updates.last().enabled
	drop_owned(scene)
	drop_owned(owner)
	drop_owned(window)
	drain_jobs()
	finish()
}

fn test_decorations_edge_constraints_cached_insets_and_failed_requests() {
	reset()
	window := make_window(100, .normal, 2, []WindowPtr{})
	window.on_appearance_changed(callback())
	owner := window.state_ptr()
	window.request_decorations(.client)
	assert window.window_decorations().kind == .client
	clear_observations()
	window.set_client_inset(5)
	window.set_client_inset(5)
	assert request_count(.change_property) == 1
	assert window.inner_window_bounds().bounds == Bounds{ origin: Point{ x: 10, y: 13 }, size: Size{ width: 390, height: 290 } }
	fx.edge_bits = [u32(1 | 64)]
	owner.property_notify(fx.atoms.get(.gtk_edge_constraints)) or { panic(err) }
	window.set_client_inset(5)
	assert window.window_decorations().tiling == Tiling{ top: true, left: true }
	property := last_request(.change_property)
	assert property.data32 == [u32(0), 10, 0, 10]
	drop_owned(property)
	fx.edge_bits = []u32{}
	owner.set_edge_constraints() or { panic(err) }
	assert window.window_decorations().tiling.left
	fx.wm_states = [fx.atoms.get(.net_wm_state_fullscreen)]
	owner.set_wm_properties() or { panic(err) }
	window.set_client_inset(5)
	assert window.window_decorations().tiling == Tiling{ top: true, right: true, bottom: true, left: true }
	fullscreen_insets := last_request(.change_property)
	assert fullscreen_insets.data32 == [u32(0), 0, 0, 0]
	drop_owned(fullscreen_insets)
	fx.fail_check = [.change_property]
	fx.fail_property = fx.atoms.get(.motif_wm_hints)
	clear_observations()
	window.request_decorations(.server)
	assert window.window_decorations().kind == .client && !('callback:appearance' in fx.trace)
	fx.fail_property = 0
	{
		mut guard := owner.state.get().borrow_mut()
		guard.data.client_decorations_supported = false
		drop_owned(guard)
	}
	window.request_decorations(.client)
	assert window.window_decorations().kind == .server
	assert 'callback:appearance' in fx.trace
	drop_owned(owner)
	drop_owned(window)
	drain_jobs()
	finish()
}

fn test_platform_commands_borrowed_text_and_client_fallbacks() {
	reset()
	window := make_window(110, .normal, 2, []WindowPtr{})
	owner := window.state_ptr()
	assert window.modifiers().bits == 3 && window.capslock() && window.is_subpixel_rendering_supported()
	assert window.mouse_position() == Point{ x: 5, y: 6 }
	{
		handle := window.window_handle() or { panic(err) }
		display_handle := window.display_handle() or { panic(err) }
		assert handle.window_id == 110 && handle.visual_id == none && display_handle.screen_id == 2
	}
	clear_observations()
	title := 'Window λ'.to_owned()
	app_id := 'test.app'.to_owned()
	window.set_title(&title)
	window.set_app_id(&app_id)
	assert title == 'Window λ' && app_id == 'test.app'
	assert request_count(.change_property) == 3
	class_request := last_request(.change_property)
	assert class_request.data8 == 'test.app\x00test.app\x00'.bytes()
	drop_owned(class_request)
	window.map_window() or { panic(err) }
	clear_observations()
	window.activate()
	assert !('check:send_event' in fx.trace) && 'flush' in fx.trace
	window.zoom()
	zoom := last_request(.send_event)
	assert zoom.message.data == [u32(2), fx.atoms.get(.net_wm_state_maximized_vert),
		fx.atoms.get(.net_wm_state_maximized_horz), 1, 0]!
	drop_owned(zoom)
	window.toggle_fullscreen()
	full := last_request(.send_event)
	assert full.message.data[1] == fx.atoms.get(.net_wm_state_fullscreen) && full.message.data[2] == 0
	drop_owned(full)
	window.minimize()
	mini := last_request(.send_event)
	assert mini.message.data[0] == 3 && mini.message.atom == fx.atoms.get(.wm_change_state)
	drop_owned(mini)
	window.resize(Size{ width: 11.25, height: 12.25 })
	resized := last_request(.configure_window)
	assert resized.configure.width == ?u32(u32(23)) && resized.configure.height == ?u32(u32(25))
	drop_owned(resized)
	window.start_window_resize(.bottom_left)
	resize_message := last_request(.send_event)
	assert resize_message.message.data[0] == u32(0xfffffffd) && resize_message.message.data[2] == 6
	drop_owned(resize_message)
	window.start_window_move()
	move_message := last_request(.send_event)
	assert move_message.message.data[2] == 8
	drop_owned(move_message)
	fx.fail_check = [.ungrab_pointer]
	window.show_window_menu(Point{ x: 2, y: 3 })
	menu := last_request(.send_event)
	assert menu.message.atom == fx.atoms.get(.gtk_show_window_menu) && menu.message.data[1] == u32(0xfffffff6)
	drop_owned(menu)
	before := request_count(.send_event)
	fx.fail_reply = [.translate_coordinates]
	window.show_window_menu(Point{})
	assert request_count(.send_event) == before
	window.on_display_changed(callback())
	window.on_hit_test_window_control(callback())
	assert count_lease(.callback, &released) == 2
	answers := [PromptButton{ label: 'OK'.to_owned() }]
	answer := window.prompt(.info, &title, none, &answers)
	assert answer.len == 0
	drop_owned(answer)
	drop_owned(answers)
	fx.fail_request = [.bell]
	window.play_system_bell()
	window.update_ime_position(Bounds{ origin: Point{ x: 3 } })
	assert 'ime-position:3.0' in fx.trace || 'ime-position:3' in fx.trace
	fx.owners.delete(1)
	assert window.modifiers().bits == 0 && !window.capslock() && !window.is_subpixel_rendering_supported()
	drop_owned(title)
	drop_owned(app_id)
	drop_owned(owner)
	drop_owned(window)
	drain_jobs()
	finish()
}

fn test_accessibility_handlers_transfer_updates_bounds_and_final_release() {
	reset()
	window := make_window(120, .normal, 2, []WindowPtr{})
	window.a11y_tree_update(TreeUpdate{ native: native(.tree) })
	assert count_lease(.tree, &released) == 1
	window.a11y_init(A11yHandlers{ activation: ActivationHandler{ callback: callback() }, action: ActionHandler{ callback: callback() }, deactivation: DeactivationHandler{ callback: callback() } })
	assert fx.a11y.len == 1
	trees := fx.a11y[0].handlers.activation.request_initial_tree()
	assert trees.len == 1
	drop_owned(trees)
	fx.a11y[0].handlers.action.do_action(ActionRequest{ native: native(.action) })
	fx.a11y[0].handlers.deactivation.deactivate_accessibility()
	assert count_lease(.action, &released) == 1 && count_lease(.tree, &released) == 2
	fx.a11y_active = false
	window.a11y_tree_update(TreeUpdate{ native: native(.tree) })
	assert count_lease(.tree, &released) == 3
	window.set_client_inset(5)
	window.a11y_update_window_bounds()
	assert fx.last_outer == Rect{ x0: 10, y0: 16, x1: 810, y1: 616 }
	assert fx.last_inner == Rect{ x0: 20, y0: 26, x1: 800, y1: 606 }
	owner := window.state_ptr()
	owner.set_active(true)
	assert 'a11y-focus:true' in fx.trace
	drop_owned(owner)
	window.a11y_init(A11yHandlers{ activation: ActivationHandler{ callback: callback() }, action: ActionHandler{ callback: callback() }, deactivation: DeactivationHandler{ callback: callback() } })
	assert fx.a11y.len == 1 && count_lease(.callback, &released) == 3 && count_lease(.accessibility, &released) == 1
	drop_owned(window)
	drain_jobs()
	assert fx.a11y.len == 0 && count_lease(.callback, &released) == 6
	finish()
}

fn test_cancelled_close_job_and_destroy_error_release_all_captures() {
	reset()
	window := make_window(130, .normal, 1, []WindowPtr{})
	window.on_close(callback())
	owner := window.state_ptr()
	weak := owner.state.downgrade()
	fx.fail_check = [.destroy_window]
	clear_observations()
	drop_owned(owner)
	drop_owned(window)
	assert fx.jobs.len == 1 && 'client-drop:130' in fx.trace && !('flush' in fx.trace)
	fx.detached = []Resource{}
	assert fx.jobs.len == 0 && weak.upgrade() == none
	assert !('callback:close' in fx.trace) && count_lease(.callback, &released) == 1
	drop_owned(weak)
	finish()
}
