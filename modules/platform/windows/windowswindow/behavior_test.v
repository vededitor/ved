module windowswindow

import sync.arc

#include <unistd.h>
#include <fcntl.h>

fn C.open(&char, int, ...) int
fn C.close(int) int

struct EventRecord implements Owned {
	kind      CallbackKind
	file_drop FileDropKind
	position  Point
	paths     []string
}

struct UserData implements Owned {
	hwnd u64
mut:
	weak WeakWindow
}

struct RegisteredDrop implements Owned {
	hwnd    u64
	handler WindowsDragDropHandler
}

struct RegisteredA11y implements Owned {
	id      u64
	handler A11yActionHandler
}

struct MockState implements Owned {
mut:
	next_id             u64 = 1000
	created             map[u64]int
	released            map[u64]int
	payload_drops       map[u64]int
	names               map[u64]string
	callback_drops      map[string]int
	calls               []Call
	events              []EventRecord
	errors              []string
	fail                ?NativeCall
	visible             bool = true
	iconic              bool
	zoomed              bool
	cloaked             u32
	active              u64
	foreground          u64
	dpi                 i64 = 144
	build               i64 = 22621
	clock               i64
	interval            i64         = 500
	tolerance_width     i64         = 4
	tolerance_height    i64         = 4
	style               u32         = ws_sysmenu | ws_thickframe | ws_caption | ws_minimizebox | ws_maximizebox
	placement           Placement   = Placement{ normal_position: Rect{0, 0, 815, 631}, show_command: .show_normal }
	window_rect         Rect        = Rect{0, 0, 815, 631}
	client_rect         Rect        = Rect{0, 0, 800, 600}
	cursor              DevicePoint = DevicePoint{80, 90}
	client_offset       DevicePoint = DevicePoint{20, 30}
	display_missing     bool
	composition_missing bool
	native_inner_error  bool
	native_outer_error  bool
	native_skip_create  bool
	valid_drop          bool = true
	empty_medium        bool
	prompt_outcome      PromptResult
	prompt_sent         []int
	prompt_configs      []string
	a11y_reentered      bool
	api_drops           int
}

// Process-lifetime recorder and queue containers keep stable addresses. The
// native resources and queued callbacks remain move-only owned payloads.
struct TestLedger {
mut:
	state MockState
}

struct TestQueues {
mut:
	jobs    []Job
	handles []UserData
	drops   []RegisteredDrop
	a11y    []RegisteredA11y
}

__global mock_ledger = &TestLedger{}
__global mock_queues = &TestQueues{}

struct Payload implements Owned, Drop {
	id u64
mut:
	text string
}

@[markused]
fn (mut value Payload) drop() {
	mock_ledger.state.payload_drops[value.id]++
	value.text = ''
}

struct MockResource implements Owned, Drop {
	value u64
	fd    int
mut:
	name    string
	payload arc.Arc[Payload]
}

fn (value &MockResource) id() u64 { return value.value }

fn (value &MockResource) release() {
	if value.name == 'a11y_adapter' { release_a11y_handler(value.value) }
	mock_ledger.state.released[value.value]++
	assert mock_ledger.state.released[value.value] == 1
	assert C.close(value.fd) == 0
}

@[markused]
fn (mut value MockResource) drop() {
	value.payload.drop()
	value.name = ''
}

fn native_resource(name string) Resource {
	mock_ledger.state.next_id++
	id := mock_ledger.state.next_id
	mock_ledger.state.created[id]++
	mock_ledger.state.names[id] = name.clone()
	fd := C.open(c'/dev/null', 0)
	assert fd >= 0
	return resource(MockResource{ value: id, fd: fd, name: name.clone(), payload: arc.new(Payload{ id: id, text: 'payload:${name}' }) })
}

struct NativeFailure implements IError, Owned, Drop {
mut:
	capture Resource
}

fn (_ &NativeFailure) msg() string { return 'native operation failed' }

fn (_ &NativeFailure) code() int { return 73 }

@[markused]
fn (mut value NativeFailure) drop() { value.capture.drop() }

struct MockApi implements Owned, Drop {
mut:
	capture Resource
}

@[markused]
fn (mut value MockApi) drop() {
	mock_ledger.state.api_drops++
	value.capture.drop()
}

