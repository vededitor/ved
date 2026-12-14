module windowsplatform

import sync.arc

struct Counter {
	label string
mut:
	released int
}

struct CallbackContext {
	state u64
	kind  CallbackKind
mut:
	released int
}

struct LogEntry implements IClone {
	op           NativeOp
	hwnd         u64
	message_kind MessageKind
	values       []u64
	strings      []string
	paths        []NativeString
	commands     []CommandSpec
	writes       []CredentialsWrite
	boolean      bool
	object_ids   []u64
}

struct Detached {
mut:
	jobs   []Job
	leases []NativeResource
}

struct Fixture {
mut:
	counters                    []arc.Arc[windowsplatform.Counter]
	callbacks                   []arc.Arc[windowsplatform.CallbackContext]
	userdata                    []WeakInner
	workers                     []VSyncWorker
	queued                      []WeakJob
	detached                    []Detached
	windows                     []WindowRecord
	logs                        []LogEntry
	errors                      []string
	events                      []CallbackKind
	backend_releases            int
	serial                      u64
	failing                     []NativeOp
	failure_kind                FailureKind
	create_skipped              bool
	create_error                bool
	create_missing_sender       bool
	cursor                      u64 = 88
	active                      u64
	keyboard_consumed           bool = true
	power                       u64
	disabled                    string
	packaged                    bool
	session                     ?u32 = u32(4)
	station_visible             bool = true
	presentable                 bool = true
	signal                      bool = true
	callback_error              bool
	callback_reenter            bool
	callback_replace            bool
	quit_complete               bool
	now                         u64
	ticks                       []u64
	native_queue                []Object
	enqueue_on_clear            bool
	paint                       []Message
	input                       []Message
	messages                    []Message
	wake_values                 []bool
	dialog_count                u64 = 1
	dialog_paths                []NativeString
	dialog_owner_count          int
	credential_username         []u16
	credential_password         []u8
	credential_username_present bool = true
	credential_password_present bool = true
	credential_null             bool
	credential_size             u32
	shell_result                i64 = 33
	powershell_missing          bool
	dock_failure_raw            u64
	jump_entries                []WorkspaceEntry
	reason_pointer              &u16 = unsafe { nil }
	reason_len                  int
	reason_expected             []u16
	reason_checked              int
	leases_released             int
	retained_response           []arc.Arc[windowsplatform.Callback]
	registry                    []WeakWindows
	registry_read_checks        int
	recovery_unlocked_checks    int
}

fn fixture_release(id u64) {
	mut counter := unsafe { &Counter(voidptr(id)) }
	counter.released++
	assert counter.released == 1, counter.label
}

fn fixture_backend_release(id u64) {
	mut state := unsafe { &Fixture(voidptr(id)) }
	state.backend_releases++
	assert state.backend_releases == 1
}

fn fixture_callback_release(id u64) {
	mut context := unsafe { &CallbackContext(voidptr(id)) }
	context.released++
	assert context.released == 1
}

fn fixture_state(resource &NativeResource) &Fixture {
	return unsafe { &Fixture(voidptr(resource.id)) }
}

fn new_fixture() arc.Arc[windowsplatform.Fixture] {
	path := 'C:\\picked'
	return arc.new(Fixture{
		dialog_paths:        [native_string(&path)]
		credential_username: [
			u16(`u`),
			0,
		]
		credential_password: [u8(1), 2]
		credential_size:     2
	})
}

fn fixture_resource(state &Fixture, label string) NativeResource {
	mut data := unsafe { state }
	owner := arc.new(Counter{ label: label })
	id := unsafe { u64(voidptr(owner.get())) }
	data.counters << owner
	return NativeResource{ id: id, release: fixture_release }
}

fn fixture_object(state &Fixture, label string, raw u64) Object {
	return new_object(fixture_resource(state, label), raw)
}

fn fixture_environment(state &arc.Arc[windowsplatform.Fixture]) Environment {
	return new_environment(Backend{
		resource:        NativeResource{ id: unsafe { u64(voidptr(state.get())) }, release: fixture_backend_release }
		call:            fixture_call
		log:             fixture_log
		create_window:   fixture_create
		get_userdata:    fixture_get_userdata
		set_userdata:    fixture_set_userdata
		take_userdata:   fixture_take_userdata
		spawn_vsync:     fixture_spawn
		schedule:        fixture_schedule
		detach:          fixture_detach
		recover_devices: fixture_recover
		power_create:    fixture_power_create
		show_dialog:     fixture_dialog
	})
}

fn fixture_log(resource &NativeResource, _ LogLevel, message &string) {
	mut state := unsafe { fixture_state(resource) }
	state.errors << message.clone()
}

fn fixture_create(resource &NativeResource, environment &Environment, spec &PlatformWindowSpec, mut context CreationContext) !u64 {
	assert spec.extended_style == 0x80 && spec.parent == 0 && spec.style == 0
	assert spec.class_name == platform_window_class_name && spec.width == 0 && spec.height == 0
	mut state := unsafe { fixture_state(resource) }
	if state.create_missing_sender {
		for context.senders.len > 0 { drop_owned(context.senders.pop()) }
	}
	if !state.create_skipped {
		_ := window_procedure(environment, &Message{ hwnd: 100, kind: .nc_create }, mut context)!
	}
	if state.create_error { return error('fixture CreateWindowExW failure') }
	return 100
}

fn fixture_get_userdata(resource &NativeResource, _ u64) ?WeakInner {
	state := fixture_state(resource)
	if state.userdata.len == 0 { return none }
	return state.userdata[0].clone()
}

fn fixture_set_userdata(resource &NativeResource, _ u64, weak WeakInner) ! {
	mut state := unsafe { fixture_state(resource) }
	state.userdata << weak
}

fn fixture_take_userdata(resource &NativeResource, _ u64) ?WeakInner {
	mut state := unsafe { fixture_state(resource) }
	if state.userdata.len == 0 { return none }
	return state.userdata.pop()
}

fn fixture_spawn(resource &NativeResource, worker VSyncWorker) ! {
	mut state := unsafe { fixture_state(resource) }
	state.workers << worker
}

fn fixture_schedule(resource &NativeResource, queue QueueKind, job WeakJob) !NativeResource {
	mut state := unsafe { fixture_state(resource) }
	state.queued << job
	return fixture_resource(state, 'scheduled ${queue}')
}

fn fixture_detach(resource &NativeResource, job Job, lease NativeResource) ! {
	mut state := unsafe { fixture_state(resource) }
	state.detached << Detached{ jobs: [job], leases: [lease] }
}

fn fixture_recover(_ &NativeResource, environment &Environment, factory fn (&Environment) !Object) !Object {
	return factory(environment)
}

fn fixture_power_create(resource &NativeResource, version u32, flags u32, reason &[]u16) !u64 {
	assert version == 0 && flags == 1
	mut state := unsafe { fixture_state(resource) }
	state.reason_pointer = unsafe { &u16(reason.data) }
	state.reason_len = reason.len
	state.reason_expected = reason.clone()
	return 700
}

