// SPDX-License-Identifier: Apache-2.0
module linuxplatform

import sync.arc

#include "@VMODROOT/modules/platform/linux/linuxplatform/test_counters.h"

fn C.lp_opened(int)
fn C.lp_close(int)
fn C.lp_open_count(int) int
fn C.lp_close_count(int) int
fn C.lp_called(int)
fn C.lp_call_count(int) int
fn C.lp_outstanding() int
fn C.lp_native_new(int) u64
fn C.lp_native_release(u64)
fn C.lp_native_call(u64)

fn release_native(id u64) { C.lp_native_release(id) }

fn lease(kind int) Resource { return new_resource(C.lp_native_new(kind), release_native) }

struct Trace implements IClone {
	op           Operation
	text         string
	strings      []string
	path         []u8
	subjects     []u64
	number       u64
	other_number u64
	flag         bool
	other_flag   bool
	third_flag   bool
	backend      Backend
	command      Command
	startup      StartupEnvironment
	environment  GraphicalEnvironment
}

struct Step implements Owned, Drop {
	op   Operation
	text string
mut:
	reply   Reply
	failure string
	used    bool
}

@[markused]
fn (mut step Step) drop() {
	step.reply.drop()
	unsafe {
		step.text.free()
		step.failure.free()
	}
}

struct Fixture {
mut:
	trace           []Trace
	steps           []Step
	detached        []Resource
	sources         []u64
	idles           []Resource
	has_windows     bool
	force_timeout   bool
	startup_tokens  []string
	startup_sockets []Resource
	detected        GraphicalEnvironment
	spawned         []JobKind
	installed       []SourceKind
}

fn fixture_release(id u64) {
	mut f := unsafe { &Fixture(voidptr(id)) }
	f.steps.clear()
	f.detached.clear()
	f.idles.clear()
	f.startup_sockets.clear()
	f.detected.drop()
	unsafe {
		f.trace.free()
		f.steps.free()
		f.detached.free()
		f.sources.free()
		f.idles.free()
		f.startup_tokens.free()
		f.startup_sockets.free()
		f.spawned.free()
		f.installed.free()
		free(f)
	}
	C.lp_close(1)
}

fn fixture_host() Host {
	C.lp_opened(1)
	f := &Fixture{}
	return Host{ resource: new_resource(unsafe { u64(voidptr(f)) }, fixture_release), invoke: fixture_invoke, spawn: fixture_spawn, install: fixture_install, idle: fixture_idle }
}

fn fixture(host &Host) &Fixture { return unsafe { &Fixture(voidptr(host.resource.get().id)) } }

fn record(mut f Fixture, call &Call) {
	mut ids := []u64{}
	for resource in &call.subjects { ids << resource.get().id }
	f.trace << Trace{ op: call.op, text: call.text.clone(), strings: call.strings.clone(), path: call.path.bytes.clone(), subjects: ids, number: call.number, other_number: call.other_number, flag: call.flag, other_flag: call.other_flag, third_flag: call.third_flag, backend: call.backend, command: Command{ program: call.command.program.clone(), arguments: call.command.arguments.clone(), environment: call.command.environment.clone(), activation_tokens: call.command.activation_tokens.clone(), graphical_environments: call.command.graphical_environments.clone(), process_group: call.command.process_group }, startup: StartupEnvironment{ activation_tokens: call.startup.activation_tokens.clone() }, environment: call.environment.clone() }
}

fn count(host &Host, op Operation) int {
	f := fixture(host)
	mut n := 0
	for t in &f.trace { if t.op == op { n++ } }
	return n
}

fn last_trace(host &Host, op Operation) Trace {
	f := fixture(host)
	mut i := f.trace.len
	for i > 0 {
		i--
		if f.trace[i].op == op { return f.trace[i].clone() }
	}
	panic('missing ${op}')
}

fn add_step(host &Host, op Operation, reply Reply) {
	mut f := fixture(host)
	f.steps << Step{ op: op, reply: reply }
}

fn add_error(host &Host, op Operation, failure string) {
	mut f := fixture(host)
	f.steps << Step{ op: op, failure: failure }
}

struct SourceOwner {
mut:
	source SourceRegistration
}

fn source_release(id u64) {
	mut source := unsafe { &SourceOwner(voidptr(id)) }
	source.source.drop()
	unsafe { free(source) }
	C.lp_close(3)
}

fn fixture_install(native &NativeResource, source SourceRegistration) !Resource {
	mut f := unsafe { &Fixture(voidptr(native.id)) }
	f.installed << source.kind
	C.lp_opened(3)
	owner := &SourceOwner{ source: source }
	id := unsafe { u64(voidptr(owner)) }
	f.sources << id
	return new_resource(id, source_release)
}

struct IdleOwner {
mut:
	job IdleJob
}

fn idle_release(id u64) {
	mut owner := unsafe { &IdleOwner(voidptr(id)) }
	owner.job.drop()
	unsafe { free(owner) }
	C.lp_close(5)
}

fn fixture_idle(native &NativeResource, job IdleJob) ! {
	mut f := unsafe { &Fixture(voidptr(native.id)) }
	C.lp_opened(5)
	owner := &IdleOwner{ job: job }
	f.idles << new_resource(unsafe { u64(voidptr(owner)) }, idle_release)
}

fn run_idles(host &Host) ! {
	mut f := fixture(host)
	for f.idles.len != 0 {
		mut jobs := f.idles.clone()
		f.idles.clear()
		for job in &jobs {
			owner := unsafe { &IdleOwner(voidptr(job.get().id)) }
			owner.job.run()!
		}
		jobs.clear()
		unsafe { jobs.free() }
	}
}

struct NativeTask {
mut:
	jobs    []Job
	replies []Reply
	failure string
	done    bool
}

fn task_release(id u64) {
	mut task := unsafe { &NativeTask(voidptr(id)) }
	task.jobs.clear()
	task.replies.clear()
	unsafe {
		task.jobs.free()
		task.replies.free()
		task.failure.free()
		free(task)
	}
	C.lp_close(2)
}

fn fixture_spawn(native &NativeResource, job Job) !Resource {
	mut f := unsafe { &Fixture(voidptr(native.id)) }
	f.spawned << job.kind
	C.lp_opened(2)
	task := &NativeTask{ jobs: [job] }
	return new_resource(unsafe { u64(voidptr(task)) }, task_release)
}