fn copy_call(call &Call) Call {
	return Call{ kind: call.kind, hwnd: call.hwnd, id: call.id, other_id: call.other_id, flags: call.flags, style: call.style, extended_style: call.extended_style, message: call.message, wparam: call.wparam, lparam: call.lparam, bool_value: call.bool_value, int_value: call.int_value, float_value: call.float_value, show: call.show, point: call.point, rect: call.rect, placement: call.placement, background: call.background, appearance: call.appearance, accent: call.accent, text: call.text.clone() }
}

fn sample_display() Display {
	return Display{ id: 2, scale: 2, physical_bounds: Rect{100, 200, 2100, 1600}, logical_bounds: Bounds{ origin: Point{50, 100}, size: Size{1000, 700} }, default_bounds: Bounds{ origin: Point{60, 120}, size: Size{600, 400} } }
}

fn (_ &MockApi) invoke(call &Call) !Reply {
	mock_ledger.state.calls << copy_call(call)
	if kind := mock_ledger.state.fail {
		if kind == call.kind { return NativeFailure{ capture: native_resource('error') } }
	}
	match call.kind {
		.dpi_for_window { return Reply{ int_value: mock_ledger.state.dpi } }
		.renderer_new, .direct_manipulation_new, .frame_signal_new, .dialog_owner_new,
		.system_settings_new, .renderer_atlas {
			return Reply{ resources: [native_resource(call.kind.str())] }
		}
		.get_window_placement { return Reply{ placement: mock_ledger.state.placement } }
		.set_window_placement { mock_ledger.state.placement = call.placement }
		.get_window_rect { return Reply{ rect: mock_ledger.state.window_rect } }
		.get_client_rect { return Reply{ rect: mock_ledger.state.client_rect } }
		.get_window_style { return Reply{ int_value: mock_ledger.state.style } }
		.set_window_style { mock_ledger.state.style = call.style }
		.is_zoomed { return Reply{ bool_value: mock_ledger.state.zoomed } }
		.is_visible { return Reply{ bool_value: mock_ledger.state.visible } }
		.is_iconic { return Reply{ bool_value: mock_ledger.state.iconic } }
		.is_cloaked { return Reply{ int_value: mock_ledger.state.cloaked } }
		.show_window {
			match call.show {
				.hide { mock_ledger.state.visible = false }
				.minimize { mock_ledger.state.iconic = true }
				.show_maximized {
					mock_ledger.state.zoomed = true
					mock_ledger.state.visible = true
				}
				.restore {
					mock_ledger.state.iconic = false
					mock_ledger.state.visible = true
				}
				else { mock_ledger.state.visible = true }
			}
		}
		.active_window { return Reply{ id: mock_ledger.state.active } }
		.foreground_window { return Reply{ id: mock_ledger.state.foreground } }
		.set_active_window { mock_ledger.state.active = call.hwnd }
		.set_foreground_window { mock_ledger.state.foreground = call.hwnd }
		.cursor_position { return Reply{ point: mock_ledger.state.cursor } }
		.screen_to_client {
			return Reply{ point: DevicePoint{call.point.x - mock_ledger.state.client_offset.x, call.point.y - mock_ledger.state.client_offset.y} }
		}
		.modifiers { return Reply{ modifiers: Modifiers{ control: true, shift: true } } }
		.capslock { return Reply{ bool_value: true } }
		.display_by_id, .primary_display {
			return if mock_ledger.state.display_missing {
				Reply{}
			} else {
				Reply{ display: sample_display() }
			}
		}
		.system_appearance { return Reply{ appearance: .dark } }
		.module_handle, .user32_module, .create_brush { return Reply{ id: 91 } }
		.composition_function {
			return Reply{ id: if mock_ledger.state.composition_missing { u64(0) } else { u64(92) } }
		}
		.os_build { return Reply{ int_value: mock_ledger.state.build } }
		.revoke_drag_drop {
			mut keep := []RegisteredDrop{}
			for mock_queues.drops.len > 0 {
				item := mock_queues.drops.pop()
				if item.hwnd == call.hwnd { drop_owned(item) } else { keep << item }
			}
			mock_queues.drops = []RegisteredDrop{}
			for keep.len > 0 { mock_queues.drops << keep.pop() }
			keep = []RegisteredDrop{}
		}
		.destroy_window { clear_userdata(call.hwnd) }
		.default_window_procedure { return Reply{ int_value: 17 } }
		.handle_message { return Reply{ int_value: 19 } }
		.renderer_gpu_specs {
			return Reply{ gpu: [GpuSpecs{ name: 'native GPU'.clone(), device_id: 5 }] }
		}
		.a11y_raise {
			for index in 0 .. mock_queues.handles.len {
				if mut owner := mock_queues.handles[index].weak.upgrade() {
					mut guard := write_recover(&owner.borrow().state)
					mock_ledger.state.a11y_reentered = guard.get().a11y.len > 0
					guard.drop()
					owner.drop()
				}
			}
		}
		.query_drop_data { return Reply{ bool_value: mock_ledger.state.valid_drop } }
		.get_drop_data {
			return if mock_ledger.state.empty_medium {
				Reply{}
			} else {
				Reply{ resources: [native_resource('medium')], paths: [
					'a file.txt'.clone(),
					'目录/test'.clone(),
				] }
			}
		}
		.clock_ms { return Reply{ int_value: mock_ledger.state.clock } }
		.double_click_width { return Reply{ int_value: mock_ledger.state.tolerance_width } }
		.double_click_height { return Reply{ int_value: mock_ledger.state.tolerance_height } }
		.double_click_interval { return Reply{ int_value: mock_ledger.state.interval } }
		else {}
	}
	return Reply{}
}

