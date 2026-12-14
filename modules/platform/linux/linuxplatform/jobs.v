// SPDX-License-Identifier: Apache-2.0
module linuxplatform

import sync.arc

pub enum JobKind {
	power_events
	monitor_power
	open_paths
	save_path
	open_system
	write_credentials
	read_credentials
	delete_credentials
	open_uri
	reveal_path
	inhibit
	await_inhibit
	release_inhibit
	transition
}

// The native executor owns this job until completion or cancellation. run()
// contains the translated async body; native awaits are explicit Host calls.
pub struct Job implements Owned, Drop {
pub:
	kind        JobKind
	host        Host
	executor    Resource
	subjects    []Resource
	text        string
	other       string
	strings     []string
	bytes       []u8
	path        OsString
	environment GraphicalEnvironment
	options     PathPromptOptions
	flag        bool
}

@[markused]
pub fn (mut job Job) drop() {
	job.host.drop()
	job.executor.drop()
	job.subjects.clear()
	job.path.drop()
	job.environment.drop()
	unsafe {
		job.subjects.free()
		job.text.free()
		job.other.free()
		job.strings.free()
		job.bytes.free()
		job.options.prompts.free()
	}
}

pub fn (job &Job) run() !Reply {
	match job.kind {
		.power_events {
			listen_for_system_power_events(&job.subjects[0], &job.host) or { job.host.log(.debug, 'failed to listen for system sleep/wake events: ${err.msg()}') }
			return Reply{}
		}
		.monitor_power {
			monitor_power_mode(&job.subjects[0], &job.host) or { job.host.log(.debug, 'failed to monitor system power mode: ${err.msg()}') }
			return Reply{}
		}
		.open_paths, .save_path { return job.run_dialog() }
		.write_credentials, .read_credentials, .delete_credentials { return job.run_credentials() }
		.open_system {
			job.host.call_void(Call{
				op:      .process_status
				command: Command{
					program:                os_text('xdg-open')
					arguments:              [job.path.clone()]
					graphical_environments: if job.flag {
						[job.environment.clone()]
					} else {
						[]GraphicalEnvironment{}
					}
				}
			}) or { job.host.log(.error, 'invoking xdg-open: ${err.msg()}') }
			return Reply{}
		}
		.open_uri {
			job.run_open_uri()!
			return Reply{}
		}
		.reveal_path {
			job.run_reveal_path()!
			return Reply{}
		}
		.inhibit {
			guard := inhibit_idle_sleep(job.text.clone(), &job.host, &job.executor) or {
				job.host.call_void(Call{ op: .one_shot_send, subjects: [job.subjects[0].clone()], text: err.msg().clone(), flag: false }) or {}
				return Reply{}
			}
			job.host.call_void(Call{ op: .one_shot_send, subjects: [job.subjects[0].clone()], guards: [guard], flag: true }) or {}
			return Reply{}
		}
		.await_inhibit {
			guard := await_idle_sleep_prevention(&job.subjects[0], &job.host)!
			return Reply{ guards: [guard] }
		}
		.release_inhibit {
			job.host.call_void(Call{ op: .inhibit_close, subjects: [job.subjects[0].clone()] }) or { job.host.log(.error, 'Failed to release idle sleep prevention: ${err.msg()}') }
			return Reply{}
		}
		.transition {
			mut reply := job.host.call(Call{ op: .one_shot_wait_transition, subjects: [job.subjects[0].clone()] })!
			defer { reply.drop() }
			if reply.status == .abandoned { return error('display mode transition was canceled') }
			if reply.status == .failed { return error(reply.text.clone()) }
			return Reply{}
		}
	}
}