fn fixture_dialog(resource &NativeResource, environment &Environment, request &DialogRequest) !TaskResult {
	mut state := unsafe { fixture_state(resource) }
	state.dialog_owner_count = request.owners.len
	return request.run(environment, if request.owners.len > 0 {
		?u64(request.owners[0].raw())
	} else {
		?u64(none)
	})
}

fn fixture_callback(state &Fixture, kind CallbackKind) Callback {
	mut data := unsafe { state }
	context := arc.new(CallbackContext{ state: unsafe { u64(voidptr(state)) }, kind: kind })
	id := unsafe { u64(voidptr(context.get())) }
	data.callbacks << context
	return Callback{ resource: NativeResource{ id: id, release: fixture_callback_release }, invoke: fixture_invoke }
}

fn fixture_invoke(resource &NativeResource, inner &Inner, event &CallbackEvent) !CallbackReply {
	context := unsafe { &CallbackContext(voidptr(resource.id)) }
	mut state := unsafe { &Fixture(voidptr(context.state)) }
	state.events << event.kind
	if state.callback_reenter {
		state.callback_reenter = false
		before := state.events.len
		_ := inner.with_callback(event.kind, event.clone())!
		assert state.events.len == before
	}
	if state.callback_replace {
		state.callback_replace = false
		inner.set_callback(event.kind, fixture_callback(state, event.kind))
	}
	if state.callback_error {
		state.callback_error = false
		return error('fixture callback error')
	}
	return CallbackReply{ boolean: state.quit_complete }
}

fn fixture_call(resource &NativeResource, call &NativeCall) !NativeReply {
	mut state := unsafe { fixture_state(resource) }
	mut ids := []u64{}
	for index in 0 .. call.objects.len { ids << call.objects[index].raw() }
	state.logs << LogEntry{ op: call.op, hwnd: call.hwnd, message_kind: call.message.kind, values: call.values.clone(), strings: call.strings.clone(), paths: call.paths.clone(), commands: call.commands.clone(), writes: call.credentials.clone(), boolean: call.boolean, object_ids: ids }
	if state.registry.len > 0 {
		if all := state.registry[0].upgrade() {
			mut cell := unsafe { all.owner.get() }
			if call.op in [.window_is_presentable, .redraw_window, .lookup_window] || (call.op == .send_message && call.hwnd != 100) {
				exclusive := cell.mutex.value.try_wlock()
				if exclusive { cell.mutex.value.unlock() }
				assert !exclusive, 'registry read guard must span ${call.op}'
				assert cell.mutex.value.try_rlock(), 'registry allows simultaneous readers'
				cell.mutex.value.runlock()
				state.registry_read_checks++
			}
			if call.op == .sleep_millis && call.values[0] == 200 {
				assert cell.mutex.value.try_wlock(), 'first recovery read guard released before 200ms sleep'
				cell.mutex.value.unlock()
				state.recovery_unlocked_checks++
			}
			drop_owned(all)
		}
	}
	if call.op in state.failing {
		return NativeFailure{ kind: state.failure_kind, message: 'fixture ${call.op} failure' }
	}
	match call.op {
		.priority_queue_new {
			return NativeReply{
				objects: [fixture_object(state, 'sender', 1), fixture_object(state, 'receiver', 2)]
			}
		}
		.directwrite_new, .noop_text_system_new, .dispatcher_new, .draw_coordinator_new,
		.background_executor_new, .foreground_executor_new, .drop_target_helper_new,
		.jump_list_new, .notification_state_new, .directx_new, .vsync_provider_new,
		.keyboard_layout, .unknown_keyboard_layout, .keyboard_mapper,
		.ui_settings_new, .desktop_folder, .parse_display_name, .file_open_dialog_new,
		.file_save_dialog_new, .dialog_get_results, .array_item,
		.create_shell_item, .dialog_get_result, .screen_capture_sources {
			state.serial++
			return NativeReply{ objects: [fixture_object(state, call.op.str(), state.serial + 1000)] }
		}
		.random_validation { return NativeReply{ number: 123 } }
		.load_cursor { return NativeReply{ present: state.cursor != 0, number: state.cursor } }
		.get_system_power_status { return NativeReply{ present: true, number: state.power } }
		.environment_variable { return NativeReply{ text: state.disabled.clone() } }
		.get_current_package_full_name {
			return NativeReply{
				status: if state.packaged {
					.insufficient_buffer
				} else {
					.no_package
				}
			}
		}
		.get_module_handle { return NativeReply{ number: 20 } }
		.load_icon { return NativeReply{ number: 21 } }
		.default_window_procedure { return NativeReply{ integer: 900 } }
		.destroy_window {
			for state.userdata.len > 0 { drop_owned(state.userdata.pop()) }
		}
		.register_suspend_resume { return NativeReply{ number: 501 } }
		.register_power_setting { return NativeReply{ number: 502 } }
		.get_active_window { return NativeReply{ number: state.active } }
		.lookup_window {
			for index in 0 .. state.windows.len {
				if state.windows[index].handle == call.hwnd {
					return NativeReply{ windows: [state.windows[index].clone()] }
				}
			}
			return NativeReply{}
		}
		.window_new {
			window := WindowRecord{ handle: 200 + u64(state.windows.len), entity: call.values[0], hovered: true, objects: [fixture_object(state, 'window', 300)], dialog_owners: [fixture_object(state, 'dialog-owner', 400)], frame_signals: [fixture_object(state, 'frame-signal', 500)] }
			state.windows << window.clone()
			return NativeReply{ windows: [window] }
		}
		.window_key_down { return NativeReply{ present: state.keyboard_consumed, integer: 0 } }
		.send_message {
			if call.hwnd == 100 && call.message.kind == .gpu_device_lost && state.userdata.len > 0 {
				if inner := state.userdata[0].upgrade() {
					_ := inner.handle_msg(&call.message)!
					drop_owned(inner)
				}
			}
		}
		.window_is_presentable { return NativeReply{ boolean: state.presentable } }
		.wait_vsync { return NativeReply{ number: 3 } }
		.capture_frame_signal { return NativeReply{ present: state.signal, number: 9000 } }
		.graphical_environment {
			return NativeReply{ environment: GraphicalEnvironment{ session_id: state.session } }
		}
		.get_window_station { return NativeReply{ number: 9 } }
		.get_user_object_flags {
			return NativeReply{ number: if state.station_visible { u64(1) } else { u64(0) } }
		}
		.monotonic_millis {
			if state.ticks.len > 0 {
				value := state.ticks[0]
				state.ticks.delete(0)
				return NativeReply{ number: value }
			}
			return NativeReply{ number: state.now }
		}
		.queue_try_pop {
			if state.native_queue.len == 0 { return NativeReply{} }
			return NativeReply{ objects: [state.native_queue.pop()] }
		}
		.dispatcher_wake_store {
			state.wake_values << call.boolean
			if !call.boolean && state.enqueue_on_clear {
				state.enqueue_on_clear = false
				state.native_queue << fixture_object(state, 'raced-runnable', 800)
			}
		}
		.dispatcher_window { return NativeReply{ number: 100 } }
		.peek_paint_message {
			if state.paint.len == 0 { return NativeReply{} }
			return NativeReply{ present: true, messages: [state.paint.pop()] }
		}
		.peek_input_message {
			if state.input.len == 0 { return NativeReply{} }
			return NativeReply{ present: true, messages: [state.input.pop()] }
		}
		.get_message {
			if state.messages.len == 0 { return NativeReply{} }
			return NativeReply{ integer: 1, messages: [state.messages.pop()] }
		}
		.menu_owned, .action_boxed_clone {
			return NativeReply{ objects: [call.objects[0].clone()] }
		}
		.dock_menu_new {
			if call.objects[0].raw() == state.dock_failure_raw { return error('invalid dock menu') }
			return NativeReply{ dock_menus: [DockMenu{ name: 'menu ${call.objects[0].raw()}', description: 'detail', action: call.objects[0].clone() }] }
		}
		.update_jump_list { return NativeReply{ entries: state.jump_entries.clone() } }
		.notification_response { state.retained_response << call.callbacks[0].clone() }
		.current_exe {
			value := 'C:\\zed.exe'
			return NativeReply{ native_strings: [native_string(&value)] }
		}
		.process_id { return NativeReply{ number: 55 } }
		.powershell {
			if state.powershell_missing { return NativeReply{} }
			value := 'powershell.exe'
			return NativeReply{ native_strings: [native_string(&value)] }
		}
		.path_parent {
			value := 'C:\\'
			return NativeReply{ native_strings: [native_string(&value)] }
		}
		.canonicalize_path, .simplify_path {
			return NativeReply{ native_strings: [call.paths[0].clone()] }
		}
		.shell_execute {
			return NativeReply{ integer: state.shell_result, text: 'native shell error' }
		}
		.array_count { return NativeReply{ number: state.dialog_count } }
		.shell_item_display_name {
			return NativeReply{ native_strings: state.dialog_paths.clone(), objects: [fixture_object(state, 'CoTaskMemFree', 601)] }
		}
		.auto_hide_scrollbars { return NativeReply{ boolean: true } }
		.credentials_target_name { return NativeReply{ text: 'zed:${call.strings[0]}' } }
		.system_time_filetime { return NativeReply{ number: 12345 } }
		.credential_read {
			if state.credential_null { return NativeReply{} }
			return NativeReply{ credentials: [CredentialBuffer{ allocation: fixture_object(state, 'CredFree', 602), username_present: state.credential_username_present, username: state.credential_username.clone(), password_present: state.credential_password_present, password: state.credential_password.clone(), password_size: state.credential_size }] }
		}
		.power_clear_request, .close_handle {
			if call.hwnd == 700 {
				for index in 0 .. state.reason_len {
					assert unsafe { state.reason_pointer[index] } == state.reason_expected[index]
				}
				state.reason_checked++
			}
		}
		.displays, .primary_display, .clipboard_read {
			return NativeReply{ objects: [fixture_object(state, call.op.str(), 901)] }
		}
		.system_appearance { return NativeReply{ appearance: .dark } }
		else {}
	}
	return NativeReply{}
}