fn (_ &MockApi) create_window(request &CreateRequest, mut context CreateContext) !u64 {
	mock_ledger.state.calls << Call{ kind: .handle_message, text: request.title.clone(), style: request.style, extended_style: request.extended_style, hwnd: request.parent or { u64(0) } }
	if !mock_ledger.state.native_skip_create {
		if mock_ledger.state.native_inner_error { mock_ledger.state.fail = NativeCall.renderer_new }
		window_procedure_create(mut context, 900, CreateStruct{ x: 20, y: 30, cx: 800, cy: 600 }, 0, 0)
		mock_ledger.state.fail = none
	}
	if mock_ledger.state.native_outer_error {
		return NativeFailure{ capture: native_resource('outer_error') }
	}
	return 900
}

fn (_ &MockApi) set_user_data(hwnd u64, weak WeakWindow) {
	mock_queues.handles << UserData{ hwnd: hwnd, weak: weak }
}

fn (_ &MockApi) user_data(hwnd u64) ?WeakWindow {
	for index in 0 .. mock_queues.handles.len {
		if mock_queues.handles[index].hwnd == hwnd {
			return mock_queues.handles[index].weak.clone()
		}
	}
	return none
}

fn clear_userdata(hwnd u64) {
	mut kept := []UserData{}
	for mock_queues.handles.len > 0 {
		mut item := mock_queues.handles.pop()
		if item.hwnd == hwnd {
			item.weak.drop()
			drop_owned(item)
		} else {
			kept << item
		}
	}
	mock_queues.handles = []UserData{}
	for kept.len > 0 { mock_queues.handles << kept.pop() }
	kept = []UserData{}
}

fn (_ &MockApi) clear_user_data(hwnd u64) { clear_userdata(hwnd) }

fn (_ &MockApi) register_drag_drop(hwnd u64, handler WindowsDragDropHandler) ! {
	mock_queues.drops << RegisteredDrop{ hwnd: hwnd, handler: handler }
}

fn (_ &MockApi) spawn(job Job) { mock_queues.jobs << job }

fn (_ &MockApi) prompt_channel() PromptChannel {
	return PromptChannel{ sender: native_resource('prompt_sender'), receiver: native_resource('prompt_receiver') }
}

fn (_ &MockApi) run_prompt(owner &Resource, sender &Resource, config &PromptConfig) !PromptResult {
	assert owner.id() != 0 && sender.id() != 0
	mock_ledger.state.prompt_configs << config.title.clone()
	mock_ledger.state.prompt_configs << config.message.clone()
	for index in 0 .. config.buttons.len {
		mock_ledger.state.prompt_configs << '${config.buttons[index].id}:${config.buttons[index].label}'
	}
	mock_ledger.state.prompt_configs << config.has_cancel_button.str()
	return mock_ledger.state.prompt_outcome
}