fn poll_native(task &Resource) !Reply {
	mut native := unsafe { &NativeTask(voidptr(task.get().id)) }
	if !native.done {
		result := native.jobs[0].run() or {
			native.failure = err.msg().clone()
			native.done = true
			native.jobs.clear()
			return error(native.failure.clone())
		}
		native.replies << result
		native.done = true
		native.jobs.clear()
	}
	if native.failure.len != 0 { return error(native.failure.clone()) }
	if native.replies.len == 0 { return error('fixture task already consumed') }
	result := native.replies[0].clone()
	native.replies.clear()
	return result
}

fn flush_detached(host &Host) ! {
	mut f := fixture(host)
	for f.detached.len != 0 {
		mut tasks := f.detached.clone()
		f.detached.clear()
		for task in &tasks {
			mut reply := poll_native(task)!
			reply.drop()
		}
		tasks.clear()
		unsafe { tasks.free() }
	}
}

struct ChannelData implements Owned, Drop {
mut:
	gate          Gate
	sender_open   bool = true
	receiver_open bool = true
	ready         bool
	reply         []Reply
}

@[markused]
fn (mut channel ChannelData) drop() {
	channel.reply.clear()
	unsafe { channel.reply.free() }
	channel.gate.drop()
}

struct ChannelEndpoint {
	sender bool
mut:
	state arc.Arc[ChannelData]
}

fn channel_release(id u64) {
	mut endpoint := unsafe { &ChannelEndpoint(voidptr(id)) }
	mut state := unsafe { endpoint.state.get() }
	state.gate.mutex.lock()
	if endpoint.sender {
		state.sender_open = false
	} else {
		state.receiver_open = false
		state.reply.clear()
	}
	state.gate.mutex.unlock()
	endpoint.state.drop()
	unsafe { free(endpoint) }
	C.lp_close(4)
}

fn channel_new() Reply {
	mut state := arc.new(ChannelData{ gate: new_gate() })
	defer { state.drop() }
	C.lp_opened(4)
	C.lp_opened(4)
	tx := &ChannelEndpoint{ sender: true, state: state.clone() }
	rx := &ChannelEndpoint{ state: state.clone() }
	return Reply{
		resources: [new_resource(unsafe { u64(voidptr(tx)) }, channel_release),
			new_resource(unsafe { u64(voidptr(rx)) }, channel_release)]
	}
}

fn channel_send(call &Call) Reply {
	endpoint := unsafe { &ChannelEndpoint(voidptr(call.subjects[0].get().id)) }
	mut state := unsafe { endpoint.state.get() }
	state.gate.mutex.lock()
	defer { state.gate.mutex.unlock() }
	if !state.receiver_open { return Reply{ status: .absent } }
	state.reply << Reply{ status: if call.flag { .success } else { .failed }, text: call.text.clone(), guards: call.guards.clone() }
	state.ready = true
	return Reply{}
}

fn channel_receive(call &Call, timeout bool) Reply {
	endpoint := unsafe { &ChannelEndpoint(voidptr(call.subjects[0].get().id)) }
	mut state := unsafe { endpoint.state.get() }
	state.gate.mutex.lock()
	defer { state.gate.mutex.unlock() }
	if timeout { return Reply{ status: .timed_out } }
	if !state.sender_open && !state.ready { return Reply{ status: .abandoned } }
	if !state.ready { return Reply{ status: .pending } }
	result := state.reply[0].clone()
	state.reply.clear()
	state.ready = false
	return result
}

fn fixture_invoke(native &NativeResource, call &Call) !Reply {
	mut f := unsafe { &Fixture(voidptr(native.id)) }
	record(mut f, call)
	for index in 0 .. f.steps.len {
		if f.steps[index].used || f.steps[index].op != call.op { continue }
		f.steps[index].used = true
		if f.steps[index].failure.len != 0 { return error(f.steps[index].failure.clone()) }
		result := f.steps[index].reply.clone()
		f.steps[index].reply.drop()
		f.steps[index].reply = Reply{}
		return result
	}
	return match call.op {
		.task_poll { poll_native(&call.subjects[0])! }
		.task_detach {
			f.detached << call.subjects[0].clone()
			Reply{}
		}
		.one_shot_new { channel_new() }
		.one_shot_send { channel_send(call) }
		.one_shot_wait_guard_or_timer, .one_shot_wait_transition {
			channel_receive(call, f.force_timeout)
		}
		.take_activation_token { Reply{ strings: f.startup_tokens.clone() } }
		.take_wayland_socket { take_fixture_sockets(mut f) }
		.detect_environment { Reply{ environments: [f.detected.clone()] } }
		.priority_queue_new, .power_channel_new { Reply{ resources: [lease(10), lease(10)] } }
		.has_windows { Reply{ flag: f.has_windows, resources: [lease(11)] } }
		.compositor_name { Reply{ text: 'fixture-compositor', resources: [lease(11)] } }
		.graphical_environment {
			Reply{ environments: [f.detected.clone()], resources: [lease(11)] }
		}
		.current_exe { Reply{ paths: [os_text('/usr/bin/zed')] } }
		.process_id { Reply{ number: 4321 } }
		.process_wait, .is_cursor_visible, .is_screen_capture_supported {
			Reply{ flag: true, resources: [lease(11)] }
		}
		.loop_run {
			if call.loops.len != 0 { call.loops[0].run() }
			Reply{ resources: [lease(11)] }
		}
		.environment_os, .environment_utf8, .dbus_next_sleep, .power_monitor_next {
			Reply{ status: .absent }
		}
		.uri_to_file_path {
			if call.text.starts_with('file:///') {
				Reply{ paths: [os_text(call.text[7..])] }
			} else {
				return error('invalid file URI')
			}
		}
		.parse_uri {
			if !call.text.contains(':') { return error('invalid URI') }
			Reply{ text: call.text.clone() }
		}
		.open_commands {
			Reply{
				commands: [Command{ program: os_text('first-opener') },
					Command{ program: os_text('second-opener') }]
			}
		}
		.path_is_dir { Reply{ flag: false } }
		.fd_poll { Reply{ number: 1 } }
		.fd_read { Reply{} }
		.read_text { return error('missing fixture file') }
		.item_label { Reply{ text: keyring_label } }
		.item_attributes {
			Reply{
				attributes: {
					'username': 'fixture-user'
				}
			}
		}
		.item_secret { Reply{ bytes: [u8(1), 2, 0, 255] } }
		.keyring_search { Reply{ resources: [lease(10)] } }
		.portal_response, .inhibit_response, .inhibit_close, .keyring_unlock, .keyring_create,
		.item_unlock, .item_delete, .loop_wakeup, .loop_stop, .wait_clipboard_handovers,
		.notification_show, .notification_dismiss, .notification_on_response, .write_primary,
		.write_clipboard, .set_cursor_style, .hide_cursor_until_mouse_moves, .profile_start,
		.profile_finish, .runnable_run, .power_send, .fd_nonblocking, .process_status, .open_uri,
		.reveal_path, .log {
			Reply{ resources: [lease(11)] }
		}
		else { Reply{ resources: [lease(10)] } }
	}
}

