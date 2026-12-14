// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservercore

import sync.arc

pub fn script_candidates(program string, path ?string) []string {
	if program.contains('/') { return [explicit_script(program)] }
	search := path or { default_path }
	mut candidates := []string{}
	for directory in search.split(':') {
		candidates << explicit_script(path_join(directory, program))
	}
	return candidates
}

fn explicit_script(candidate string) string {
	if candidate.starts_with('/') { return candidate }
	return './' + candidate
}

pub fn exec_command(descriptor &RemoteCommand, working_dir ?string, program string, args &[]string) ProcessCommand {
	mut environment := map[string]string{}
	if directory := working_dir { environment['PWD'] = directory }
	for key, value in descriptor.env { environment[key] = value }
	return ProcessCommand{ program: program, args: args.clone(), env: environment }
}

pub fn exec_with_script_fallback(host &Host, descriptor &RemoteCommand, working_dir ?string) IError {
	first := exec_command(descriptor, working_dir, descriptor.program, &descriptor.args)
	initial_error := host.process.exec(&first)
	if initial_error.code() != 8 { return initial_error }
	mut paths := []string{}
	if path := descriptor.env['PATH'] {
		paths << path
	} else if path := host.process.environment('PATH') {
		paths << path
	}
	path := if paths.len > 0 { ?string(paths[0]) } else { none }
	for candidate in script_candidates(descriptor.program, path) {
		command := exec_command(descriptor, working_dir, candidate.clone(), &descriptor.args)
		candidate_error := host.process.exec(&command)
		match candidate_error.code() {
			8 {
				mut args := [candidate]
				args << descriptor.args
				shell := exec_command(descriptor, working_dir, '/bin/sh', args)
				return host.process.exec(&shell)
			}
			2, 20, 13 {}
			else { return candidate_error }
		}
	}
	return initial_error
}

pub fn execute_command(host &Host) ! {
	// Native descriptor decoding duplicates stdin and releases that duplicate
	// before this function mutates cwd or performs exec, matching File's scope.
	descriptor := host.process.read_remote_command()!
	mut working_dirs := []string{}
	if directory := descriptor.working_dir {
		expanded := tilde(host, directory)
		host.process.set_current_dir(expanded) or { return error('Failed to change directory to ${expanded}: ${err}') }
		working_dirs << expanded
	}
	working_dir := if working_dirs.len > 0 { ?string(working_dirs[0]) } else { none }
	err := exec_with_script_fallback(host, &descriptor, working_dir)
	return error('Failed to execute ${descriptor.program}: ${err}')
}

pub fn run(host &arc.Arc[Host], command Command) ! {
	match command.kind {
		.run { execute_run(host, command.paths)! }
		.proxy {
			execute_proxy(host, command.identifier, command.reconnect) or { return error('running proxy on the remote server: ${err}') }
		}
		.exec { execute_command(host.get())! }
		.tcp {
			host.get().runtime.tcp_proxy(command.address, command.timeout_ms, &command.command)!
		}
		.version {
			info := &host.get().build
			if info.channel in [.stable, .preview] {
				host.get().process.print_line(info.package_version)
			} else {
				commit := info.commit_sha or { info.channel_name() }
				if id := info.build_id {
					host.get().process.print_line('${id}+${commit}')
				} else {
					host.get().process.print_line(commit)
				}
			}
		}
	}
}