fn (_ &MockApi) send_prompt(sender &Resource, index int) {
	assert sender.id() != 0
	mock_ledger.state.prompt_sent << index
}

fn (_ &MockApi) wait_dialog_idle(owner &Resource) {
	assert owner.id() != 0
	mock_ledger.state.calls << Call{ kind: .dialog_close, id: owner.id(), text: 'idle' }
}

fn (_ &MockApi) create_a11y(hwnd u64, focused bool, handler A11yActionHandler) !Resource {
	owner := native_resource('a11y_adapter')
	mock_queues.a11y << RegisteredA11y{ id: owner.id(), handler: handler }
	mock_ledger.state.calls << Call{ kind: .a11y_update, hwnd: hwnd, bool_value: focused }
	return owner
}

fn (_ &MockApi) update_a11y(adapter &Resource, update Resource) []Resource {
	assert adapter.id() != 0 && update.id() != 0
	drop_owned(update)
	return [native_resource('a11y_events')]
}

fn (_ &MockApi) log_error(message &string) { mock_ledger.state.errors << message.clone() }

struct MockCallback implements Owned, Drop {
mut:
	name    string
	capture Resource
}

fn (value &MockCallback) invoke(event CallbackEvent) CallbackResult {
	mock_ledger.state.events << EventRecord{ kind: event.kind, file_drop: event.file_drop, position: event.position, paths: event.paths.clone() }
	drop_owned(event)
	return if value.name == 'activation' {
		CallbackResult{ trees: [native_resource('initial_tree')] }
	} else {
		CallbackResult{ accepted: true }
	}
}

@[markused]
fn (mut value MockCallback) drop() {
	mock_ledger.state.callback_drops[value.name]++
	value.capture.drop()
	value.name = ''
}

fn tracked_callback(name string) Callback {
	return callback(MockCallback{ name: name.clone(), capture: native_resource('callback:${name}') })
}

fn fresh_api() Api {
	assert mock_queues.jobs.len == 0 && mock_queues.drops.len == 0 && mock_queues.handles.len == 0 && mock_queues.a11y.len == 0
	mock_ledger.state = MockState{}
	return api(MockApi{ capture: native_resource('api') })
}

fn creation_info(native &Api) CreationInfo {
	return CreationInfo{ api: native.clone(), icon: 7, current_cursor: u64(8), cursor_visible: native_resource('cursor_visible'), drop_target_helper: native_resource('drop_helper'), executor: native_resource('executor'), main_receiver: native_resource('receiver'), directx_devices: native_resource('devices'), invalidate_devices: native_resource('invalidate'), draw_coordinator: native_resource('draw_coordinator'), validation_number: 99, platform_window_handle: 42 }
}

fn standard_params() WindowParams {
	return WindowParams{ handle: 10, bounds: Bounds{ origin: Point{100, 160}, size: Size{400, 300} } }
}

fn drain_jobs() {
	// The mock executor owns real jobs separately so its concrete NativeApi has
	// no recursive Api -> queue -> Job -> Api field graph.
	for mock_queues.jobs.len > 0 {
		mock_queues.jobs.reverse_in_place()
		job := mock_queues.jobs.pop()
		mock_queues.jobs.reverse_in_place()
		job.run()
		drop_owned(job)
	}
	mock_queues.jobs = []Job{}
}

fn release_a11y_handler(id u64) {
	mut kept := []RegisteredA11y{}
	for mock_queues.a11y.len > 0 {
		item := mock_queues.a11y.pop()
		if item.id == id { drop_owned(item) } else { kept << item }
	}
	mock_queues.a11y = []RegisteredA11y{}
	for kept.len > 0 { mock_queues.a11y << kept.pop() }
	kept = []RegisteredA11y{}
}

fn finish_api(mut native Api) {
	drain_jobs()
	native.drop()
	assert mock_queues.jobs.len == 0 && mock_queues.drops.len == 0 && mock_queues.handles.len == 0 && mock_queues.a11y.len == 0
	assert mock_ledger.state.api_drops == 1
	assert mock_ledger.state.created == mock_ledger.state.released
	assert mock_ledger.state.created == mock_ledger.state.payload_drops
}

