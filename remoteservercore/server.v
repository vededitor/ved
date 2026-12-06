// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservercore

import sync.arc

pub struct ServerListeners implements Drop {
pub mut:
	values []ListenerOwner
}

@[markused]
pub fn (mut listeners ServerListeners) drop() {
	for mut value in listeners.values { value.drop() }
	listeners.values = []ListenerOwner{}
}

// Drain affine native owners explicitly before the consumed container drops.
pub fn (input ServerListeners) into_values() []ListenerOwner {
	mut listeners := input
	defer { listeners.drop() }
	mut owned := []ListenerOwner{}
	for listeners.values.len > 0 { owned << listeners.values.pop() }
	owned.reverse_in_place()
	return owned
}

pub fn new_server_listeners(host &Host, stdin_path string, stdout_path string, stderr_path string) !ServerListeners {
	mut listeners := []ListenerOwner{}
	for index, path in [stdin_path, stdout_path, stderr_path] {
		listener := host.runtime.bind(path) or {
			for mut value in listeners { value.drop() }
			return error('failed to bind ${['stdin', 'stdout', 'stderr'][index]} socket: ${err}')
		}
		listeners << listener
	}
	return ServerListeners{ values: listeners }
}

// This is the server idle timeout. If no connection comes in this timeout, the server will shut down.
// TODO: This is a hack, because in a headless project, shutdown isn't executed
// when calling quit, but it should be.
pub fn start_server(host &arc.Arc[Host], listeners ServerListeners, log_rx arc.Arc[ChannelOwner], is_wsl bool) arc.Arc[ChannelOwner] {
	incoming := host.get().runtime.channel('incoming')
	outgoing := host.get().runtime.channel('outgoing')
	quit := host.get().runtime.channel('quit')
	host.get().runtime.register_quit(quit.sender.clone())
	host.get().runtime.detach(Job{
		kind:      .server
		hosts:     [host.clone()]
		listeners: listeners.into_values()
		channels:  [
			incoming.sender.clone(),
			outgoing.receiver.clone(),
			quit.receiver.clone(),
			log_rx,
		]
		is_wsl:    is_wsl
	})
	return host.get().runtime.proto_client(incoming.receiver.clone(), outgoing.sender.clone(), 'server', is_wsl)
}

/// Initializes the telemetry queue on the remote server, forwarding every
/// emitted event to the connected client over the proto channel.
///
/// The remote server cannot upload telemetry itself (it has no logged-in user,
/// no checksum seed, and no Telemetry instance), so without this its
/// `telemetry::event!` calls are silently dropped. The client attributes these
/// events to the remote host using the platform it already detected during
/// connection setup, so no OS metadata needs to be sent here.
pub fn init_telemetry_forwarding(host &arc.Arc[Host], session arc.Arc[ChannelOwner]) {
	events := host.get().runtime.telemetry_channel()
	host.get().runtime.detach(Job{
		kind:     .telemetry
		hosts:    [host.clone()]
		channels: [
			events,
			session,
		]
	})
}

pub fn handle_crash_files_requests(host &arc.Arc[Host], project &arc.Arc[ProjectOwner], session arc.Arc[ChannelOwner]) {
	// The native registration holds a weak project entity; it must not invoke
	// this owned handler after that entity is destroyed.
	host.get().runtime.register_crash_handler(CrashHandler{ host: host.clone(), project: project.downgrade(), session: session })
}