fn finish_host(mut host Host) {
	host.drop()
	assert C.lp_outstanding() == 0
}

fn drop_task_result(mut task Task) ! {
	mut reply := task.poll()!
	reply.drop()
	task.drop()
}

fn counter_callback(native &NativeResource, _ &LinuxCommon, _ &CallbackEvent) bool {
	C.lp_native_call(native.id)
	return false
}

fn replace_power_callback(native &NativeResource, common &LinuxCommon, _ &CallbackEvent) bool {
	C.lp_native_call(native.id)
	common.set_callback(.power_mode_change, Callback{ resource: lease(51), invoke: counter_callback })
	return false
}

fn replace_keyboard_callback(native &NativeResource, common &LinuxCommon, _ &CallbackEvent) bool {
	C.lp_native_call(native.id)
	common.set_callback(.keyboard_layout_change, Callback{ resource: lease(53), invoke: counter_callback })
	return true
}

fn platform_fixture(host &Host) LinuxPlatform {
	return new_platform(host.clone(), Features{ wayland: true, x11: true }, WindowingModes{ headless: true, wayland: true, x11: true }) or { panic(err) }
}

fn wayland_environment(token string) GraphicalEnvironment {
	return GraphicalEnvironment{
		values:            {
			'WAYLAND_DISPLAY': os_text('wayland-test')
		}
		activation_tokens: if token.len == 0 { []string{} } else { [token] }
	}
}

fn test_common_defaults_and_reentrant_power_callback_restoration() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut common := platform.common_clone()
	assert platform.power_mode() == .unknown && platform.thermal_state() == .nominal && platform.window_appearance() == .light
	assert platform.text_scale_factor() == 1 && !platform.should_auto_hide_scrollbars()
	assert platform.button_layout() == linux_default_button_layout() && !platform.can_select_mixed_files_and_dirs()
	before := C.lp_call_count(50)
	after := C.lp_call_count(51)
	common.set_callback(.power_mode_change, Callback{ resource: lease(50), invoke: replace_power_callback })
	common.handle_system_power_event(SystemPowerEvent{ kind: .mode_changed, mode: .unknown })
	assert C.lp_call_count(50) == before
	common.handle_system_power_event(SystemPowerEvent{ kind: .mode_changed, mode: .low_power })
	assert C.lp_call_count(50) == before + 1
	common.handle_system_power_event(SystemPowerEvent{ kind: .mode_changed, mode: .low_power })
	assert C.lp_call_count(51) == after
	common.handle_system_power_event(SystemPowerEvent{ kind: .mode_changed, mode: .balanced })
	assert C.lp_call_count(51) == after + 1 && platform.power_mode() == .balanced
	common.drop()
	platform.drop()
	finish_host(mut host)
}

fn test_initial_connection_consumes_startup_and_prefers_environment_token() {
	mut host := fixture_host()
	mut f := fixture(&host)
	f.startup_tokens << 'startup-token'
	f.startup_sockets << lease(60)
	mut platform := platform_fixture(&host)
	assert f.trace[0].op == .take_activation_token && f.trace[1].op == .take_wayland_socket && f.trace[2].op == .event_loop_new
	platform.set_initial_windowing(WindowingRequest{ environment: wayland_environment('explicit-token') })
	platform.connect_initially() or { panic(err) }
	connected := last_trace(&host, .connect_wayland)
	assert connected.startup.activation_tokens == ['explicit-token']
	assert C.lp_open_count(60) == C.lp_close_count(60)
	assert platform.compositor_name() or { panic(err) } == 'fixture-compositor'
	platform.drop()
	finish_host(mut host)
}

fn test_headless_start_closes_inherited_socket_without_connection() {
	mut host := fixture_host()
	mut f := fixture(&host)
	f.startup_sockets << lease(61)
	mut platform := platform_fixture(&host)
	platform.set_initial_windowing(WindowingRequest{ headless: true })
	platform.connect_initially() or { panic(err) }
	assert count(&host, .connect_wayland) == 0 && C.lp_open_count(61) == C.lp_close_count(61)
	mut task := platform.request_mode(WindowingRequest{ headless: true })
	if value := task.poll() {
		mut result := value
		result.drop()
		assert false
	} else {
		assert err.msg() == 'already headless'
	}
	task.drop()
	platform.drop()
	finish_host(mut host)
}

fn test_mode_transition_pending_window_race_and_fresh_startup() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut first := platform.request_windowing(WindowingRequest{ environment: wayland_environment('transition') })
	assert count(&host, .loop_wakeup) == 1 && count(&host, .has_windows) == 0
	mut duplicate := platform.request_windowing(WindowingRequest{ headless: true })
	if value := duplicate.poll() {
		mut result := value
		result.drop()
		assert false
	} else {
		assert err.msg() == 'a display mode transition is already in progress'
	}
	duplicate.drop()
	mut f := fixture(&host)
	f.has_windows = true
	platform.apply_pending_mode()
	if value := first.poll() {
		mut result := value
		result.drop()
		assert false
	} else {
		assert err.msg() == 'a window was opened while switching display modes'
	}
	first.drop()
	f.has_windows = false
	mut second := platform.request_mode(WindowingRequest{ environment: wayland_environment('fresh') })
	platform.apply_pending_mode()
	drop_task_result(mut second) or { panic(err) }
	assert last_trace(&host, .connect_wayland).startup.activation_tokens == ['fresh']
	mut windowed := platform.request_mode(WindowingRequest{ environment: wayland_environment('') })
	if value := windowed.poll() {
		mut result := value
		result.drop()
		assert false
	} else {
		assert err.msg().starts_with('already windowed (fixture-compositor)')
	}
	windowed.drop()
	mut back := platform.request_mode(WindowingRequest{ headless: true })
	platform.apply_pending_mode()
	drop_task_result(mut back) or { panic(err) }
	platform.drop()
	finish_host(mut host)
}

fn test_connection_notifications_allow_replacement_and_drop_old_before_callbacks() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	before := C.lp_call_count(52)
	after := C.lp_call_count(53)
	displays := C.lp_call_count(54)
	platform.on_keyboard_layout_change(Callback{ resource: lease(52), invoke: replace_keyboard_callback })
	platform.on_displays_changed(Callback{ resource: lease(54), invoke: counter_callback })
	platform.replace_connection(Connection{ backend: .x11, resource: lease(62) })
	assert C.lp_call_count(52) == before + 1 && C.lp_call_count(54) == displays + 1
	platform.replace_connection(Connection{})
	assert C.lp_call_count(53) == after + 1 && C.lp_open_count(62) == C.lp_close_count(62)
	platform.drop()
	finish_host(mut host)
}

