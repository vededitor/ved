// SPDX-License-Identifier: Apache-2.0
module linuxplatform

// Each operation is an external crate/OS primitive; branching and retries stay here.
pub enum Operation {
	take_activation_token
	take_wayland_socket
	event_loop_new
	event_loop_signal
	event_loop_handle
	priority_queue_new
	power_channel_new
	text_system_new
	dispatcher_new
	background_executor_new
	foreground_executor_new
	notifications_new
	detect_environment
	select_backend
	connect_wayland
	connect_x11
	wait_clipboard_handovers
	has_windows
	compositor_name
	graphical_environment
	keyboard_layout
	primary_display
	displays
	is_screen_capture_supported
	screen_capture_sources
	active_window
	window_stack
	open_window
	open_uri
	reveal_path
	window_identifier
	await_window_identifier
	set_cursor_style
	hide_cursor_until_mouse_moves
	is_cursor_visible
	write_primary
	write_clipboard
	read_primary
	read_clipboard
	loop_wakeup
	loop_stop
	loop_run
	task_poll
	task_detach
	current_exe
	process_id
	process_spawn
	process_status
	process_wait
	open_commands
	file_open
	path_is_dir
	parse_uri
	uri_to_file_path
	portal_open_file
	portal_choose_open_file
	portal_open_directory
	portal_save_file
	portal_response
	inhibit_proxy
	inhibit_request
	inhibit_response
	inhibit_close
	keyring_new
	keyring_unlock
	keyring_create
	keyring_search
	item_label
	item_attributes
	item_unlock
	item_secret
	item_delete
	dbus_system
	dbus_login_proxy
	dbus_sleep_stream
	dbus_next_sleep
	power_send
	monitor_power_mode
	power_monitor_next
	one_shot_new
	one_shot_send
	one_shot_wait_guard_or_timer
	one_shot_wait_transition
	notification_show
	notification_dismiss
	notification_on_response
	xkb_context
	xkb_compose_table
	xkb_compose_state
	xkb_key
	xkb_modifier
	environment_os
	environment_utf8
	fd_nonblocking
	fd_poll
	fd_read
	read_text
	log
	profile_start
	profile_finish
	runnable_run
}

pub enum ReplyStatus {
	success
	absent
	pending
	cancelled
	failed
	response_error
	portal_not_found
	interrupted
	would_block
	timed_out
	abandoned
}

pub enum LogLevel {
	debug
	info
	warning
	error
}

pub struct Command implements Owned, IClone, Drop {
pub:
	resource               Resource
	graphical_environments []GraphicalEnvironment
	program                OsString
	arguments              []OsString
	environment            GraphicalEnvironment
	activation_tokens      []string
	process_group          ?int
}

pub struct Call implements Owned, IClone, Drop {
pub mut:
	op           Operation
	subjects     []Resource
	text         string
	other        string
	strings      []string
	bytes        []u8
	path         OsString
	number       u64
	other_number u64
	flag         bool
	other_flag   bool
	third_flag   bool
	features     Features
	modes        WindowingModes
	environment  GraphicalEnvironment
	startup      StartupEnvironment
	command      Command
	notification Notification
	callback     Callback
	level        LogLevel
	power        SystemPowerEvent
	guards       []ActivityGuard
	commons      []LinuxCommon
	loops        []LoopIteration
	backend      Backend
}

pub struct Reply implements Owned, IClone, Drop {
pub:
	status       ReplyStatus
	flag         bool
	number       u64
	text         string
	strings      []string
	bytes        []u8
	resources    []Resource
	paths        []OsString
	commands     []Command
	attributes   map[string]string
	environments []GraphicalEnvironment
	key          XkbKey
	power        PowerMode
	guards       []ActivityGuard
}

pub fn (reply &Reply) clone() Reply {
	return Reply{ status: reply.status, flag: reply.flag, number: reply.number, text: reply.text.clone(), strings: reply.strings.clone(), bytes: reply.bytes.clone(), resources: reply.resources.clone(), paths: reply.paths.clone(), commands: reply.commands.clone(), attributes: reply.attributes.clone(), environments: reply.environments.clone(), key: reply.key.clone(), power: reply.power, guards: reply.guards.clone() }
}