fn last_call(kind NativeCall) Call {
	for index := mock_ledger.state.calls.len - 1; index >= 0; index-- {
		if mock_ledger.state.calls[index].kind == kind {
			return copy_call(&mock_ledger.state.calls[index])
		}
	}
	panic('missing native call ${kind}')
}

fn count_calls(kind NativeCall) int {
	mut n := 0
	for index in 0 .. mock_ledger.state.calls.len {
		if mock_ledger.state.calls[index].kind == kind { n++ }
	}
	return n
}

fn weak_alive(value &WeakWindow) bool {
	if mut owner := value.upgrade() {
		owner.drop()
		return true
	}
	return false
}

fn test_native_resource_owner_releases_fd_payload_on_last_clone_and_weak_expires() {
	mut native := fresh_api()
	mut one := native_resource('retained')
	id := one.id()
	mut weak := one.downgrade()
	mut two := one.clone()
	assert one.strong_count() == 2 && one.borrow().id() == id
	one.drop()
	assert mock_ledger.state.released[id] == 0
	two.drop()
	assert mock_ledger.state.released[id] == 1 && mock_ledger.state.payload_drops[id] == 1
	alive := if mut retained := weak.upgrade() {
		retained.drop()
		true
	} else {
		false
	}
	assert !alive
	weak.drop()
	finish_api(mut native)
}

fn test_window_creation_uses_selected_monitor_dpi_and_retains_borrowed_native_state() {
	mut native := fresh_api()
	mut window := new_window(standard_params(), creation_info(&native)) or { panic(err) }
	assert window.get_raw_handle() == 900
	assert window.window_handle().hwnd() == 900
	assert window.display_handle() == .windows
	assert window.scale_factor() == 1.5
	assert window.appearance() == .dark
	assert window.content_size().height == 400
	placed := last_call(.set_window_placement)
	assert placed.placement.normal_position == Rect{193, 305, 1008, 936}
	drop_owned(placed)
	mut display := window.display() or { panic('display') }
	assert display.borrow().id == 2
	mut weak := window.downgrade()
	assert weak_alive(&weak)
	window.drop()
	assert weak_alive(&weak)
	drain_jobs()
	assert !weak_alive(&weak)
	assert display.borrow().scale == 2
	display.drop()
	weak.drop()
	finish_api(mut native)
}

fn test_constructor_errors_drop_captured_creation_resources_and_error_payloads() {
	mut native := fresh_api()
	mock_ledger.state.native_inner_error = true
	mock_ledger.state.native_outer_error = true
	mut failed := false
	new_window(standard_params(), creation_info(&native)) or {
		assert err.msg().starts_with('Creating DirectX renderer')
		drop_owned(err)
		failed = true
		WindowsWindow{}
	}
	assert failed
	finish_api(mut native)
}

fn test_unsupported_popup_consumes_owned_creation_payload_before_native_creation() {
	mut native := fresh_api()
	mut failed := false
	new_window(WindowParams{ kind: .anchored_popup }, creation_info(&native)) or {
		drop_owned(err)
		failed = true
		WindowsWindow{}
	}
	assert failed && count_calls(.handle_message) == 0
	finish_api(mut native)
}

fn test_border_round_trip_odd_offsets_and_invalid_monitor_bounds() {
	mut native := fresh_api()
	border := WindowBorderOffset{ width: 15, height: 31 }
	rect := calculate_window_rect(DeviceBounds{ origin: DevicePoint{200, 320}, size: DeviceSize{800, 600} }, &border)
	assert rect == Rect{193, 305, 1008, 936}
	assert calculate_client_rect(rect, &border, 2) == Bounds{ origin: Point{100, 160}, size: Size{400, 300} }
	placement := retrieve_window_placement(900, sample_display(), Bounds{ origin: Point{-1000, -1000} }, &border, &native) or { panic(err) }
	assert placement.normal_position == Rect{113, 225, 1328, 1056}
	finish_api(mut native)
}