fn test_foreground_sources_defer_runnables_and_hold_real_common_owners() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut common := platform.common_clone()
	assert fixture(&host).installed == [SourceKind.foreground, .power]
	common.set_after_runnable([Callback{ resource: lease(55), invoke: counter_callback }])
	source := unsafe { &SourceOwner(voidptr(fixture(&host).sources[0])) }
	source.source.runnable_message(lease(63)) or { panic(err) }
	assert count(&host, .runnable_run) == 0
	platform.drop()
	run_idles(&host) or { panic(err) }
	assert count(&host, .profile_start) == 1 && count(&host, .runnable_run) == 1 && count(&host, .profile_finish) == 1
	assert C.lp_call_count(55) > 0 && C.lp_open_count(63) == C.lp_close_count(63)
	common.drop()
	finish_host(mut host)
}

fn test_power_listener_starts_once_and_delivers_sleep_wake_mode() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	platform.on_system_sleep(Callback{ resource: lease(56), invoke: counter_callback }) or { panic(err) }
	platform.on_system_wake(Callback{ resource: lease(57), invoke: counter_callback }) or { panic(err) }
	assert fixture(&host).spawned == [JobKind.power_events]
	add_step(&host, .dbus_next_sleep, Reply{ flag: true })
	add_step(&host, .dbus_next_sleep, Reply{ flag: false })
	flush_detached(&host) or { panic(err) }
	assert count(&host, .dbus_login_proxy) == 1 && count(&host, .power_send) == 2
	assert last_trace(&host, .dbus_login_proxy).strings == ['org.freedesktop.login1',
		'/org/freedesktop/login1', 'org.freedesktop.login1.Manager']
	platform.on_power_mode_change(Callback{ resource: lease(58), invoke: counter_callback }) or { panic(err) }
	platform.on_power_mode_change(Callback{ resource: lease(59), invoke: counter_callback }) or { panic(err) }
	assert fixture(&host).spawned == [JobKind.power_events, .monitor_power]
	platform.drop()
	finish_host(mut host)
}

fn test_run_launch_quit_and_platform_weak_expiration() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut weak := platform.downgrade()
	mut upgraded := weak.upgrade() or { panic('live weak owner failed') }
	assert platform.strong_count() == 2
	upgraded.drop()
	assert platform.strong_count() == 1
	platform.set_initial_windowing(WindowingRequest{ headless: true })
	platform.on_quit(Callback{ resource: lease(65), invoke: counter_callback })
	before := C.lp_call_count(64)
	quit := C.lp_call_count(65)
	platform.run(Callback{ resource: lease(64), invoke: counter_callback }) or { panic(err) }
	assert C.lp_call_count(64) == before + 1 && C.lp_call_count(65) == quit + 1 && count(&host, .loop_run) == 1
	assert count(&host, .wait_clipboard_handovers) == 1
	platform.drop()
	if owned := weak.upgrade() {
		mut unexpected := owned
		unexpected.drop()
		assert false
	}
	weak.drop()
	assert count(&host, .wait_clipboard_handovers) == 2
	finish_host(mut host)
}

fn take_fixture_sockets(mut f Fixture) Reply {
	values := f.startup_sockets.clone()
	f.startup_sockets.clear()
	return Reply{ resources: values }
}

fn test_open_file_dialog_filters_invalid_uris_and_preserves_empty_success() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	add_step(&host, .portal_response, Reply{
		strings: ['https://example.test/a', 'file:///tmp/one', 'malformed', 'file:///tmp/two']
	})
	mut task := platform.prompt_for_paths(PathPromptOptions{ directories: true, multiple: true, prompts: ['Choose'] }) or { panic(err) }
	assert count(&host, .window_identifier) == 0 && count(&host, .portal_choose_open_file) == 0
	mut result := task.poll() or { panic(err) }
	assert result.status == .success && result.paths.len == 2 && result.paths[0].bytes == '/tmp/one'.bytes()
	request := last_trace(&host, .portal_choose_open_file)
	assert count(&host, .await_window_identifier) == 0 && request.subjects.len == 0
	assert request.flag && request.other_flag && request.third_flag && request.text == 'Open Folder' && request.strings == ['Choose']
	result.drop()
	task.drop()
	add_step(&host, .portal_response, Reply{ strings: ['invalid'] })
	mut empty := platform.prompt_for_paths(PathPromptOptions{}) or { panic(err) }
	mut response := empty.poll() or { panic(err) }
	assert response.status == .success && response.paths.len == 0
	response.drop()
	empty.drop()
	platform.drop()
	finish_host(mut host)
}

fn test_save_dialog_uses_first_uri_and_maps_response_errors_and_missing_portal() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut directory := os_text('/tmp')
	add_step(&host, .portal_response, Reply{ strings: ['https://invalid/first', 'file:///tmp/second'] })
	mut task := platform.prompt_for_new_path(&directory, &['suggested.txt']) or { panic(err) }
	mut result := task.poll() or { panic(err) }
	assert result.status == .absent
	result.drop()
	task.drop()
	request := last_trace(&host, .portal_save_file)
	assert request.text == 'Save File' && request.path == '/tmp'.bytes() && request.strings == ['suggested.txt'] && request.flag
	add_step(&host, .portal_response, Reply{ status: .response_error })
	mut cancelled := platform.prompt_for_paths(PathPromptOptions{}) or { panic(err) }
	mut cancel_result := cancelled.poll() or { panic(err) }
	assert cancel_result.status == .absent
	cancel_result.drop()
	cancelled.drop()
	add_step(&host, .portal_choose_open_file, Reply{ status: .portal_not_found })
	mut missing := platform.prompt_for_paths(PathPromptOptions{}) or { panic(err) }
	if owned := missing.poll() {
		mut unexpected := owned
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == file_picker_portal_missing
	}
	missing.drop()
	directory.drop()
	platform.drop()
	finish_host(mut host)
}

fn test_no_graphical_features_return_ready_dialog_results_and_idle_error() {
	mut host := fixture_host()
	mut platform := new_platform(host.clone(), Features{}, WindowingModes{ headless: true }) or { panic(err) }
	mut task := platform.prompt_for_paths(PathPromptOptions{}) or { panic(err) }
	mut result := task.poll() or { panic(err) }
	assert result.status == .absent
	result.drop()
	task.drop()
	assert count(&host, .window_identifier) == 0 && last_trace(&host, .text_system_new).text == ''
	mut idle := fixture_prevent_idle(&platform, 'job')
	if value := idle.poll() {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'Idle sleep prevention for "job" requires a Linux windowing backend'
	}
	idle.drop()
	platform.drop()
	finish_host(mut host)
}