fn count_calls(state &Fixture, op NativeOp) int {
	mut count := 0
	for index in 0 .. state.logs.len { if state.logs[index].op == op { count++ } }
	return count
}

fn last_call(state &Fixture, op NativeOp) LogEntry {
	for index := state.logs.len - 1; index >= 0; index-- {
		if state.logs[index].op == op { return state.logs[index].clone() }
	}
	panic('missing operation ${op}')
}

fn run_queued(state &Fixture) {
	mut data := unsafe { state }
	for data.queued.len > 0 {
		weak := data.queued.pop()
		if job := weak.upgrade() {
			job.execute()
			drop_owned(job)
		}
		drop_owned(weak)
	}
	for data.detached.len > 0 {
		mut detached := data.detached.pop()
		for detached.jobs.len > 0 { drop_owned(detached.jobs.pop()) }
		for detached.leases.len > 0 { drop_owned(detached.leases.pop()) }
	}
}

fn release_fixture_owners(state &Fixture) {
	mut data := unsafe { state }
	for data.workers.len > 0 { drop_owned(data.workers.pop()) }
	for data.userdata.len > 0 { drop_owned(data.userdata.pop()) }
	for data.queued.len > 0 { drop_owned(data.queued.pop()) }
	for data.detached.len > 0 {
		mut detached := data.detached.pop()
		for detached.jobs.len > 0 { drop_owned(detached.jobs.pop()) }
		for detached.leases.len > 0 { drop_owned(detached.leases.pop()) }
	}
	for data.windows.len > 0 { drop_owned(data.windows.pop()) }
	for data.native_queue.len > 0 { drop_owned(data.native_queue.pop()) }
	for data.retained_response.len > 0 {
		mut owner := data.retained_response.pop()
		owner.drop()
	}
	for data.registry.len > 0 { drop_owned(data.registry.pop()) }
}

fn assert_released(state &Fixture) {
	assert state.backend_releases == 1
	for index in 0 .. state.counters.len {
		if state.counters[index].get().released != 1 {
			eprintln('RETAINED ${index}: ${state.counters[index].get().label}')
		}
	}
	for index in 0 .. state.counters.len {
		assert state.counters[index].get().released == 1, state.counters[index].get().label
	}
	for index in 0 .. state.callbacks.len {
		assert state.callbacks[index].get().released == 1
	}
}

fn finish(state &arc.Arc[windowsplatform.Fixture], mut platform Platform, mut environment Environment) {
	platform.drop()
	release_fixture_owners(state.get())
	environment.drop()
	assert_released(state.get())
}

fn take_ready(mut task Task) !TaskResult {
	mut poll := task.take_result()!
	assert poll.ready && poll.results.len == 1
	return poll.results.pop()
}

fn expect_task_error(mut task Task, expected string) {
	result := task.take_result() or {
		assert err.msg().contains(expected)
		return
	}
	drop_owned(result)
	assert false, 'expected task error: ${expected}'
}