fn test_click_count_temporal_boundary_spatial_tolerance_and_system_updates() {
	mut native := fresh_api()
	mut clicks := new_click_state(&native)
	assert clicks.update(.left, DevicePoint{}, &native) == 1
	mock_ledger.state.clock = 499
	assert clicks.update(.left, DevicePoint{4, -4}, &native) == 2
	mock_ledger.state.clock = 999
	assert clicks.update(.left, DevicePoint{4, -4}, &native) == 1
	assert clicks.update(.right, DevicePoint{4, -4}, &native) == 1
	assert clicks.update(.right, DevicePoint{9, -4}, &native) == 1
	mock_ledger.state.interval = 200
	mock_ledger.state.tolerance_width = 2
	mock_ledger.state.tolerance_height = 3
	clicks.system_update(29, &native)
	clicks.system_update(30, &native)
	clicks.system_update(32, &native)
	assert clicks.interval_ms == 200 && clicks.tolerance_width == 2 && clicks.tolerance_height == 3
	finish_api(mut native)
}

fn test_modal_styles_and_nonactivating_placement() {
	mut native := fresh_api()
	mock_ledger.state.active = 71
	mut window := new_window(WindowParams{ kind: .dialog, resizable: false, minimizable: false, focus: false, titlebar: [Titlebar{ title: ['modal title'.clone()] }], bounds: standard_params().bounds }, creation_info(&native)) or { panic(err) }
	created := last_call(.handle_message)
	assert created.text == 'modal title' && created.hwnd == 71
	assert created.style == ws_sysmenu | ws_popup | ws_caption
	assert created.extended_style == ws_ex_dlgmodalframe | ws_ex_noredirectionbitmap
	drop_owned(created)
	enabled := last_call(.enable_window)
	assert enabled.hwnd == 71 && !enabled.bool_value
	drop_owned(enabled)
	placement := last_call(.set_window_placement)
	assert placement.placement.show_command == .show_no_activate
	drop_owned(placement)
	window.drop()
	finish_api(mut native)
}

fn test_hidden_placement_fullscreen_activation_and_restore() {
	mut native := fresh_api()
	mock_ledger.state.visible = false
	mut window := new_window(WindowParams{ show: false, bounds: standard_params().bounds }, creation_info(&native)) or { panic(err) }
	assert count_calls(.set_window_placement) == 0
	window.toggle_fullscreen()
	assert mock_queues.jobs.len == 0 && !window.is_fullscreen()
	mock_ledger.state.iconic = true
	original_style := mock_ledger.state.style
	window.activate()
	drain_jobs()
	assert count_calls(.set_window_placement) == 1
	assert mock_ledger.state.foreground == 900 && mock_ledger.state.active == 900
	assert !mock_ledger.state.iconic && count_calls(.send_alt_input) == 2
	assert window.is_fullscreen()
	assert mock_ledger.state.style == original_style & ~(ws_thickframe | ws_sysmenu | ws_maximizebox | ws_minimizebox | ws_caption)
	entered := last_call(.set_window_pos)
	assert entered.point == DevicePoint{100, 200} && entered.rect.right == 2000 && entered.rect.bottom == 1400
	drop_owned(entered)
	assert window.window_bounds().kind == .fullscreen
	window.toggle_fullscreen()
	drain_jobs()
	assert !window.is_fullscreen() && mock_ledger.state.style == original_style
	restored := last_call(.set_window_pos)
	assert restored.point == DevicePoint{} && restored.rect.right == 815 && restored.rect.bottom == 631
	drop_owned(restored)
	window.drop()
	finish_api(mut native)
}

fn test_visibility_attention_input_state_and_native_errors() {
	mut native := fresh_api()
	mut window := new_window(standard_params(), creation_info(&native)) or { panic(err) }
	assert window.visibility() == .visible
	mock_ledger.state.cloaked = 1
	assert window.visibility() == .hidden
	mock_ledger.state.cloaked = 0
	mock_ledger.state.fail = NativeCall.is_cloaked
	// Rust is_ok_and returns false on a failed cloak query, so the window remains presentable.
	assert window.visibility() == .visible
	mock_ledger.state.fail = none
	assert window.mouse_position() == Point{40, 40}
	assert window.modifiers().control && window.capslock()
	window.request_attention()
	drain_jobs()
	assert count_calls(.flash_window) == 1
	mock_ledger.state.active = 900
	window.request_attention()
	drain_jobs()
	assert count_calls(.flash_window) == 1
	window.minimize()
	assert window.visibility() == .hidden
	window.drop()
	finish_api(mut native)
}