// we are running outside gpui
pub fn execute_proxy(host &arc.Arc[Host], identifier string, reconnecting bool) ! {
	init_logging_proxy(host)
	paths := server_paths_new(host.get(), identifier) or { return ExecuteProxyError{ kind: .server_path, detail: 'Failed to init server paths: ${err}' } }
	if host.get().runtime.should_install_crash_handler(host.get().build.channel) {
		config := crash_config(host.get(), 'zed-remote-proxy', 'zed-remote-server-proxy-crash-handler-')
		task := host.get().runtime.start_crash_handler(&config)
		host.get().runtime.detach(Job{ kind: .await_task, hosts: [host.clone()], tasks: [task] })
	}
	host.get().process.log('info', 'starting proxy process. PID: ${host.get().process.pid()}')
	checked := check_pid_file(host.get(), paths.pid_file) or { return ExecuteProxyError{ kind: .check_pid, detail: 'Failed to check PidFile `${paths.pid_file}`: ${err}' } }
	mut server_pid := u32(0)
	if reconnecting {
		server_pid = checked.value or { return ExecuteProxyError{ kind: .server_not_running, detail: 'attempted to reconnect, but no server running', exit_code: 90 } }
	} else {
		if pid := checked.value { kill_running_server(host.get(), pid, &paths)! }
		spawn_server(host.get(), &paths) or { return ExecuteProxyError{ kind: .spawn_server, detail: 'failed to spawn server: ${err}' } }
		contents := host.get().fs.read_text(paths.pid_file) or { return ExecuteProxyError{ kind: .spawn_server, detail: 'failed to spawn server: ${err}' } }
		server_pid = parse_pid(contents) or { return ExecuteProxyError{ kind: .spawn_server, detail: 'Invalid PID file contents' } }
	}
	mut tasks := []TaskLease{}
	defer {
		for mut task in tasks { task.drop() }
	}
	for kind in [JobKind.proxy_stdin, .proxy_stdout, .proxy_stderr] {
		tasks << host.get().runtime.spawn(Job{ kind: kind, hosts: [host.clone()], paths: paths.clone() })
	}
	ready := host.get().runtime.select_ready(.proxy_connection, 0, []arc.Arc[ChannelOwner]{}, tasks, []ListenerOwner{})!
	index := match ready {
		.first { 0 }
		.second { 1 }
		.third { 2 }
		else { return error('proxy executor returned no completed task') }
	}
	host.get().runtime.task_result(unsafe { &tasks[index] }) or {
		host.get().process.log('error', 'encountered error while forwarding messages: ${err}')
		if !(check_server_running(host.get(), server_pid) or { false }) {
			return ExecuteProxyError{ kind: .server_not_running, detail: 'server exited unexpectedly', exit_code: 90 }
		}
		return ExecuteProxyError{
			kind:   match index {
				0 { .stdin_task }
				1 { .stdout_task }
				else { .stderr_task }
			}
			detail: '${err}'
		}
	}
}

pub fn handle_io(host &Host, reader_input StreamOwner, writer_input StreamOwner, name string) ! {
	mut reader := reader_input
	mut writer := writer_input
	defer {
		reader.drop()
		writer.drop()
	}
	for {
		buffer := host.runtime.read_frame(&reader) or { return error('failed to read message from ${name}: ${err}') }
		host.runtime.write_frame(&writer, buffer) or { return error('failed to write message to ${name}: ${err}') }
		writer.borrow().flush()!
	}
}

fn crash_config(host &Host, binary string, prefix string) CrashConfig {
	return CrashConfig{ session_id: '${host.process.pid()}', version: host.build.version(), binary: binary, channel: host.build.channel_name(), commit: host.build.commit_sha or { 'no_sha' }, file_prefix: path_join(host.paths.temp, prefix) }
}

fn run_proxy_job(job &Job) ! {
	host := job.hosts[0].get()
	match job.kind {
		.proxy_stdin {
			mut stdin := host.runtime.stdio('stdin')!
			stream := host.runtime.connect(job.paths.stdin_socket) or {
				stdin.drop()
				return error('Failed to connect to stdin socket ${job.paths.stdin_socket}: ${err}')
			}
			handle_io(host, stdin, stream, 'stdin')!
		}
		.proxy_stdout {
			mut stdout := host.runtime.stdio('stdout')!
			stream := host.runtime.connect(job.paths.stdout_socket) or {
				stdout.drop()
				return error('Failed to connect to stdout socket ${job.paths.stdout_socket}: ${err}')
			}
			handle_io(host, stream, stdout, 'stdout')!
		}
		.proxy_stderr {
			mut stderr := host.runtime.stdio('stderr')!
			defer { stderr.drop() }
			mut stream := host.runtime.connect(job.paths.stderr_socket) or { return error('Failed to connect to stderr socket ${job.paths.stderr_socket}: ${err}') }
			defer { stream.drop() }
			for {
				bytes := stream.borrow().read(2048) or { return error('reading stderr: ${err}') }
				if bytes.len == 0 { return error('stderr closed') }
				stderr.borrow().write_all(bytes)!
				stderr.borrow().flush()!
			}
		}
		else {}
	}
}