fn test_utf16_restart_quoting_and_credential_decoding() {
	println('CASE utf16_restart_quoting_and_credential_decoding')
	empty := []NativeString{}
	assert encode_restart_arguments(&empty).units.len == 0
	values := ['--user-data-dir', r'C:\Zed Data', r'C:\', 'a"b', '', r'x\"y']
	mut arguments := []NativeString{}
	for index in 0 .. values.len { arguments << native_string(&values[index]) }
	expected := r'"--user-data-dir" "C:\Zed Data" "C:\\" "a\"b" "" "x\\\"y"'
	assert encode_restart_arguments(&arguments).text()! == expected
	raw := [NativeString{ units: [u16(0xd800), u16(`\\`)] }]
	assert encode_restart_arguments(&raw).units == [u16(`"`), 0xd800, u16(`\\`), u16(`\\`), u16(`"`)]
	unicode := 'a😀水'
	assert native_string(&unicode).text()! == unicode
	missing := CredentialBuffer{ allocation: new_object(NativeResource{}, 0), username_present: false, password_present: false, password_size: 200 }
	value := username_and_password(&missing)!
	assert value.username == '' && value.password.len == 0
	normal := CredentialBuffer{
		allocation:       new_object(NativeResource{}, 0)
		username_present: true
		username:         [
			u16(`a`),
			0,
			u16(`b`),
		]
		password_present: true
		password:         [u8(0), 3, 4]
		password_size:    2
	}
	decoded := username_and_password(&normal)!
	assert decoded.username == 'a' && decoded.password == [u8(0), 3]
	bad := CredentialBuffer{
		allocation:       new_object(NativeResource{}, 0)
		username_present: true
		username:         [
			u16(0xd800),
			0,
		]
	}
	result := username_and_password(&bad) or {
		assert err.msg().contains('UTF-16')
		Credentials{}
	}
	assert result.username == ''
}

fn test_power_request_retains_original_reason_until_native_close() {
	println('CASE power_request_retains_original_reason_until_native_close')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	reason := 'Keep 😀 awake'
	mut request := prevent_idle_sleep(&environment, &reason)!
	assert state.get().reason_pointer == unsafe { &u16(request.reason.data) }
	assert environment.strong_count() == 2
	request.drop()
	assert state.get().reason_checked == 2
	assert count_calls(state.get(), .power_clear_request) == 1
	assert count_calls(state.get(), .close_handle) == 1
	request.drop()
	assert count_calls(state.get(), .close_handle) == 1
	mut data := unsafe { state.get() }
	data.failing = [.power_set_request]
	expect_power_error(&environment, &reason)
	assert count_calls(state.get(), .close_handle) == 2
	assert state.get().reason_checked == 3
	environment.drop()
	assert_released(state.get())
}

fn test_constructor_permanent_headless_and_native_lifetime() {
	println('CASE constructor_permanent_headless_and_native_lifetime')
	state := new_fixture()
	mut data := unsafe { state.get() }
	data.disabled = 'true'
	data.power = 1
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), true)!
	snapshot := platform.snapshot()
	assert snapshot.headless && !snapshot.windowed
	assert snapshot.disable_direct_composition && snapshot.low_power_mode
	assert snapshot.icon == 0 && snapshot.cursor_visible && (snapshot.current_cursor or { 0 }) == u64(88)
	assert count_calls(state.get(), .noop_text_system_new) == 1
	assert count_calls(state.get(), .directwrite_new) == 0
	assert count_calls(state.get(), .drop_target_helper_new) == 0
	mut task := platform.request_windowing(WindowingRequest{ mode: .windowed })
	expect_task_error(mut task, 'created headless')
	task.drop()
	platform.on_system_wake(fixture_callback(state.get(), .system_wake))
	platform.on_system_wake(fixture_callback(state.get(), .system_wake))
	platform.on_power_mode_change(fixture_callback(state.get(), .low_power_mode_change))
	platform.on_power_mode_change(fixture_callback(state.get(), .low_power_mode_change))
	assert count_calls(state.get(), .register_suspend_resume) == 1
	assert count_calls(state.get(), .register_power_setting) == 1
	platform.on_thermal_state_change(fixture_callback(state.get(), .reopen))
	assert platform.thermal_state() == .nominal
	assert state.get().callbacks[4].get().released == 1
	finish(&state, mut platform, mut environment)
	assert count_calls(state.get(), .destroy_window) == 1
	assert count_calls(state.get(), .unregister_suspend_resume) == 1
	assert count_calls(state.get(), .unregister_power_setting) == 1
	assert count_calls(state.get(), .ole_uninitialize) == 1
}

fn test_window_userdata_creation_failure_and_weak_expiry() {
	println('CASE window_userdata_creation_failure_and_weak_expiry')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	windows := new_window_collection()
	mut context := CreationContext{ windows: windows.downgrade(), validation_number: 123 }
	assert window_procedure(&environment, &Message{ kind: .nc_create, hwnd: 100 }, mut context)! == 0
	assert context.errors == ['missing main sender']
	assert state.get().userdata.len == 0
	mut complete := CreationContext{ windows: windows.downgrade(), validation_number: 123, senders: [fixture_object(state.get(), 'sender', 1)], receivers: [fixture_object(state.get(), 'receiver', 2)] }
	assert window_procedure(&environment, &Message{ kind: .nc_create, hwnd: 100 }, mut complete)! == 900
	assert complete.inners.len == 1 && state.get().userdata.len == 1
	assert window_procedure(&environment, &Message{ kind: .query_end_session, hwnd: 100 }, mut complete)! == 1
	drop_owned(complete.inners.pop())
	assert window_procedure(&environment, &Message{ kind: .other, hwnd: 100 }, mut complete)! == 900
	assert window_procedure(&environment, &Message{ kind: .nc_destroy, hwnd: 100 }, mut complete)! == 900
	assert state.get().userdata.len == 0
	drop_owned(complete)
	drop_owned(context)
	drop_owned(windows)
	environment.drop()
	assert_released(state.get())
}

fn test_callback_take_restore_reentrancy_replacement_errors_and_power() {
	println('CASE callback_take_restore_reentrancy_replacement_errors_and_power')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), true)!
	platform.on_displays_changed(fixture_callback(state.get(), .displays_changed))
	mut data := unsafe { state.get() }
	data.callback_reenter = true
	data.callback_replace = true
	assert platform.owner.get().inner.handle_displays_changed()!.value == 0
	assert state.get().events == [CallbackKind.displays_changed]
	assert state.get().callbacks[0].get().released == 0
	assert state.get().callbacks[1].get().released == 1
	data.callback_error = true
	failed := platform.owner.get().inner.handle_displays_changed() or {
		assert err.msg().contains('callback error')
		Handled{}
	}
	assert !failed.present
	assert platform.owner.get().inner.handle_displays_changed()!.value == 0
	platform.on_system_sleep(fixture_callback(state.get(), .system_sleep))
	data.failing = [.register_suspend_resume]
	platform.on_system_wake(fixture_callback(state.get(), .system_wake))
	data.failing = []NativeOp{}
	platform.on_system_wake(fixture_callback(state.get(), .system_wake))
	assert count_calls(state.get(), .register_suspend_resume) == 2
	platform.on_power_mode_change(fixture_callback(state.get(), .low_power_mode_change))
	inner := platform.inner()
	_ := inner.handle_power_broadcast(&Message{ power_event: .suspend })!
	_ := inner.handle_power_broadcast(&Message{ power_event: .resume_automatic })!
	saving := Message{
		power_event:   .setting_change
		power_setting: PowerSetting{
			present:              true
			guid_is_power_saving: true
			data_length:          4
			data:                 [
				u8(1),
				0,
				0,
				0,
			]
		}
	}
	_ := inner.handle_power_broadcast(&saving)!
	_ := inner.handle_power_broadcast(&saving)!
	assert platform.power_mode() == .low_power
	assert state.get().events.filter(it == .low_power_mode_change).len == 1
	malformed := [PowerSetting{}, PowerSetting{
		present:              true
		guid_is_power_saving: false
		data_length:          4
		data:                 [
			u8(1),
			0,
			0,
			0,
		]
	}, PowerSetting{
		present:              true
		guid_is_power_saving: true
		data_length:          3
		data:                 [
			u8(1),
			0,
			0,
		]
	}, PowerSetting{
		present:              true
		guid_is_power_saving: true
		data_length:          4
		data:                 [
			u8(2),
			0,
			0,
			0,
		]
	}]
	for index in 0 .. malformed.len {
		assert power_saving_status(&malformed[index]) == none
	}
	drop_owned(inner)
	finish(&state, mut platform, mut environment)
}