// we are running outside gpui
// cx.update(|cx| cx.set_global(CrashHandler(crash_handler)))
// See: https://learn.microsoft.com/en-us/windows/wsl/filesystems#disable-interoperability
// We do not reuse any of the state after unwinding, so we don't run risk of observing broken invariants.
pub fn execute_run(host &arc.Arc[Host], paths ServerPaths) ! {
	init_paths(host.get())!
	startup := host.get().process.now_ms()
	mut crashes := []TaskLease{}
	if host.get().runtime.should_install_crash_handler(host.get().build.channel) {
		config := crash_config(host.get(), 'zed-remote-server', 'zed-remote-server-crash-handler-')
		crashes << host.get().runtime.start_crash_handler(&config)
	} else {
		host.get().runtime.force_backtrace()
	}
	log_rx := init_logging_server(host, paths.log_file)!
	pid := host.get().process.pid()
	host.get().process.log('info', 'starting up with PID ${pid}:\npid_file: ${paths.pid_file}, log_file: ${paths.log_file}, stdin_socket: ${paths.stdin_socket}, stdout_socket: ${paths.stdout_socket}, stderr_socket: ${paths.stderr_socket}')
	write_pid_file(host.get(), paths.pid_file, pid) or { return error('failed to write pid file: ${paths.pid_file}: ${err}') }
	listeners := new_server_listeners(host.get(), paths.stdin_socket, paths.stdout_socket, paths.stderr_socket)!
	parallelism := host.get().process.parallelism() or { 1 }
	host.get().runtime.thread_pool((parallelism + 1) / 2, 10 * 1024 * 1024, 'RayonWorker')!
	mut shell_channels := []arc.Arc[ChannelOwner]{}
	if host.get().platform != .windows {
		shell := host.get().runtime.channel('shell_environment_loaded')
		host.get().runtime.detach(Job{ kind: .shell_environment, hosts: [host.clone()], channels: [shell.sender.clone()] })
		shell_channels << shell.receiver.clone()
	}
	mut channels := [log_rx]
	// Array concatenation copies Arc payloads; clone each shared owner so
	// the temporary list can release its references after app_run returns.
	for channel in shell_channels { channels << channel.clone() }
	host.get().runtime.app_run(Job{ kind: .application, hosts: [host.clone()], listeners: listeners.into_values(), channels: channels, tasks: crashes, startup_ms: startup, paths: paths }) or {
		host.get().process.log('error', 'app panicked. quitting.')
		return error('panicked')
	}
	host.get().process.log('info', 'gpui app is shut down. quitting.')
}

fn run_application(mut job Job) ! {
	host := job.hosts[0].get()
	for job.tasks.len > 0 {
		host.runtime.detach(Job{ kind: .await_task, hosts: [job.hosts[0].clone()], tasks: [job.tasks.pop()] })
	}
	for stage in [InitStage.settings, .release_channel, .gpui_tokio, .headless_project] {
		host.runtime.initialize(stage, &host.build)!
	}
	mut wsl := false
	if host.platform == .linux {
		interop := '/proc/sys/fs/binfmt_misc/WSLInterop'
		interop_late := '/proc/sys/fs/binfmt_misc/WSLInterop-late'
		contents := host.fs.read_text(interop) or { host.fs.read_text(interop_late) or { '' } }
		wsl = contents.contains('enabled')
	}
	log_rx := job.channels[0].clone()
	mut owned_listeners := []ListenerOwner{}
	for job.listeners.len > 0 { owned_listeners << job.listeners.pop() }
	owned_listeners.reverse_in_place()
	listeners := ServerListeners{ values: owned_listeners }
	session := start_server(&job.hosts[0], listeners, log_rx, wsl)
	init_telemetry_forwarding(&job.hosts[0], session.clone())
	for stage in [InitStage.trusted_worktrees, .git_registry, .git_providers, .dap_adapters,
		.extension, .json_schema_store] {
		host.runtime.initialize(stage, &host.build)!
	}
	node_options := initialize_settings(&job.hosts[0], session.clone())
	config := ProjectConfig{ user_agent: 'Zed-Server/${host.build.package_version} (${host.build.os}; ${host.build.arch})', proxy: read_proxy_settings(host), language_download_dir: host.paths.languages, startup_ms: job.startup_ms, settings_path: host.paths.settings }
	host.runtime.initialize(.languages, &host.build)!
	mut shell_ready := []arc.Arc[ChannelOwner]{}
	if job.channels.len > 1 { shell_ready << job.channels[1].clone() }
	project := arc.new(host.runtime.create_project(&config, session.clone(), node_options, shell_ready))
	// Rust intentionally forgets the project entity. Its native application
	// owner retains this lease through shutdown; it is not a bare entity id.
	handle_crash_files_requests(&job.hosts[0], &project, session)
	host.runtime.retain_project(project)
	host.runtime.detach(Job{ kind: .cleanup, hosts: [job.hosts[0].clone()] })
}