pub fn listen_for_system_power_events(sender &Resource, host &Host) ! {
	mut connection := host.call_resource(Call{ op: .dbus_system })!
	defer { connection.drop() }
	mut proxy := host.call_resource(Call{
		op:       .dbus_login_proxy
		subjects: [connection.clone()]
		strings:  [
			'org.freedesktop.login1',
			'/org/freedesktop/login1',
			'org.freedesktop.login1.Manager',
		]
	})!
	defer { proxy.drop() }
	mut stream := host.call_resource(Call{ op: .dbus_sleep_stream, subjects: [proxy.clone()], text: 'PrepareForSleep' })!
	defer { stream.drop() }
	for {
		mut message := host.call(Call{ op: .dbus_next_sleep, subjects: [stream.clone()] })!
		status := message.status
		sleeping := message.flag
		message.drop()
		if status == .absent { break }
		host.call_void(Call{
			op:       .power_send
			subjects: [sender.clone()]
			power:    SystemPowerEvent{
				kind: if sleeping {
					.sleep
				} else {
					.wake
				}
			}
		}) or {}
	}
}

fn monitor_power_mode(sender &Resource, host &Host) ! {
	mut connection := host.call_resource(Call{ op: .dbus_system })!
	defer { connection.drop() }
	mut monitor := host.call_resource(Call{ op: .monitor_power_mode, subjects: [connection.clone()] })!
	defer { monitor.drop() }
	for {
		mut message := host.call(Call{ op: .power_monitor_next, subjects: [monitor.clone()] })!
		status := message.status
		mode := message.power
		message.drop()
		if status == .absent { break }
		host.call_void(Call{ op: .power_send, subjects: [sender.clone()], power: SystemPowerEvent{ kind: .mode_changed, mode: mode } })!
	}
}

fn (job &Job) run_dialog() !Reply {
	mut identifier := if job.subjects.len == 0 {
		Reply{ status: .absent }
	} else {
		job.host.call(Call{ op: .await_window_identifier, subjects: job.subjects.clone() })!
	}
	defer { identifier.drop() }
	if job.kind == .save_path {
		assert !job.path.bytes.contains(u8(0)), 'pathbuf should not be nul terminated'
	}
	mut request := job.host.call(Call{
		op:         if job.kind == .save_path {
			.portal_save_file
		} else {
			.portal_choose_open_file
		}
		subjects:   identifier.resources.clone()
		text:       if job.kind == .save_path {
			'Save File'
		} else if job.options.directories {
			'Open Folder'
		} else {
			'Open File'
		}
		strings:    if job.kind == .save_path {
			job.strings.clone()
		} else {
			job.options.prompts.clone()
		}
		path:       job.path.clone()
		flag:       true
		other_flag: job.options.multiple
		third_flag: job.options.directories
	})!
	defer { request.drop() }
	if request.status == .portal_not_found { return error(file_picker_portal_missing) }
	mut response := job.host.call(Call{ op: .portal_response, subjects: request.resources.clone() })!
	defer { response.drop() }
	if response.status == .cancelled || response.status == .response_error {
		return Reply{ status: .absent }
	}
	mut paths := []OsString{}
	if job.kind == .save_path {
		if response.strings.len == 0 { return Reply{ status: .absent } }
		mut path := job.host.call(Call{ op: .uri_to_file_path, text: response.strings[0].clone() }) or { return Reply{ status: .absent } }
		defer { path.drop() }
		if path.paths.len == 0 { return Reply{ status: .absent } }
		paths << path.paths[0].clone()
	} else {
		for uri in &response.strings {
			mut path := job.host.call(Call{ op: .uri_to_file_path, text: uri.clone() }) or { continue }
			if path.paths.len != 0 { paths << path.paths[0].clone() }
			path.drop()
		}
	}
	return Reply{ paths: paths }
}