fn test_windowing_transitions_vsync_stop_and_owner_release() {
	println('CASE windowing_transitions_vsync_stop_and_owner_release')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), false)!
	assert count_calls(state.get(), .directwrite_new) == 1
	assert platform.snapshot().icon == 21
	platform.set_initial_windowing(WindowingRequest{ mode: .headless })
	platform.connect_initially()
	assert !platform.is_windowed() && state.get().workers.len == 0
	mut before := platform.request_windowing(WindowingRequest{ mode: .headless })
	expect_task_error(mut before, 'already headless')
	before.drop()
	mut task := platform.request_windowing(WindowingRequest{ mode: .windowed, environment: GraphicalEnvironment{ session_id: u32(4) } })
	result := take_ready(mut task)!
	drop_owned(result)
	task.drop()
	assert platform.is_windowed() && state.get().workers.len == 1
	assert !state.get().workers[0].stopped()
	window := platform.open_window(11, WindowParams{ object: fixture_object(state.get(), 'params', 44) })!
	assert window.handle == 200
	creation := platform.generate_creation_info()
	assert creation.validation_number == 123
	drop_owned(creation)
	drop_owned(window)
	mut duplicate := platform.request_windowing(WindowingRequest{ mode: .windowed })
	expect_task_error(mut duplicate, 'already windowed')
	duplicate.drop()
	assert platform.owner.get().inner.close_one_window(200)
	platform.detach_gpu()
	assert !platform.is_windowed()
	assert state.get().workers[0].stopped()
	assert state.get().workers.len == 1
	mut data := unsafe { state.get() }
	mut worker := data.workers.pop()
	worker.run()!
	worker.drop()
	mut mismatched := platform.request_windowing(WindowingRequest{ mode: .windowed, environment: GraphicalEnvironment{ session_id: u32(9) } })
	expect_task_error(mut mismatched, 'not session 9')
	mismatched.drop()
	data.station_visible = false
	platform.set_initial_windowing(WindowingRequest{ mode: .windowed })
	platform.connect_initially()
	assert !platform.is_windowed()
	finish(&state, mut platform, mut environment)
}

fn expect_power_error(environment &Environment, reason &string) {
	result := prevent_idle_sleep(environment, reason) or {
		assert err.msg().contains('set the Windows power request')
		return
	}
	drop_owned(result)
	assert false, 'expected PowerSetRequest error'
}

fn test_vsync_presentability_short_circuit_recovery_and_hidden_signals() {
	println('CASE vsync_presentability_short_circuit_recovery_and_hidden_signals')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), false)!
	platform.attach_gpu()!
	window := platform.open_window(9, WindowParams{ object: fixture_object(state.get(), 'params', 9) })!
	drop_owned(window)
	mut data := unsafe { state.get() }
	mut worker := data.workers.pop()
	provider := fixture_object(state.get(), 'provider', 8)
	assert worker.step(&provider)!
	assert count_calls(state.get(), .record_frame_signal) == 1
	assert count_calls(state.get(), .redraw_window) == 1
	assert last_call(state.get(), .post_message).message_kind == .presentability_changed
	assert worker.step(&provider)!
	assert count_calls(state.get(), .post_message) == 1
	data.presentable = false
	assert worker.step(&provider)!
	assert count_calls(state.get(), .take_frame_signal) == 1
	assert count_calls(state.get(), .post_message) == 2
	data.signal = false
	assert worker.step(&provider)!
	assert count_calls(state.get(), .take_frame_signal) == 1
	assert count_calls(state.get(), .redraw_window) == 4
	data.failing = [.device_removed_reason]
	platform.owner.get().invalidate.store(true)
	assert worker.step(&provider)!
	assert platform.owner.get().invalidate.load()
	assert count_calls(state.get(), .directx_new) == 2
	assert count_calls(state.get(), .send_message) == 3
	assert state.get().logs.filter(it.op == .sleep_millis).map(it.values[0]) == [
		u64(350),
		200,
	]
	data.failing = []NativeOp{}
	assert worker.step(&provider)!
	assert !platform.owner.get().invalidate.load()
	assert count_calls(state.get(), .directx_new) == 3
	platform.detach_gpu()
	latest := fixture_object(state.get(), 'stale-recovered', 90)
	stale_message := Message{ objects: [latest.clone()] }
	_ := platform.owner.get().inner.handle_device_lost(&stale_message)!
	drop_owned(stale_message)
	assert !platform.is_windowed()
	drop_owned(latest)
	worker.drop()
	drop_owned(provider)
	finish(&state, mut platform, mut environment)
}

fn test_foreground_timeout_paints_once_drains_input_and_reposts() {
	println('CASE foreground_timeout_paints_once_drains_input_and_reposts')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), true)!
	mut data := unsafe { state.get() }
	data.ticks = [u64(0), 9, 10]
	data.native_queue << fixture_object(state.get(), 'runnable', 1)
	data.paint = [Message{ hwnd: 7, raw_message: 1 }, Message{ hwnd: 8, raw_message: 2 }]
	data.input = [Message{ hwnd: 9, raw_message: 3 }, Message{ hwnd: 10, raw_message: 4 }]
	data.failing = [.post_message]
	assert platform.owner.get().inner.run_foreground_task()!.value == 0
	assert count_calls(state.get(), .run_runnable) == 1
	assert count_calls(state.get(), .peek_paint_message) == 1
	assert count_calls(state.get(), .peek_input_message) == 3
	assert count_calls(state.get(), .dispatch_message) == 3
	assert state.get().paint.len == 1 && state.get().input.len == 0
	assert state.get().wake_values == [false]
	assert last_call(state.get(), .post_message).message_kind == .task_dispatched
	finish(&state, mut platform, mut environment)
}