fn test_callback_replacement_input_transfer_and_cancelled_job_release_captures() {
	mut native := fresh_api()
	mut window := new_window(standard_params(), creation_info(&native)) or { panic(err) }
	window.on_input(tracked_callback('old_input'))
	window.on_input(tracked_callback('new_input'))
	assert mock_ledger.state.callback_drops['old_input'] == 1
	window.on_visibility_change(tracked_callback('visible'))
	window.set_input_handler(native_resource('old_handler'))
	window.set_input_handler(native_resource('retained_handler'))
	mut handler := window.take_input_handler() or { panic('input handler') }
	assert window.take_input_handler() == none
	handler_id := handler.id()
	window.resize(Size{42, 56})
	assert mock_queues.jobs.len == 1
	cancelled := mock_queues.jobs.pop()
	drop_owned(cancelled)
	assert count_calls(.set_window_pos) == 0
	window.drop()
	assert mock_ledger.state.callback_drops['visible'] == 1
	drain_jobs()
	assert mock_ledger.state.callback_drops['new_input'] == 1
	assert mock_ledger.state.released[handler_id] == 0
	handler.drop()
	assert mock_ledger.state.released[handler_id] == 1
	finish_api(mut native)
}

fn test_prompt_button_mapping_completion_cancellation_and_owned_channels() {
	mut native := fresh_api()
	mut window := new_window(standard_params(), creation_info(&native)) or { panic(err) }
	message := 'Save modified file?'.clone()
	detail := ['Unsaved buffer'.clone()]
	answers := [PromptButton{ kind: .ok, label: 'Save'.clone() },
		PromptButton{ kind: .other, label: 'Discard'.clone() },
		PromptButton{ kind: .cancel, label: 'Cancel'.clone() }]
	mock_ledger.state.prompt_outcome = PromptResult{ clicked_id: -2 }
	mut receiver := window.prompt(.warning, &message, &detail, &answers) or { panic('receiver') }
	drain_jobs()
	assert mock_ledger.state.prompt_sent == [1]
	assert mock_ledger.state.prompt_configs == ['Warning', 'Save modified file?', '1:Save', '-2:Discard',
		'2:Cancel', 'true']
	receiver.drop()
	mock_ledger.state.prompt_outcome = PromptResult{ cancelled: true }
	mut cancelled_receiver := window.prompt(.info, &message, &detail, &answers) or { panic('receiver') }
	drain_jobs()
	cancelled_receiver.drop()
	assert mock_ledger.state.prompt_sent == [1]
	mut queued_receiver := window.prompt(.critical, &message, &detail, &answers) or { panic('receiver') }
	cancelled := mock_queues.jobs.pop()
	drop_owned(cancelled)
	queued_receiver.drop()
	window.drop()
	finish_api(mut native)
}

fn test_renderer_atlas_gpu_ime_and_background_build_thresholds() {
	mut native := fresh_api()
	mut window := new_window(standard_params(), creation_info(&native)) or { panic(err) }
	mut scene := native_resource('scene')
	window.draw(&scene)
	assert count_calls(.renderer_draw) == 1
	mut atlas := window.sprite_atlas() or { panic(err) }
	gpu := window.gpu_specs() or { panic('gpu') }
	assert gpu.name == 'native GPU' && gpu.device_id == 5
	drop_owned(gpu)
	window.update_ime_position(Bounds{ origin: Point{10, 20}, size: Size{12, 10} })
	ime := last_call(.update_ime_position)
	assert ime.point == DevicePoint{15, 37}
	drop_owned(ime)
	mock_ledger.state.build = 17762
	window.set_background_appearance(.blurred)
	assert count_calls(.set_composition) == 0
	mock_ledger.state.build = 17763
	window.set_background_appearance(.blurred)
	accent := last_call(.set_composition)
	assert accent.accent.accent_state == 4 && accent.accent.gradient_color == u32(0x01000000)
	drop_owned(accent)
	mock_ledger.state.build = 22620
	window.set_background_appearance(.mica_backdrop)
	assert count_calls(.set_backdrop) == 0
	mock_ledger.state.build = 22621
	window.set_background_appearance(.mica_alt_backdrop)
	backdrop := last_call(.set_backdrop)
	assert backdrop.flags == 4
	drop_owned(backdrop)
	scene.drop()
	window.drop()
	drain_jobs()
	assert atlas.borrow().id() != 0
	atlas.drop()
	finish_api(mut native)
}