fn (job &Job) run_credentials() !Reply {
	mut keyring := job.host.call_resource(Call{ op: .keyring_new })!
	defer { keyring.drop() }
	job.host.call_void(Call{ op: .keyring_unlock, subjects: [keyring.clone()] })!
	if job.kind == .write_credentials {
		job.host.call_void(Call{
			op:       .keyring_create
			subjects: [keyring.clone()]
			text:     keyring_label
			strings:  [
				'url',
				job.text.clone(),
				'username',
				job.other.clone(),
			]
			bytes:    job.bytes.clone()
			flag:     true
		})!
		return Reply{}
	}
	mut items := job.host.call(Call{
		op:       .keyring_search
		subjects: [keyring.clone()]
		strings:  [
			'url',
			job.text.clone(),
		]
	})!
	defer { items.drop() }
	for item in &items.resources {
		label := job.host.call_text(Call{ op: .item_label, subjects: [item.clone()] }) or { continue }
		if label != keyring_label { continue }
		if job.kind == .delete_credentials {
			job.host.call_void(Call{ op: .item_delete, subjects: [item.clone()] })!
			return Reply{}
		}
		mut attributes := job.host.call(Call{ op: .item_attributes, subjects: [item.clone()] })!
		defer { attributes.drop() }
		if 'username' !in attributes.attributes {
			return error('Cannot find username in stored credentials')
		}
		username := attributes.attributes['username'].clone()
		job.host.call_void(Call{ op: .item_unlock, subjects: [item.clone()] })!
		mut secret := job.host.call(Call{ op: .item_secret, subjects: [item.clone()] })!
		defer { secret.drop() }
		return Reply{ text: username, bytes: secret.bytes.clone() }
	}
	return Reply{ status: if job.kind == .read_credentials { .absent } else { .success } }
}

pub fn run_open_commands(target &OsString, activation_tokens &[]string, environment &GraphicalEnvironment, host &Host) !bool {
	mut commands := host.call(Call{ op: .open_commands, path: target.clone() })!
	defer { commands.drop() }
	for command in &commands.commands {
		program := debug_os(&command.program)
		mut child := host.call_resource(Call{ op: .process_spawn, command: Command{ resource: command.resource.clone(), program: command.program.clone(), arguments: command.arguments.clone(), environment: command.environment.clone(), graphical_environments: [environment.clone()], activation_tokens: activation_tokens.clone(), process_group: command.process_group } }) or {
			host.log(.error, 'Failed to open with ${program}: ${err.msg()}')
			continue
		}
		mut status := host.call(Call{ op: .process_wait, subjects: [child.clone()] }) or {
			child.drop()
			host.log(.error, 'Failed to get status from ${program}: ${err.msg()}')
			continue
		}
		child.drop()
		success := status.flag
		description := status.text.clone()
		status.drop()
		if success { return true }
		host.log(.error, 'Command ${program} exited with status: ${description}')
	}
	return false
}

pub fn open_uri_internal(host &Host, executor Resource, uri &string, activation_tokens []string, environment GraphicalEnvironment) ! {
	mut parsed := host.call(Call{ op: .parse_uri, text: uri.clone() }) or {
		host.log(.error, err.msg())
		return
	}
	defer { parsed.drop() }
	host.detached(Job{ kind: .open_uri, host: host.clone(), executor: executor, text: parsed.text.clone(), strings: activation_tokens, environment: environment })!
}

fn (job &Job) run_open_uri() ! {
	mut target := os_string(&job.text)
	defer { target.drop() }
	if run_open_commands(&target, &job.strings, &job.environment, &job.host)! { return }
	mut request := job.host.call(Call{ op: .portal_open_file, text: job.text.clone(), strings: job.strings.clone() }) or {
		job.host.log(.error, 'Failed to open with dbus: ${err.msg()}')
		return
	}
	defer { request.drop() }
	mut response := job.host.call(Call{ op: .portal_response, subjects: request.resources.clone() }) or {
		job.host.log(.error, 'Failed to open with dbus: ${err.msg()}')
		return
	}
	defer { response.drop() }
	if response.status != .success && response.status != .cancelled {
		job.host.log(.error, 'Failed to open with dbus: ${response.text}')
	}
}

pub fn reveal_path_internal(host &Host, executor Resource, path OsString, activation_tokens []string, environment GraphicalEnvironment) ! {
	host.detached(Job{ kind: .reveal_path, host: host.clone(), executor: executor, path: path, strings: activation_tokens, environment: environment })!
}