fn test_foreground_enqueue_race_accelerator_validation_and_shutdown() {
	println('CASE foreground_enqueue_race_accelerator_validation_and_shutdown')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), false)!
	platform.attach_gpu()!
	window := platform.open_window(12, WindowParams{ object: fixture_object(state.get(), 'params', 1) })!
	mut data := unsafe { state.get() }
	data.enqueue_on_clear = true
	assert platform.owner.get().inner.run_foreground_task()!.value == 0
	assert state.get().wake_values == [false, true, false]
	assert count_calls(state.get(), .run_runnable) == 1
	key := Message{ hwnd: window.handle, kind: .key_down }
	assert platform.owner.get().inner.translate_accelerator(&key)
	assert !platform.owner.get().inner.translate_accelerator(&Message{ hwnd: window.handle, kind: .other })
	assert !platform.owner.get().inner.translate_accelerator(&Message{ hwnd: 999, kind: .key_down })
	assert platform.owner.get().inner.handle_msg(&Message{ kind: .displays_changed, wparam: 999 })! == 900
	assert platform.owner.get().inner.handle_msg(&Message{ kind: .query_end_session })! == 1
	platform.on_quit(fixture_callback(state.get(), .quit))
	assert platform.owner.get().inner.handle_msg(&Message{ kind: .end_session, wparam: 0 })! == 900
	assert platform.owner.get().inner.handle_msg(&Message{ kind: .end_session, wparam: 1 })! == 0
	assert count_calls(state.get(), .post_quit) == 1
	data.quit_complete = true
	assert platform.owner.get().inner.handle_end_session()!.value == 0
	assert count_calls(state.get(), .process_exit) == 1
	assert count_calls(state.get(), .post_quit) == 1
	assert platform.owner.get().inner.handle_display_change(100).value == 0
	assert last_call(state.get(), .post_message).message_kind == .displays_changed
	drop_owned(window)
	finish(&state, mut platform, mut environment)
}

fn test_deferred_restart_cancellation_and_executor_owner_lifetimes() {
	println('CASE deferred_restart_cancellation_and_executor_owner_lifetimes')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), true)!
	binary := r'D:\zed new.exe'
	first := 'a"b'
	second := r'C:\data\'
	platform.restart(native_string(&binary), [native_string(&first), native_string(&second)])
	assert count_calls(state.get(), .current_exe) == 1
	assert count_calls(state.get(), .spawn_process) == 0
	assert state.get().detached.len == 1
	run_queued(state.get())
	assert count_calls(state.get(), .spawn_process) == 1
	assert count_calls(state.get(), .post_quit) == 1
	command := last_call(state.get(), .spawn_process)
	assert command.commands[0].program.text()! == 'powershell.exe'
	assert command.commands[0].environment['ZED_RESTART_PID'].text()! == '55'
	assert command.commands[0].environment['ZED_RESTART_EXECUTABLE'].text()! == binary
	assert command.commands[0].environment['ZED_RESTART_ARGUMENTS'].text()! == r'"a\"b" "C:\data\\"'
	assert command.commands[0].arguments[1].text()!.contains('SetEnvironmentVariable("ZED_RESTART_PID", $null)')
	mut data := unsafe { state.get() }
	data.failing = [.spawn_process]
	platform.restart(none, []NativeString{})
	run_queued(state.get())
	assert count_calls(state.get(), .post_quit) == 1
	data.failing = []NativeOp{}
	data.powershell_missing = true
	platform.restart(none, []NativeString{})
	assert state.get().queued.len == 0
	mut cancelled := queue_job(&environment, .background, JobPayload{ kind: .open_url, paths: [native_string(&binary)] })
	assert !cancelled.is_complete()
	cancelled.drop()
	run_queued(state.get())
	assert count_calls(state.get(), .shell_execute) == 0
	platform.quit()
	assert count_calls(state.get(), .post_quit) == 1
	run_queued(state.get())
	assert count_calls(state.get(), .post_quit) == 2
	finish(&state, mut platform, mut environment)
}

fn test_credentials_limits_utf16_nulls_errors_and_credfree() {
	println('CASE credentials_limits_utf16_nulls_errors_and_credfree')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), true)!
	url := 'https://example.test'
	username := 'user😀'
	too_large := []u8{len: credential_blob_limit + 1}
	mut rejected := platform.write_credentials(&url, &username, &too_large)
	expect_task_error(mut rejected, '2560 bytes')
	rejected.drop()
	assert state.get().queued.len == 0 && count_calls(state.get(), .credentials_target_name) == 0
	allowed := []u8{len: credential_blob_limit, init: 19}
	mut write := platform.write_credentials(&url, &username, &allowed)
	assert !write.is_complete()
	run_queued(state.get())
	written := take_ready(mut write)!
	drop_owned(written)
	write.drop()
	record := last_call(state.get(), .credential_write)
	assert record.writes[0].password.len == credential_blob_limit
	assert record.writes[0].last_written == 12345 && record.writes[0].credential_type == 1 && record.writes[0].persist == 2
	assert decode_utf16(&record.writes[0].username, false, true)! == username
	assert decode_utf16(&record.writes[0].target_name, false, true)! == 'zed:${url}'
	mut read := platform.read_credentials(&url)
	run_queued(state.get())
	loaded := take_ready(mut read)!
	assert loaded.present && loaded.credentials[0].username == 'u' && loaded.credentials[0].password == [
		u8(1),
		2,
	]
	drop_owned(loaded)
	read.drop()
	mut data := unsafe { state.get() }
	data.credential_username_present = false
	data.credential_password_present = false
	data.credential_size = 3000
	mut absent_parts := platform.read_credentials(&url)
	run_queued(state.get())
	absent := take_ready(mut absent_parts)!
	assert absent.present && absent.credentials[0].username == '' && absent.credentials[0].password.len == 0
	drop_owned(absent)
	absent_parts.drop()
	data.credential_username_present = true
	data.credential_username = [u16(0xd800), 0]
	mut invalid := platform.read_credentials(&url)
	run_queued(state.get())
	expect_task_error(mut invalid, 'UTF-16')
	invalid.drop()
	for index in 0 .. state.get().counters.len {
		if state.get().counters[index].get().label == 'CredFree' {
			assert state.get().counters[index].get().released == 1
		}
	}
	data.failing = [.credential_read]
	data.failure_kind = .not_found_hresult
	mut missing := platform.read_credentials(&url)
	run_queued(state.get())
	missing_value := take_ready(mut missing)!
	assert !missing_value.present
	drop_owned(missing_value)
	missing.drop()
	data.failure_kind = .other
	mut failed := platform.read_credentials(&url)
	run_queued(state.get())
	expect_task_error(mut failed, 'credential_read')
	failed.drop()
	data.failing = [.credential_delete]
	data.failure_kind = .not_found_hresult
	mut deletion := platform.delete_credentials(&url)
	run_queued(state.get())
	expect_task_error(mut deletion, 'credential_delete')
	deletion.drop()
	data.failing = []NativeOp{}
	data.credential_null = true
	mut null_read := platform.read_credentials(&url)
	run_queued(state.get())
	null_value := take_ready(mut null_read)!
	assert !null_value.present
	drop_owned(null_value)
	null_read.drop()
	finish(&state, mut platform, mut environment)
}