fn test_credentials_write_owns_password_and_reads_matching_label_only() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut write := fixture_write_credentials(&platform, 'service', 'alice', &[u8(0), 255, 1]) or { panic(err) }
	drop_task_result(mut write) or { panic(err) }
	request := last_trace(&host, .keyring_create)
	assert request.text == keyring_label && request.flag && request.strings == ['url', 'service',
		'username', 'alice']
	add_step(&host, .keyring_search, Reply{ resources: [lease(70), lease(70), lease(70)] })
	add_error(&host, .item_label, 'label unavailable')
	add_step(&host, .item_label, Reply{ text: 'unrelated' })
	add_step(&host, .item_label, Reply{ text: keyring_label })
	mut read := fixture_read_credentials(&platform, 'service') or { panic(err) }
	mut result := read.poll() or { panic(err) }
	assert result.text == 'fixture-user' && result.bytes == [u8(1), 2, 0, 255] && count(&host, .item_label) == 3 && count(&host, .item_unlock) == 1
	result.drop()
	read.drop()
	assert C.lp_open_count(70) == C.lp_close_count(70)
	platform.drop()
	finish_host(mut host)
}

fn test_credentials_missing_username_errors_and_delete_stops_at_first_match() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	add_step(&host, .item_attributes, Reply{})
	mut read := fixture_read_credentials(&platform, 'service') or { panic(err) }
	if value := read.poll() {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'Cannot find username in stored credentials'
	}
	read.drop()
	assert count(&host, .item_secret) == 0
	add_step(&host, .keyring_search, Reply{ resources: [lease(71), lease(71), lease(71)] })
	add_step(&host, .item_label, Reply{ text: 'other' })
	add_step(&host, .item_label, Reply{ text: keyring_label })
	mut remove := fixture_delete_credentials(&platform, 'service') or { panic(err) }
	drop_task_result(mut remove) or { panic(err) }
	assert count(&host, .item_delete) == 1 && count(&host, .item_label) == 3 && C.lp_open_count(71) == C.lp_close_count(71)
	platform.drop()
	finish_host(mut host)
}

fn test_idle_guard_outlives_task_and_closes_request_after_last_owner() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut task := fixture_prevent_idle(&platform, 'build')
	assert fixture(&host).spawned == [JobKind.inhibit, .await_inhibit]
	flush_detached(&host) or { panic(err) }
	mut result := task.poll() or { panic(err) }
	assert result.guards.len == 1
	mut guard := result.guards[0].clone()
	result.drop()
	task.drop()
	platform.drop()
	assert count(&host, .inhibit_request) == 1 && count(&host, .inhibit_response) == 1 && count(&host, .inhibit_close) == 0
	assert last_trace(&host, .one_shot_wait_guard_or_timer).number == 10
	guard.drop()
	assert count(&host, .inhibit_close) == 0
	flush_detached(&host) or { panic(err) }
	assert count(&host, .inhibit_close) == 1
	finish_host(mut host)
}

fn test_idle_timeout_releases_late_guard_and_abandoned_acquisition_errors() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut f := fixture(&host)
	f.force_timeout = true
	mut task := fixture_prevent_idle(&platform, 'late')
	if value := task.poll() {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'Idle sleep prevention acquisition timed out after 10 seconds'
	}
	task.drop()
	f.force_timeout = false
	flush_detached(&host) or { panic(err) }
	assert count(&host, .inhibit_request) == 1 && count(&host, .inhibit_close) == 1
	mut channel := channel_new()
	mut receiver := channel.resource_clone(1) or { panic(err) }
	channel.drop()
	if value := await_idle_sleep_prevention(&receiver, &host) {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'Idle sleep prevention request was abandoned'
	}
	receiver.drop()
	platform.drop()
	finish_host(mut host)
}

fn test_idle_acquisition_failure_propagates_with_source_context() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	add_error(&host, .inhibit_proxy, 'portal missing')
	mut task := fixture_prevent_idle(&platform, 'build')
	flush_detached(&host) or { panic(err) }
	if value := task.poll() {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'Idle sleep prevention portal is unavailable: portal missing'
	}
	task.drop()
	assert count(&host, .inhibit_request) == 0
	platform.drop()
	finish_host(mut host)
}

fn test_pipe_reader_retries_interrupts_would_block_and_rearms_full_timeout() {
	mut host := fixture_host()
	add_step(&host, .fd_poll, Reply{ status: .interrupted })
	add_step(&host, .fd_read, Reply{ status: .would_block })
	add_step(&host, .fd_read, Reply{ status: .interrupted })
	add_step(&host, .fd_read, Reply{ bytes: []u8{len: 8192, init: `x`} })
	add_step(&host, .fd_read, Reply{ bytes: []u8{len: 1808, init: `y`} })
	bytes := read_fd_with_timeout(lease(72), Duration{ nanos: 400000000 }, &host) or { panic(err) }
	assert bytes.len == 10000 && bytes[0] == `x` && bytes[8191] == `x` && bytes[8192] == `y`
	assert count(&host, .fd_poll) == 6 && count(&host, .fd_read) == 5 && last_trace(&host, .fd_poll).other_number == 400000000 && last_trace(&host, .fd_read).number == 8192
	assert C.lp_open_count(72) == C.lp_close_count(72)
	finish_host(mut host)
}

fn test_pipe_timeout_and_read_error_close_consumed_descriptor() {
	mut host := fixture_host()
	add_step(&host, .fd_poll, Reply{ number: 0 })
	if _ := read_fd_with_timeout(lease(73), Duration{ nanos: 50000000 }, &host) {
		assert false
	} else {
		assert err.msg() == 'timed out waiting for data on pipe after 50ms'
	}
	add_error(&host, .fd_read, 'read failed')
	if _ := read_fd_with_timeout(lease(73), Duration{ seconds: 4 }, &host) {
		assert false
	} else {
		assert err.msg() == 'read failed'
	}
	assert C.lp_open_count(73) == C.lp_close_count(73)
	assert Duration{}.debug_string() == '0ns' && Duration{ nanos: 1500 }.debug_string() == '1.5µs' && Duration{ seconds: 1, nanos: 234000000 }.debug_string() == '1.234s'
	finish_host(mut host)
}