fn (job &Job) run_reveal_path() ! {
	mut file := job.host.call_resource(Call{ op: .file_open, path: job.path.clone() }) or {
		job.host.log(.error, err.msg())
		return
	}
	defer { file.drop() }
	mut request := job.host.call(Call{ op: .portal_open_directory, subjects: [file.clone()], strings: job.strings.clone() }) or {
		job.host.log(.error, 'Failed to open with dbus: ${err.msg()}')
		mut directory := if job.host.call_bool(Call{ op: .path_is_dir, path: job.path.clone() })! {
			job.path.clone()
		} else {
			parent_path(&job.path)
		}
		defer { directory.drop() }
		run_open_commands(&directory, &job.strings, &job.environment, &job.host)!
		return
	}
	request.drop()
}

fn parent_path(path &OsString) OsString {
	mut end := path.bytes.len
	for {
		for end > 0 && path.bytes[end - 1] == `/` { end-- }
		if end == 0 { return OsString{} }
		mut start := end
		for start > 0 && path.bytes[start - 1] != `/` { start-- }
		if start > 0 && end - start == 1 && path.bytes[start] == `.` {
			end = start
			continue
		}
		end = start
		break
	}
	for {
		for end > 1 && path.bytes[end - 1] == `/` { end-- }
		mut start := end
		for start > 0 && path.bytes[start - 1] != `/` { start-- }
		if start > 0 && end - start == 1 && path.bytes[start] == `.` {
			end = start
			continue
		}
		break
	}
	return OsString{ bytes: path.bytes[..end].clone() }
}

struct ActivityLease implements Owned, Drop {
mut:
	request  Resource
	host     Host
	executor Resource
}

@[markused]
fn (mut lease ActivityLease) drop() {
	lease.host.detached(Job{ kind: .release_inhibit, host: lease.host.clone(), executor: lease.executor.clone(), subjects: [lease.request.clone()] }) or { lease.host.log(.error, 'Failed to release idle sleep prevention: ${err.msg()}') }
	lease.request.drop()
	lease.host.drop()
	lease.executor.drop()
}

pub struct ActivityGuard implements Owned, IClone, Drop {
mut:
	owner arc.Arc[ActivityLease]
}

pub fn (guard &ActivityGuard) clone() ActivityGuard {
	return ActivityGuard{ owner: guard.owner.clone() }
}

@[markused]
pub fn (mut guard ActivityGuard) drop() { guard.owner.drop() }

pub fn release_on_drop(request Resource, host &Host, executor &Resource) ActivityGuard {
	return ActivityGuard{ owner: arc.new(ActivityLease{ request: request, host: host.clone(), executor: executor.clone() }) }
}

pub fn inhibit_idle_sleep(reason string, host &Host, executor &Resource) !ActivityGuard {
	mut proxy := host.call_resource(Call{ op: .inhibit_proxy }) or { return error('Idle sleep prevention portal is unavailable: ${err.msg()}') }
	defer { proxy.drop() }
	mut request := host.call_resource(Call{ op: .inhibit_request, subjects: [proxy.clone()], text: reason, flag: true }) or { return error('Failed to request idle sleep prevention: ${err.msg()}') }
	defer { request.drop() }
	host.call_void(Call{ op: .inhibit_response, subjects: [request.clone()] }) or { return error('Idle sleep prevention request was rejected: ${err.msg()}') }
	return release_on_drop(request.clone(), host, executor)
}

pub fn await_idle_sleep_prevention(receiver &Resource, host &Host) !ActivityGuard {
	mut response := host.call(Call{ op: .one_shot_wait_guard_or_timer, subjects: [receiver.clone()], number: 10 })!
	defer { response.drop() }
	if response.status == .abandoned { return error('Idle sleep prevention request was abandoned') }
	if response.status == .timed_out {
		return error('Idle sleep prevention acquisition timed out after 10 seconds')
	}
	if response.status == .failed { return error(response.text.clone()) }
	if response.guards.len != 1 {
		return error('linuxplatform: native inhibition channel omitted its guard')
	}
	return response.guards[0].clone()
}