fn run_server(mut job Job) ! {
	host := job.hosts[0].get()
	for {
		host.process.log('info', 'accepting new connections')
		ready := host.runtime.select_ready(.accept_connection, idle_timeout_ms, &job.channels, []TaskLease{}, &job.listeners)!
		if ready == .timeout {
			host.process.log('warn', 'timed out waiting for new connections after 600s. exiting.')
			host.runtime.shutdown()
			host.runtime.quit()
			return
		}
		if ready == .closed {
			host.process.log('info', 'app quit requested')
			return
		}
		mut stdin := job.listeners[0].borrow().accept() or {
			host.process.log('error', 'failed to accept new connections')
			return
		}
		mut stdout := job.listeners[1].borrow().accept() or {
			stdin.drop()
			host.process.log('error', 'failed to accept new connections')
			return
		}
		stderr := job.listeners[2].borrow().accept() or {
			stdin.drop()
			stdout.drop()
			host.process.log('error', 'failed to accept new connections')
			return
		}
		host.process.log('info', 'accepted new connections')
		mut log_task := host.runtime.spawn(Job{ kind: .server_logs, hosts: [job.hosts[0].clone()], channels: [job.channels[3].clone()], streams: [stderr] })
		mut input_task := host.runtime.spawn(Job{ kind: .server_input, hosts: [job.hosts[0].clone()], channels: [job.channels[0].clone()], streams: [stdin] })
		mut tasks := [input_task]
		mut stopped := false
		for !stopped {
			// Runtime implements select_biased: app quit, then stdin task,
			// then an outgoing-channel value, preserving source priority.
			selected := host.runtime.select_ready(.server_connection, 0, &job.channels, tasks, []ListenerOwner{}) or {
				stdout.drop()
				log_task.drop()
				for mut task in tasks { task.drop() }
				return err
			}
			if selected == .first {
				stdout.drop()
				log_task.drop()
				for mut task in tasks { task.drop() }
				return
			}
			if selected == .second {
				result := host.runtime.task_result(unsafe { &tasks[0] })
				stdout.drop()
				log_task.drop()
				for mut task in tasks { task.drop() }
				result!
				stopped = true
				continue
			}
			value := job.channels[1].get().borrow().receive() or {
				host.process.log('error', 'stdout handler, no message')
				break
			}
			if value.closed {
				host.process.log('error', 'stdout handler, no message')
				break
			}
			host.runtime.write_envelope(&stdout, &value.message) or {
				host.process.log('error', 'failed to write stdout message: ${err}')
				break
			}
			stdout.borrow().flush() or {
				host.process.log('error', 'failed to flush stdout message: ${err}')
				break
			}
		}
		stdout.drop()
		log_task.drop()
		for mut task in tasks { task.drop() }
	}
}

fn run_input(job &Job) ! {
	host := job.hosts[0].get()
	for {
		message := host.runtime.read_envelope(&job.streams[0]) or {
			host.process.log('warn', 'stdin read failed: ${err}')
			return
		}
		job.channels[0].get().borrow().send(&message) or {
			host.process.log('error', 'failed to send message to application: ${err}. exiting.')
			return err
		}
	}
}

fn run_logs(job &Job) {
	host := job.hosts[0].get()
	for {
		message := job.channels[0].get().borrow().receive() or { return }
		if message.closed { return }
		bytes := message.message.json.bytes()
		job.streams[0].borrow().write_all(bytes) or {
			host.process.log('error', 'failed to write log message to stderr: ${err}')
			return
		}
		job.streams[0].borrow().flush() or {
			host.process.log('error', 'failed to flush stderr stream: ${err}')
			return
		}
	}
}

fn run_telemetry(job &Job) {
	host := job.hosts[0].get()
	for {
		event := job.channels[0].get().borrow().receive() or { return }
		if event.closed { return }
		encoded := host.runtime.serialize_telemetry(&event.message) or {
			host.process.log('error', '${err}')
			continue
		}
		message := Envelope{ project_id: remote_server_project_id, kind: 'TelemetryEvent', json: encoded }
		job.channels[1].get().borrow().send(&message) or { host.process.log('error', '${err}') }
	}
}

pub fn (input Job) run() ! {
	mut job := input
	defer { job.drop() }
	match job.kind {
		.server { run_server(mut job)! }
		.server_input { run_input(&job)! }
		.server_logs { run_logs(&job) }
		.telemetry { run_telemetry(&job) }
		.proxy_stdin, .proxy_stdout, .proxy_stderr { run_proxy_job(&job)! }
		.settings { run_settings(&job) }
		.application { run_application(mut job)! }
		.shell_environment {
			job.hosts[0].get().runtime.load_shell_environment() or { job.hosts[0].get().process.log('error', '${err}') }
			message := Envelope{ kind: 'shell_environment_loaded' }
			job.channels[0].get().borrow().send(&message) or {}
		}
		.cleanup {
			cleanup_old_binaries_wsl(job.hosts[0].get())
			cleanup_old_binaries(job.hosts[0].get())!
		}
		.await_task {
			for index in 0 .. job.tasks.len {
				job.hosts[0].get().runtime.task_result(&job.tasks[index])!
			}
		}
	}
}