fn check_key(input XkbKey, modifiers Modifiers, code u32, key string, shift bool, character string, has_character bool) {
	mut source := input
	defer { source.drop() }
	mut stroke := keystroke_from_key(&source, modifiers, code)
	defer { stroke.drop() }
	assert stroke.key == key && stroke.modifiers.shift == shift
	if expected := stroke.key_char_clone() {
		assert has_character && expected == character
	} else {
		assert !has_character
	}
}

fn test_keyboard_named_ascii_control_keypad_and_non_latin_fallback() {
	check_key(XkbKey{ symbol: 'Return', name: 'Return', utf8: '\r', utf32: 13 }, Modifiers{ shift: true }, 36, 'enter', true, '', false)
	check_key(XkbKey{ symbol: 'greater', name: 'greater', utf8: '>', utf32: 62 }, Modifiers{ shift: true }, 60, '>', false, '>', true)
	check_key(XkbKey{ symbol: 'A', name: 'A', utf8: 'A', utf32: 65 }, Modifiers{ shift: true }, 38, 'a', true, 'A', true)
	check_key(XkbKey{ symbol: 'a', name: 'a', utf8: '\x01', utf32: 1 }, Modifiers{ control: true }, 38, 'a', false, '', false)
	check_key(XkbKey{ symbol: '0', name: '0', utf8: '\0', utf32: 0 }, Modifiers{ control: true, shift: true }, 19, '0', false, '', false)
	check_key(XkbKey{ symbol: 'KP_Divide', name: 'KP_Divide', utf8: '/', utf32: 47, keypad: true }, Modifiers{}, 106, 'divide', false, '/', true)
	check_key(XkbKey{ symbol: 'Cyrillic_shorti', name: 'Cyrillic_shorti', utf8: 'й', utf32: 1081 }, Modifiers{ shift: true }, 24, 'q', true, 'й', true)
	check_key(XkbKey{ symbol: 'unknown', name: 'XF86Something', utf8: '', utf32: 0 }, Modifiers{}, 255, 'xf86something', false, '', false)
	assert guess_ascii(59, true) or { rune(0) } == `>` && guess_ascii(60, true) or { rune(0) } == `<`
	assert guess_ascii(9, false) == none
}

fn test_dead_keys_preserve_source_combining_sequences() {
	values := {
		'dead_grave':         '`'
		'dead_acute':         '´'
		'dead_belowdot':      '̣̣'
		'dead_stroke':        '̶̶'
		'dead_abovecomma':    '̓̓'
		'dead_small_schwa':   'ə'
		'dead_capital_schwa': 'Ə'
	}
	for symbol, value in values {
		assert keystroke_underlying_dead_key(&symbol) or { panic('missing') } == value
	}
	for symbol in ['dead_currency', 'dead_A', 'dead_longsolidusoverlay', 'dead_greek', 'a'] {
		assert keystroke_underlying_dead_key(&symbol) == none
	}
}

fn test_xkb_context_compose_locale_fallback_and_effective_modifiers() {
	mut host := fixture_host()
	mut context := new_xkb_context(&host) or { panic(err) }
	assert last_trace(&host, .xkb_context).flag
	if value := validate_xkb_context(Resource{}) {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'libxkbcommon failed to create an XKB context'
	}
	add_step(&host, .environment_os, Reply{ paths: [OsString{ bytes: [u8(0xff), `x`] }] })
	add_error(&host, .xkb_compose_table, 'bad locale')
	mut states := get_xkb_compose_state(&context, &host) or { panic(err) }
	assert states.len == 1 && count(&host, .xkb_compose_table) == 2 && last_trace(&host, .xkb_compose_table).path == [u8(`C`)]
	states.clear()
	unsafe { states.free() }
	add_step(&host, .xkb_modifier, Reply{ flag: true })
	add_step(&host, .xkb_modifier, Reply{ flag: false })
	add_step(&host, .xkb_modifier, Reply{ flag: true })
	add_step(&host, .xkb_modifier, Reply{ flag: true })
	add_step(&host, .xkb_modifier, Reply{ flag: true })
	mods := modifiers_from_xkb(&context, &host) or { panic(err) }
	caps := capslock_from_xkb(&context, &host) or { panic(err) }
	assert mods.shift && mods.control && mods.platform && !mods.alt && !mods.function && caps.on
	assert last_trace(&host, .xkb_modifier).text == 'Lock' && last_trace(&host, .xkb_modifier).flag
	context.drop()
	finish_host(mut host)
}

fn test_cursor_names_warning_and_click_threshold_are_exact() {
	assert is_within_click_distance(Point{}, Point{5, 5}) && is_within_click_distance(Point{}, Point{-4.9, 5}) && !is_within_click_distance(Point{}, Point{5, 5.1})
	assert cursor_style_to_icon_names(.resize_up_down) == ['sb_v_double_arrow', 'ns-resize']
	assert cursor_style_to_icon_names(.resize_up_left_down_right) == ['size_fdiag', 'bd_double_arrow',
		'nwse-resize']
	assert cursor_style_to_icon_names(.closed_hand) == ['closedhand', 'grabbing', 'hand2']
	assert cursor_style_to_icon_names(.arrow) == ['left_ptr'] && cursor_style_to_icon_names(.ibeam_cursor_for_vertical_layout) == ['vertical-text']
	mut host := fixture_host()
	add_step(&host, .environment_utf8, Reply{ text: '/bad/path' })
	log_cursor_icon_warning(&host, 'missing icon')
	assert last_trace(&host, .log).text == "missing icon\ncursor icon loading may be failing if XCURSOR_PATH environment variable is invalid. XCURSOR_PATH overrides the default icon search. Its current value is '/bad/path'"
	log_cursor_icon_warning(&host, 'plain')
	assert last_trace(&host, .log).text == 'plain'
	finish_host(mut host)
}

fn test_sysfs_device_number_unicode_trim_and_checked_hex() {
	mut host := fixture_host()
	major := u64(0x123456)
	minor := u64(0xabcdef)
	dev := (minor & 0xff) | ((major & 0xfff) << 8) | ((minor & ~u64(0xff)) << 12) | ((major & ~u64(0xfff)) << 32)
	assert dev_major(dev) == u32(major) && dev_minor(dev) == u32(minor)
	add_step(&host, .read_text, Reply{ text: '\u00a0 0x10de\n' })
	add_step(&host, .read_text, Reply{ text: '0x2684' })
	hint := compositor_gpu_hint_from_dev_t(dev, &host) or { panic('missing hint') }
	assert hint.vendor_id == 0x10de && hint.device_id == 0x2684
	assert last_trace(&host, .read_text).text == '/sys/dev/char/1193046:11259375/device/device'
	path := 'fixture'
	for text in ['0X10', '100000000', '-1', '0x', ''] {
		add_step(&host, .read_text, Reply{ text: text })
		assert read_sysfs_hex_id(&path, &host) == none
	}
	add_step(&host, .read_text, Reply{ text: '+Ff' })
	assert read_sysfs_hex_id(&path, &host) or { 0 } == 255
	finish_host(mut host)
}