fn test_dialog_options_cancel_zero_results_utf16_and_owned_owner() {
	println('CASE dialog_options_cancel_zero_results_utf16_and_owned_owner')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), false)!
	platform.attach_gpu()!
	window := platform.open_window(17, WindowParams{ object: fixture_object(state.get(), 'params', 8) })!
	mut data := unsafe { state.get() }
	data.active = window.handle
	prompt := 'Choose'
	mut task := platform.prompt_for_paths(PathPromptOptions{ multiple: true, directories: true, prompt: prompt })
	assert !task.is_complete() && state.get().dialog_owner_count == 0
	run_queued(state.get())
	result := take_ready(mut task)!
	assert result.present && result.paths.len == 1
	assert result.paths[0].text()! == 'C:\\picked'
	assert state.get().dialog_owner_count == 1
	assert last_call(state.get(), .dialog_set_options).values == [u64(0x1220)]
	assert last_call(state.get(), .dialog_show).hwnd == 400
	assert last_call(state.get(), .dialog_set_ok_button_label).strings == ['Choose']
	drop_owned(result)
	task.drop()
	data.failing = [.dialog_show]
	data.failure_kind = .cancelled_hresult
	cancelled := file_open_dialog(&environment, PathPromptOptions{}, none)!
	assert !cancelled.present
	drop_owned(cancelled)
	data.failing = []NativeOp{}
	data.dialog_count = 0
	zero := file_open_dialog(&environment, PathPromptOptions{}, none)!
	assert !zero.present
	drop_owned(zero)
	data.dialog_count = 1
	data.dialog_paths = [NativeString{ units: [u16(0xd800), 0] }]
	expect_open_error(&environment, 'UTF-16')
	data.dialog_paths = [NativeString{ units: [u16(`x`), 0] }]
	data.dialog_count = 2
	multiple := file_open_dialog(&environment, PathPromptOptions{ multiple: true }, none)!
	assert multiple.paths.len == 2 && multiple.paths[1].text()! == 'x'
	drop_owned(multiple)
	mut queued := platform.prompt_for_paths(PathPromptOptions{})
	queued.drop()
	run_queued(state.get())
	drop_owned(window)
	finish(&state, mut platform, mut environment)
}

fn expect_open_error(environment &Environment, expected string) {
	value := file_open_dialog(environment, PathPromptOptions{}, none) or {
		assert err.msg().contains(expected)
		return
	}
	drop_owned(value)
	assert false, 'expected file open failure'
}

fn test_save_dialog_nonfatal_folder_name_failures_and_strict_result() {
	println('CASE save_dialog_nonfatal_folder_name_failures_and_strict_result')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), true)!
	directory := r'C:\dir'
	native_directory := native_string(&directory)
	mut data := unsafe { state.get() }
	data.failing = [.dialog_set_folder, .dialog_set_file_name]
	suggested_name := 'file.txt'
	mut task := platform.prompt_for_new_path(&native_directory, &suggested_name)
	run_queued(state.get())
	result := take_ready(mut task)!
	assert result.present && result.paths.len == 1
	assert last_call(state.get(), .dialog_set_file_types).strings == ['All files', '*.*']
	assert count_calls(state.get(), .dialog_set_folder) == 1 && count_calls(state.get(), .dialog_set_file_name) == 1
	drop_owned(result)
	task.drop()
	data.failing = [.canonicalize_path]
	saved := file_save_dialog(&environment, native_string(&directory), none, none)!
	assert saved.present
	drop_owned(saved)
	assert count_calls(state.get(), .dialog_set_folder) == 1
	data.failing = [.dialog_show]
	data.failure_kind = .cancelled_hresult
	cancelled := file_save_dialog(&environment, NativeString{}, none, none)!
	assert !cancelled.present
	drop_owned(cancelled)
	data.failing = []NativeOp{}
	data.dialog_paths = [NativeString{ units: [u16(0xdc00), 0] }]
	expect_save_error(&environment)
	finish(&state, mut platform, mut environment)
}

fn expect_save_error(environment &Environment) {
	value := file_save_dialog(environment, NativeString{}, none, none) or {
		assert err.msg().contains('UTF-16')
		return
	}
	drop_owned(value)
	assert false, 'expected file save failure'
}

fn test_shell_fallback_dock_menu_updates_and_action_errors() {
	println('CASE shell_fallback_dock_menu_updates_and_action_errors')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), true)!
	path := r'C:\file.txt'
	native_path := native_string(&path)
	mut data := unsafe { state.get() }
	data.failing = [.open_folder_and_select_items]
	data.failure_kind = .file_not_found_raw
	open_target_in_explorer(&environment, &native_path)!
	assert count_calls(state.get(), .shell_execute) == 1
	assert last_call(state.get(), .shell_execute).paths[0].text()! == 'C:\\'
	data.failure_kind = .other
	expect_explorer_error(&environment, &native_path)
	assert count_calls(state.get(), .shell_execute) == 1
	data.failing = []NativeOp{}
	empty_text := ''
	empty_path := NativeString{}
	platform.open_url(&empty_text)
	platform.reveal_path(&empty_path)
	platform.open_with_system(&empty_path)
	assert state.get().queued.len == 0
	platform.reveal_path(&native_path)
	platform.open_with_system(&native_path)
	run_queued(state.get())
	assert count_calls(state.get(), .open_folder_and_select_items) == 3
	data.dock_failure_raw = 2
	first := fixture_object(state.get(), 'first-action', 1)
	failed := fixture_object(state.get(), 'invalid-action', 2)
	mut task := platform.update_jump_list([MenuItem{ object: first.clone() },
		MenuItem{ object: failed.clone() }], [WorkspaceEntry{ paths: [native_path.clone()] }])
	run_queued(state.get())
	result := take_ready(mut task)!
	drop_owned(result)
	task.drop()
	assert state.get().errors.contains('invalid dock menu')
	platform.on_app_menu_action(fixture_callback(state.get(), .app_menu_action))
	assert platform.owner.get().inner.handle_dock_action_event(0)!.value == 0
	assert platform.owner.get().inner.handle_dock_action_event(1)!.value == 1
	assert state.get().events == [CallbackKind.app_menu_action]
	data.failing = [.update_jump_list]
	mut ignored := platform.platform_update_jump_list([]MenuItem{}, []WorkspaceEntry{})
	run_queued(state.get())
	empty := take_ready(mut ignored)!
	assert empty.entries.len == 0
	drop_owned(empty)
	ignored.drop()
	platform.set_dock_menu([MenuItem{ object: first.clone() }])
	run_queued(state.get())
	platform.perform_dock_menu_action(5)
	assert last_call(state.get(), .post_message).message_kind == .dock_menu_action
	drop_owned(first)
	drop_owned(failed)
	finish(&state, mut platform, mut environment)
}