@[markused]
pub fn (mut reply Reply) drop() {
	reply.guards.clear()
	reply.resources.clear()
	reply.paths.clear()
	reply.commands.clear()
	reply.environments.clear()
	reply.key.drop()
	unsafe {
		reply.guards.free()
		reply.text.free()
		reply.strings.free()
		reply.bytes.free()
		reply.resources.free()
		reply.paths.free()
		reply.commands.free()
		reply.attributes.free()
		reply.environments.free()
	}
}

pub fn (reply &Reply) resource_clone(index int) !Resource {
	if index < 0 || index >= reply.resources.len {
		return error('linuxplatform: native reply did not contain resource ${index}')
	}
	return reply.resources[index].clone()
}

pub struct Host implements Owned, IClone, Drop {
pub:
	resource Resource
	invoke   fn (&NativeResource, &Call) !Reply                 = missing_invoke
	spawn    fn (&NativeResource, Job) !Resource                = missing_spawn
	install  fn (&NativeResource, SourceRegistration) !Resource = missing_install
	idle     fn (&NativeResource, IdleJob) !                    = missing_idle
}

pub fn (host &Host) clone() Host {
	return Host{ resource: host.resource.clone(), invoke: host.invoke, spawn: host.spawn, install: host.install, idle: host.idle }
}

@[markused]
pub fn (mut host Host) drop() { host.resource.drop() }

fn missing_invoke(_ &NativeResource, call &Call) !Reply {
	return error('linuxplatform: native service ${call.op} is unavailable')
}

fn missing_spawn(_ &NativeResource, job Job) !Resource {
	mut owned := job
	defer { owned.drop() }
	return error('linuxplatform: task executor is unavailable for ${owned.kind}')
}

fn missing_install(_ &NativeResource, source SourceRegistration) !Resource {
	mut owned := source
	defer { owned.drop() }
	return error('linuxplatform: event-loop source registration is unavailable')
}

fn missing_idle(_ &NativeResource, job IdleJob) ! {
	mut owned := job
	defer { owned.drop() }
	return error('linuxplatform: event-loop idle scheduling is unavailable')
}

pub fn (host &Host) call(call Call) !Reply {
	mut owned := call
	defer { owned.drop() }
	return host.invoke(host.resource.get(), &owned)
}

pub fn (host &Host) call_void(call Call) ! {
	mut reply := host.call(call)!
	reply.drop()
}

pub fn (host &Host) call_resource(call Call) !Resource {
	mut reply := host.call(call)!
	defer { reply.drop() }
	return reply.resource_clone(0)
}

pub fn (host &Host) call_text(call Call) !string {
	mut reply := host.call(call)!
	defer { reply.drop() }
	return reply.text.clone()
}

pub fn (host &Host) call_bool(call Call) !bool {
	mut reply := host.call(call)!
	defer { reply.drop() }
	return reply.flag
}

pub fn (host &Host) log(level LogLevel, message string) {
	host.call_void(Call{ op: .log, level: level, text: message }) or { eprintln(err.msg()) }
}

pub struct Task implements Owned, Drop {
mut:
	host     Host
	native   Resource
	ready    []Reply
	failures []string
}

pub fn ready_task(reply Reply) Task { return Task{ ready: [reply] } }

pub fn failed_task(message string) Task { return Task{ failures: [message] } }

@[markused]
pub fn (mut task Task) drop() {
	task.host.drop()
	task.native.drop()
	task.ready.clear()
	unsafe {
		task.ready.free()
		task.failures.free()
	}
}

pub fn (host &Host) spawn_job(job Job) !Task {
	native := host.spawn(host.resource.get(), job)!
	return Task{ host: host.clone(), native: native }
}

pub fn (mut task Task) poll() !Reply {
	if task.failures.len != 0 { return error(task.failures[0].clone()) }
	if task.ready.len != 0 {
		result := task.ready[0].clone()
		task.ready.clear()
		return result
	}
	return task.host.call(Call{ op: .task_poll, subjects: [task.native.clone()] })
}

pub fn (mut task Task) detach() ! {
	if !task.native.is_empty() {
		task.host.call_void(Call{ op: .task_detach, subjects: [task.native.clone()] })!
	}
}

fn (host &Host) detached(job Job) ! {
	mut task := host.spawn_job(job)!
	defer { task.drop() }
	task.detach()!
}