fn test_restart_keeps_dynamic_values_as_positional_arguments() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	path := "/tmp/weird'\$(touch nope);binary"
	argument := '--title=hello;world'
	platform.restart([os_string(&path)], [os_string(&argument)])
	request := last_trace(&host, .process_spawn)
	assert request.command.program.bytes == '/usr/bin/env'.bytes() && request.command.process_group or { -1 } == 0
	assert request.command.arguments.len == 6 && request.command.arguments[0].bytes == 'bash'.bytes() && request.command.arguments[1].bytes == '-c'.bytes()
	assert request.command.arguments[3].bytes == '4321'.bytes() && request.command.arguments[4].bytes == path.bytes() && request.command.arguments[5].bytes == argument.bytes()
	assert request.command.arguments[2].bytes.bytestr().contains('"\$app_path" "\$@"') && !request.command.arguments[2].bytes.bytestr().contains(path)
	assert count(&host, .loop_stop) == 1
	add_error(&host, .process_spawn, 'spawn failed')
	platform.restart([], [])
	assert count(&host, .loop_stop) == 1 && last_trace(&host, .log).text.contains('failed to spawn restart script')
	platform.drop()
	finish_host(mut host)
}

fn test_open_uri_command_fallback_and_cancelled_portal() {
	mut host := fixture_host()
	add_error(&host, .process_spawn, 'first failed')
	add_step(&host, .process_wait, Reply{ flag: false, text: 'exit 3' })
	add_step(&host, .portal_response, Reply{ status: .cancelled })
	uri := 'https://example.test/path'
	open_uri_internal(&host, lease(74), &uri, ['activate'], wayland_environment('environment-token')) or { panic(err) }
	assert count(&host, .process_spawn) == 0
	flush_detached(&host) or { panic(err) }
	assert count(&host, .process_spawn) == 2 && count(&host, .portal_open_file) == 1 && count(&host, .portal_response) == 1
	command := last_trace(&host, .process_spawn).command
	assert command.activation_tokens == ['activate'] && command.graphical_environments.len == 1 && 'WAYLAND_DISPLAY' in command.graphical_environments[0].values
	assert count(&host, .log) == 2
	finish_host(mut host)
}

fn test_reveal_path_falls_back_to_lexical_parent_without_portal_response() {
	mut host := fixture_host()
	add_error(&host, .portal_open_directory, 'portal absent')
	path := 'relative//dir/./file'
	reveal_path_internal(&host, lease(75), os_string(&path), [], GraphicalEnvironment{}) or { panic(err) }
	flush_detached(&host) or { panic(err) }
	assert last_trace(&host, .open_commands).path == 'relative//dir'.bytes() && count(&host, .portal_response) == 0
	before := count(&host, .open_commands)
	reveal_path_internal(&host, lease(75), os_text('/tmp/path'), [], GraphicalEnvironment{}) or { panic(err) }
	flush_detached(&host) or { panic(err) }
	assert count(&host, .open_commands) == before && count(&host, .portal_response) == 0
	finish_host(mut host)
}

fn test_menus_native_delegates_notification_and_void_reply_release() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	mut keymap := lease(76)
	platform.set_menus([Menu{ title: 'File', items: [MenuItem{ label: 'Open', action: lease(77) }] }], &keymap)
	mut menus := platform.get_menus()
	assert menus.len == 1 && menus[0].items[0].label == 'Open'
	menus.clear()
	unsafe { menus.free() }
	identifier := 'ignored'
	name := 'Zed Test'
	platform.set_app_identity(&identifier, &name)
	platform.show_system_notification(Notification{ native: lease(78), tag: 'tag', title: 'Title', body: 'Body' }) or { panic(err) }
	assert last_trace(&host, .notification_show).strings == ['Zed Test']
	tag := 'tag'
	mut dismissed := platform.dismiss_system_notification(&tag) or { panic(err) }
	drop_task_result(mut dismissed) or { panic(err) }
	platform.write_to_clipboard(ClipboardItem{ native: lease(79), text: 'clipboard' }) or { panic(err) }
	platform.set_cursor_style(.drag_copy) or { panic(err) }
	platform.hide_cursor_until_mouse_moves() or { panic(err) }
	assert platform.is_cursor_visible() or { panic(err) }
	assert C.lp_open_count(11) == C.lp_close_count(11)
	platform.on_thermal_state_change(Callback{ resource: lease(80), invoke: counter_callback })
	assert C.lp_open_count(80) == C.lp_close_count(80)
	platform.drop()
	keymap.drop()
	assert C.lp_open_count(77) == C.lp_close_count(77) && C.lp_open_count(78) == C.lp_close_count(78) && C.lp_open_count(79) == C.lp_close_count(79)
	finish_host(mut host)
}

fn test_unavailable_services_report_explicit_errors() {
	mut host := Host{}
	if value := new_platform(host.clone(), Features{}, WindowingModes{ headless: true }) {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg().contains('event_loop_new is unavailable')
	}
	if value := host.spawn_job(Job{ host: host.clone(), kind: .read_credentials }) {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg().contains('task executor is unavailable')
	}
	host.drop()
}

fn fixture_prevent_idle(platform &LinuxPlatform, reason string) Task {
	return platform.prevent_idle_sleep(&reason)
}

fn fixture_write_credentials(platform &LinuxPlatform, url string, username string, password &[]u8) !Task {
	return platform.write_credentials(&url, &username, password)
}

fn fixture_read_credentials(platform &LinuxPlatform, url string) !Task {
	return platform.read_credentials(&url)
}

fn fixture_delete_credentials(platform &LinuxPlatform, url string) !Task {
	return platform.delete_credentials(&url)
}

fn test_constructor_failure_releases_already_created_native_owners() {
	mut host := fixture_host()
	add_error(&host, .foreground_executor_new, 'executor creation failed')
	if value := new_platform(host.clone(), Features{ wayland: true }, WindowingModes{ headless: true }) {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'executor creation failed'
	}
	finish_host(mut host)
}