fn expect_explorer_error(environment &Environment, target &NativeString) {
	open_target_in_explorer(environment, target) or {
		assert err.msg().contains('Can not open target path')
		return
	}
	assert false, 'expected Explorer error'
}

fn test_public_platform_native_getters_notifications_cursor_and_idle_guard() {
	println('CASE public_platform_native_getters_notifications_cursor_and_idle_guard')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), false)!
	assert platform.platform_info().os == .windows
	background := platform.background_executor()
	foreground := platform.foreground_executor()
	text_system := platform.text_system()
	assert background.raw() > 0 && foreground.raw() > 0 && text_system.raw() > 0
	drop_owned(background)
	drop_owned(foreground)
	drop_owned(text_system)
	mut data := unsafe { state.get() }
	data.failing = [.keyboard_layout]
	layout := platform.keyboard_layout()!
	drop_owned(layout)
	assert count_calls(state.get(), .unknown_keyboard_layout) == 1
	data.failing = []NativeOp{}
	mapper := platform.keyboard_mapper()!
	displays := platform.displays()!
	primary := platform.primary_display() or { panic('missing fixture display') }
	capture := platform.screen_capture_sources()!
	assert platform.is_screen_capture_supported() && platform.window_appearance() == .dark
	drop_owned(mapper)
	drop_owned(displays)
	drop_owned(primary)
	drop_owned(capture)
	platform.attach_gpu()!
	window := platform.open_window(29, WindowParams{ object: fixture_object(state.get(), 'params', 1) })!
	data.active = window.handle
	assert (platform.active_window() or { 0 }) == 29
	platform.set_cursor_style(.arrow)
	assert count_calls(state.get(), .post_message) == 0
	data.cursor = 99
	platform.set_cursor_style(.ibeam)
	assert count_calls(state.get(), .post_message) == 1
	platform.hide_cursor_until_mouse_moves()
	platform.hide_cursor_until_mouse_moves()
	assert !platform.is_cursor_visible() && count_calls(state.get(), .set_cursor) == 1
	assert platform.should_auto_hide_scrollbars()
	identifier := 'dev.zed.Zed'
	name := 'Zed'
	data.failing = [.set_app_user_model_id]
	platform.set_app_identity(&identifier, &name)
	snap := platform.snapshot()
	identity := snap.app_identity or { panic('missing identity') }
	assert identity.identifier == identifier
	data.failing = []NativeOp{}
	platform.show_system_notification(SystemNotification{ object: fixture_object(state.get(), 'notification', 900) })
	assert last_call(state.get(), .show_notification).strings == [identifier, name]
	platform.on_system_notification_response(fixture_callback(state.get(), .system_notification_response))
	tag := 'tag'
	mut dismissal := platform.dismiss_system_notification(&tag)
	dismissed := take_ready(mut dismissal)!
	drop_owned(dismissed)
	dismissal.drop()
	menu := fixture_object(state.get(), 'menu', 910)
	platform.set_menus([Menu{ object: menu.clone() }])!
	menus := platform.get_menus() or { panic('get_menus always returns Some') }
	assert menus.len == 1 && menus[0].object.raw() == 910
	drop_owned(menus)
	platform.set_menus([]Menu{})!
	drop_owned(menu)
	platform.write_to_clipboard(ClipboardItem{ object: fixture_object(state.get(), 'clipboard-item', 920) })
	clipboard := platform.read_from_clipboard() or { panic('missing clipboard fixture') }
	drop_owned(clipboard)
	reason := 'integration work'
	mut idle := platform.prevent_idle_sleep(&reason)
	mut idle_result := take_ready(mut idle)!
	idle.drop()
	assert state.get().reason_checked == 0
	drop_owned(idle_result.activities.pop())
	drop_owned(idle_result)
	assert state.get().reason_checked == 2
	scheme := 'zed'
	mut unsupported := platform.register_url_scheme(&scheme)
	expect_task_error(mut unsupported, 'unimplemented')
	unsupported.drop()
	assert !platform.can_select_mixed_files_and_dirs()
	platform.activate(true)
	platform.hide()
	drop_owned(window)
	finish(&state, mut platform, mut environment)
}

fn test_constructor_failures_and_run_finishing_callback_lifetime() {
	println('CASE constructor_failures_and_run_finishing_callback_lifetime')
	for mode in 0 .. 4 {
		state := new_fixture()
		mut environment := fixture_environment(&state)
		mut data := unsafe { state.get() }
		if mode == 0 { data.create_skipped = true }
		if mode == 1 { data.create_missing_sender = true }
		if mode == 2 { data.create_error = true }
		if mode == 3 { data.failing = [.drop_target_helper_new] }
		expect_platform_error(&environment)
		release_fixture_owners(state.get())
		environment.drop()
		assert_released(state.get())
		assert count_calls(state.get(), .ole_uninitialize) == 0
	}
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), true)!
	platform.on_quit(fixture_callback(state.get(), .quit))
	mut data := unsafe { state.get() }
	data.messages = [Message{ hwnd: 3, kind: .other }]
	platform.run(fixture_callback(state.get(), .finish_launching))!
	assert state.get().events == [CallbackKind.finish_launching, .quit]
	assert state.get().callbacks[1].get().released == 1
	assert count_calls(state.get(), .translate_message) == 1 && count_calls(state.get(), .dispatch_message) == 1
	finish(&state, mut platform, mut environment)
}

fn expect_platform_error(environment &Environment) {
	result := new_platform(environment.clone(), false) or {
		assert err.msg().len > 0
		return
	}
	drop_owned(result)
	assert false, 'expected platform initialization failure'
}

fn test_registry_read_guards_span_native_calls_and_release_between_recovery_loops() {
	println('CASE registry_read_guards_span_native_calls_and_release_between_recovery_loops')
	state := new_fixture()
	mut environment := fixture_environment(&state)
	mut platform := new_platform(environment.clone(), false)!
	platform.attach_gpu()!
	window := platform.open_window(1, WindowParams{ object: fixture_object(state.get(), 'params', 3) })!
	mut data := unsafe { state.get() }
	data.registry << platform.owner.get().windows.downgrade()
	looked_up := platform.window_from_hwnd(window.handle) or { panic('tracked window missing') }
	drop_owned(looked_up)
	mut worker := data.workers.pop()
	provider := fixture_object(state.get(), 'provider', 4)
	assert worker.step(&provider)!
	platform.owner.get().invalidate.store(true)
	assert worker.step(&provider)!
	assert state.get().registry_read_checks >= 7
	assert state.get().recovery_unlocked_checks == 1
	worker.drop()
	drop_owned(provider)
	drop_owned(window)
	finish(&state, mut platform, mut environment)
}