fn test_accessibility_native_reentry_and_adapter_callback_release() {
	mut native := fresh_api()
	mut window := new_window(standard_params(), creation_info(&native)) or { panic(err) }
	window.a11y_tree_update(native_resource('unused_tree'))
	assert count_calls(.a11y_raise) == 0
	window.a11y_init(tracked_callback('action'), tracked_callback('activation'))
	assert mock_queues.a11y.len == 1
	mock_queues.a11y[0].handler.do_action(native_resource('action_request'))
	mut guard := read_recover(&window.deref().borrow().state)
	mut tree := guard.get().a11y[0].activation.request_initial_tree() or { panic('tree') }
	guard.drop()
	tree.drop()
	window.a11y_tree_update(native_resource('update_tree'))
	assert mock_ledger.state.a11y_reentered && count_calls(.a11y_raise) == 1
	assert mock_ledger.state.events[0].kind == .action && mock_ledger.state.events[1].kind == .activation
	window.drop()
	drain_jobs()
	assert mock_queues.a11y.len == 0
	assert mock_ledger.state.callback_drops['action'] == 1 && mock_ledger.state.callback_drops['activation'] == 1
	finish_api(mut native)
}

fn test_drag_drop_paths_coordinates_medium_cleanup_and_early_return() {
	mut native := fresh_api()
	mut window := new_window(standard_params(), creation_info(&native)) or { panic(err) }
	window.on_input(tracked_callback('files'))
	handler := WindowsDragDropHandler{ owner: window.deref().clone() }
	mut data := native_resource('drop_data')
	mut drop_effect := DropEffect{}
	handler.drag_enter(&data, DevicePoint{80, 90}, mut drop_effect) or { panic(err) }
	assert drop_effect.value == 1 && mock_ledger.state.events.len == 1
	assert mock_ledger.state.events[0].paths == ['a file.txt', '目录/test']
	assert mock_ledger.state.events[0].position == Point{40, 40}
	for id, name in mock_ledger.state.names {
		if name == 'medium' {
			assert mock_ledger.state.released[id] == 1
		}
	}
	handler.drag_over(DevicePoint{50, 60}, mut drop_effect) or { panic(err) }
	handler.drag_leave() or { panic(err) }
	handler.drag_drop(&data, DevicePoint{65, 75}, mut drop_effect) or { panic(err) }
	assert mock_ledger.state.events[1].file_drop == .pending && mock_ledger.state.events[2].file_drop == .exited && mock_ledger.state.events[3].file_drop == .submit
	mock_ledger.state.valid_drop = false
	handler.drag_enter(&data, DevicePoint{}, mut drop_effect) or { panic(err) }
	assert drop_effect.value == 0 && mock_ledger.state.events.len == 4
	mock_ledger.state.valid_drop = true
	mock_ledger.state.empty_medium = true
	calls := count_calls(.drop_helper_enter)
	handler.drag_enter(&data, DevicePoint{}, mut drop_effect) or { panic(err) }
	assert count_calls(.drop_helper_enter) == calls
	drop_owned(handler)
	data.drop()
	window.drop()
	finish_api(mut native)
}

fn test_userdata_weak_native_destroy_and_unknown_handles() {
	mut native := fresh_api()
	assert window_from_hwnd(&native, 0) == none
	assert window_procedure(&native, 123, 5, 0, 0) == 17
	mut window := new_window(standard_params(), creation_info(&native)) or { panic(err) }
	mut retained := window_from_hwnd(&native, 900) or { panic('owner') }
	assert retained.borrow().hwnd == 900
	assert window_procedure(&native, 900, wm_ncdestroy, 0, 0) == 19
	assert window_from_hwnd(&native, 900) == none
	window.drop()
	drain_jobs()
	assert retained.borrow().hwnd == 900
	retained.drop()
	finish_api(mut native)
}