fn test_failed_connection_preserves_headless_and_invalid_uri_drops_capture() {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	add_error(&host, .connect_wayland, 'unreachable compositor')
	mut failed := platform.request_mode(WindowingRequest{ environment: wayland_environment('') })
	platform.apply_pending_mode()
	if value := failed.poll() {
		mut unexpected := value
		unexpected.drop()
		assert false
	} else {
		assert err.msg() == 'unreachable compositor'
	}
	failed.drop()
	mut retry := platform.request_mode(WindowingRequest{ environment: wayland_environment('') })
	platform.apply_pending_mode()
	drop_task_result(mut retry) or { panic(err) }
	assert count(&host, .connect_wayland) == 2
	invalid := 'not a URI'
	open_uri_internal(&host, lease(81), &invalid, [], GraphicalEnvironment{}) or { panic(err) }
	assert C.lp_open_count(81) == C.lp_close_count(81)
	platform.drop()
	finish_host(mut host)
}

fn test_display_selection_checks_features_modes_and_nonempty_os_strings() {
	modes := WindowingModes{ wayland: true, x11: true }
	features := Features{ wayland: true, x11: true }
	mut both := GraphicalEnvironment{ values: {
		'WAYLAND_DISPLAY': OsString{ bytes: [u8(255)] }
		'DISPLAY': os_text(':1')
	} }
	assert select_backend(modes, &both, features) == .wayland
	assert select_backend(WindowingModes{ x11: true }, &both, features) == .x11
	assert select_backend(modes, &both, Features{ x11: true }) == .x11
	assert select_backend(modes, &both, Features{}) == .headless
	assert select_backend(WindowingModes{ headless: true }, &both, features) == .headless
	both.drop()
	mut empty := GraphicalEnvironment{ values: { 'DISPLAY': os_text('') } }
	assert select_backend(modes, &empty, features) == .headless
	empty.drop()
}

fn test_headless_dispatch_consumes_items_and_keeps_window_services() ! {
	mut host := fixture_host()
	mut platform := new_platform(host.clone(), Features{ screen_capture: true }, WindowingModes{ headless: true })!
	assert platform.compositor_name()! == 'headless'
	assert platform.graphical_environment()!.len == 0
	assert platform.active_window()!.len == 0
	mut stack := platform.window_stack()!
	assert !stack.present
	stack.drop()
	platform.set_cursor_style(.drag_copy)!
	platform.hide_cursor_until_mouse_moves()!
	assert platform.is_cursor_visible()!
	uri := 'https://example.test'
	platform.open_url(&uri)!
	mut path := os_text('/tmp/example')
	platform.reveal_path(&path)!
	path.drop()
	platform.write_to_primary(ClipboardItem{ native: lease(91), text: 'primary'.clone() })!
	platform.write_to_clipboard(ClipboardItem{ native: lease(92), text: 'clipboard'.clone() })!
	assert C.lp_open_count(91) == C.lp_close_count(91)
	assert C.lp_open_count(92) == C.lp_close_count(92)
	assert platform.read_from_primary()!.len == 0
	assert platform.read_from_clipboard()!.len == 0
	assert !platform.is_screen_capture_supported()!
	mut task := platform.screen_capture_sources()!
	if value := task.poll() {
		mut reply := value
		reply.drop()
		assert false
	} else {
		assert err.msg() == 'Headless mode does not support screen capture.'
	}
	task.drop()
	for op in [Operation.compositor_name, .graphical_environment, .active_window, .window_stack,
		.set_cursor_style, .hide_cursor_until_mouse_moves, .is_cursor_visible, .open_uri,
		.reveal_path, .write_primary, .write_clipboard, .read_primary, .read_clipboard,
		.is_screen_capture_supported, .screen_capture_sources] {
		assert count(&host, op) == 0
	}
	mut layouts := platform.keyboard_layout()!
	assert layouts.len == 1 && last_trace(&host, .keyboard_layout).text == 'unknown'
	layouts.clear()
	unsafe { layouts.free() }
	mut window := platform.open_window(lease(93), WindowParams{ native: lease(94) })!
	assert last_trace(&host, .open_window).backend == .headless
	window.drop()
	for op in [Operation.displays, .primary_display, .has_windows] {
		mut reply := platform.connection_call(Call{ op: op })!
		assert last_trace(&host, op).backend == .headless
		reply.drop()
	}
	platform.drop()
	finish_host(mut host)
}

fn test_windowed_dispatch_selects_x11_for_empty_wayland_and_forwards_identifiers() ! {
	mut host := fixture_host()
	mut platform := platform_fixture(&host)
	platform.set_initial_windowing(WindowingRequest{ environment: GraphicalEnvironment{ values: {
		'WAYLAND_DISPLAY': os_text('')
		'DISPLAY': os_text(':0')
	} } })
	platform.connect_initially()!
	assert count(&host, .select_backend) == 0
	assert count(&host, .connect_x11) == 1 && count(&host, .connect_wayland) == 0
	platform.write_to_primary(ClipboardItem{ native: lease(95), text: 'hello' })!
	assert last_trace(&host, .write_primary).text == 'hello'
	assert last_trace(&host, .write_primary).backend == .x11
	mut task := platform.prompt_for_paths(PathPromptOptions{})!
	assert last_trace(&host, .window_identifier).backend == .x11
	drop_task_result(mut task)!
	assert count(&host, .await_window_identifier) == 1
	assert last_trace(&host, .portal_choose_open_file).subjects.len == 1
	platform.drop()
	finish_host(mut host)
}

fn test_wayland_forwards_display_operations_and_capture_task() ! {
	mut host := fixture_host()
	mut platform := new_platform(host.clone(), Features{ wayland: true, x11: true, screen_capture: true },
		WindowingModes{ wayland: true, x11: true })!
	platform.set_initial_windowing(WindowingRequest{ environment: GraphicalEnvironment{ values: {
		'WAYLAND_DISPLAY': os_text('wayland-0')
		'DISPLAY': os_text(':1')
	} } })
	platform.connect_initially()!
	assert count(&host, .connect_wayland) == 1 && count(&host, .connect_x11) == 0
	mut connection := platform.connection_clone()
	assert !connection.is_headless()
	for op in [Operation.keyboard_layout, .active_window, .window_stack, .read_primary,
		.read_clipboard, .displays, .primary_display, .is_cursor_visible, .hide_cursor_until_mouse_moves] {
		mut reply := platform.connection_call(Call{ op: op })!
		trace := last_trace(&host, op)
		assert trace.backend == .wayland && trace.subjects == [connection.resource.get().id]
		reply.drop()
	}
	assert platform.is_screen_capture_supported()!
	mut capture := platform.screen_capture_sources()!
	assert last_trace(&host, .screen_capture_sources).backend == .wayland
	assert !capture.native.is_empty()
	capture.drop()
	connection.drop()
	platform.drop()
	finish_host(mut host)
}
