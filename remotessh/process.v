// SPDX-License-Identifier: GPL-3.0-or-later
module remotessh

pub fn new_master_posix(host &Host, askpass_script &string, additional []string,
	socket_path &string, destination []string) !MasterProcess {
	mut args := additional.clone()
	args << ['-N', '-o', 'ControlPersist=no', '-o', 'ControlMaster=yes', '-o',
		'ControlPath=${*socket_path}']
	args << destination.clone()
	command := CommandTemplate{
		program:      'ssh'
		args:         args
		env:          {
			'SSH_ASKPASS_REQUIRE': 'force'
			'SSH_ASKPASS':         askpass_script.clone()
		}
		stdin:        .null_io
		stdout:       .piped
		stderr:       .piped
		kill_on_drop: true
	}
	core := host.core.get()
	id := core.api().spawn_process(core.id, command)!
	return MasterProcess{ host: host.clone(), id: id }
}

// BEGIN ssh adapted L363
// On Windows, `ControlMaster` and `ControlPath` are not supported:
// END ssh adapted
// BEGIN ssh adapted L364
// https://github.com/PowerShell/Win32-OpenSSH/issues/405
// END ssh adapted
// BEGIN ssh adapted L365
// https://github.com/PowerShell/Win32-OpenSSH/wiki/Project-Scope
// END ssh adapted
// BEGIN ssh adapted L366
// Continue the explanation below.
// END ssh adapted
// BEGIN ssh adapted L367
// Using an ugly workaround to detect connection establishment
// END ssh adapted
// BEGIN ssh adapted L368
// -N doesn't work with JumpHosts as windows openssh never closes stdin in that case
// END ssh adapted
pub fn new_master_windows(host &Host, askpass_script &string, askpass_socket &string,
	additional []string, destination []string) !MasterProcess {
	mut args := additional.clone()
	args << '-t'
	args << destination.clone()
	args << "echo '${connection_established_magic}'; exec \$0"
	command := CommandTemplate{
		program:      'ssh'
		args:         args
		env:          {
			'SSH_ASKPASS_REQUIRE': 'force'
			'SSH_ASKPASS':         askpass_script.clone()
			'ZED_ASKPASS_SOCKET':  askpass_socket.clone()
		}
		stdin:        .null_io
		stdout:       .piped
		stderr:       .piped
		kill_on_drop: true
	}
	core := host.core.get()
	id := core.api().spawn_process(core.id, command)!
	return MasterProcess{ host: host.clone(), id: id }
}

struct ConnectionWait {
	windows bool
mut:
	started bool
	line    string
}

// Consume the captured stdout reader once. POSIX detects connection by EOF;
// Windows checks complete lines for the marker, including a final partial line.
fn (mut wait ConnectionWait) poll(mut process MasterProcess) !bool {
	return connection_wait_poll(mut wait, mut process)
}

fn connection_wait_poll(mut wait ConnectionWait, mut process MasterProcess) !bool {
	core := process.host.core.get()
	if !wait.started {
		core.api().take_stdout(core.id, process.id) or { return error('ssh process stdout capture failed: ${err}') }
		wait.started = true
	}
	poll := core.api().poll_stdout(core.id, process.id)!
	if poll.state == .pending { return false }
	if !wait.windows { return poll.state == .eof }
	if poll.state == .bytes { wait.line += poll.data }
	for {
		if index := wait.line.index('\n') {
			line := wait.line[..index + 1].clone()
			wait.line = wait.line[index + 1..].clone()
			if line.contains(connection_established_magic) { return true }
		} else {
			break
		}
	}
	if poll.state == .eof {
		if wait.line.len > 0 && wait.line.contains(connection_established_magic) { return true }
		return error('ssh process exited before connection established')
	}
	return false
}

pub fn (mut process MasterProcess) wait_connected_posix() ! {
	master_process_wait_connected_posix(mut process)!
}

fn master_process_wait_connected_posix(mut process MasterProcess) ! {
	mut wait := ConnectionWait{}
	core := process.host.core.get()
	for {
		if wait.poll(mut process)! { return }
		core.api().wait_readiness(core.id, process.id, 0)!
	}
}

pub fn (mut process MasterProcess) wait_connected_windows() ! {
	master_process_wait_connected_windows(mut process)!
}

fn master_process_wait_connected_windows(mut process MasterProcess) ! {
	mut wait := ConnectionWait{ windows: true }
	core := process.host.core.get()
	for {
		if wait.poll(mut process)! { return }
		core.api().wait_readiness(core.id, process.id, 0)!
	}
}

pub fn (process &'a MasterProcess) as_ref['a]() &'a MasterProcess { return process }

pub fn (mut process MasterProcess) as_mut() &MasterProcess { return &process }

// BEGIN ssh adapted L42
// How long to wait for SSH to connect when no askpass prompt has opened.
// END ssh adapted
fn wait_connection_race(mut process MasterProcess, askpass &Resource, windows bool) ! {
	core := process.host.core.get()
	mut wait := ConnectionWait{ windows: windows }
	for {
		// Match select_biased: askpass cancellation/timeout wins when both are ready.
		match core.api().poll_askpass(core.id, askpass.id, ssh_connection_prompt_timeout_ms) {
			.cancelled {
				core.api().kill_process(core.id, process.id) or {}
				return error('Failed to connect to host: SSH connection canceled')
			}
			.timed_out { return error('Failed to connect to host: connecting to host timed out') }
			.pending {}
		}
		// The Rust select arm discards wait_connected's Result; try_status below is
		// still the authoritative post-connection process-failure check.
		connected := wait.poll(mut process) or { return }
		if connected { return }
		core.api().wait_readiness(core.id, process.id, askpass.id)!
	}
}

// BEGIN ssh adapted L723
// Check if the user already has an active SSH ControlMaster session for the
// END ssh adapted
// BEGIN ssh adapted L724
// given destination. See: https://github.com/zed-industries/zed/issues/45271
// END ssh adapted
// BEGIN ssh adapted L731
// Use `ssh -G` to resolve the user's effective SSH config for this host.
// END ssh adapted
// BEGIN ssh adapted L732
// This expands ControlPath tokens (%h, %p, %r, %C, etc.) into actual paths.
// END ssh adapted
// BEGIN ssh adapted L768
// Verify the master is actually alive by sending a control command.
// END ssh adapted
pub fn find_existing_control_master(options &SshConnectionOptions, host &Host) Text {
	core := host.core.get()
	additional := options.additional_args()
	destination := options.ssh_destination_args()
	mut args := additional.clone()
	args << '-G'
	args << destination.clone()
	command := CommandTemplate{ program: 'ssh', args: args, stdin: .null_io, stdout: .piped, stderr: .null_io }
	output := core.api().execute(core.id, &command, &CommandInput{}) or {
		host.log('debug', 'failed to run ssh -G: ${err}')
		return Text{}
	}
	if output.status != 0 {
		host.log('debug', 'ssh -G failed for ${options.connection_string()}, skipping ControlMaster reuse')
		return Text{}
	}
	mut control_path := Text{}
	for line in output.stdout.split_into_lines() {
		if line.starts_with('controlpath ') {
			path := line['controlpath '.len..].trim_space()
			if path.len > 0 && path != 'none' {
				control_path = text(path.clone())
				break
			}
		}
	}
	if !control_path.present { return Text{} }
	mut check_args := additional.clone()
	check_args << ['-O', 'check', '-o', 'ControlPath=${control_path.value}']
	check_args << destination.clone()
	check_command := CommandTemplate{ program: 'ssh', args: check_args, stdin: .null_io, stdout: .null_io, stderr: .null_io }
	check := core.api().execute(core.id, &check_command, &CommandInput{}) or {
		host.log('debug', 'failed to run ssh -O check: ${err}')
		return Text{}
	}
	if check.status == 0 {
		host.log('info', 'reusing existing SSH ControlMaster at ${control_path.value}')
		return control_path
	}
	host.log('debug', 'ControlMaster socket at ${control_path.value} is not alive, creating new connection')
	return Text{}
}

pub fn new_socket_posix(options SshConnectionOptions, socket_path string) SshSocket {
	return SshSocket{ connection_options: options, socket_path: socket_path }
}

// BEGIN ssh adapted L178
// Extra environment variables needed for the ssh process
// END ssh adapted
pub fn new_socket_windows(options SshConnectionOptions, encrypted_password Text, host &Host) !SshSocket {
	core := host.core.get()
	info := core.api().create_password_proxy(core.id, encrypted_password)!
	return SshSocket{
		connection_options: options
		local_windows:      true
		envs:               {
			'SSH_ASKPASS_REQUIRE': 'force'
			'SSH_ASKPASS':         info.script_path.clone()
			'ZED_ASKPASS_SOCKET':  info.socket_path.clone()
		}
		proxy:              resource(host, .password_proxy, info.id)
	}
}

pub fn (connection &SshRemoteConnection) kill() ! {
	ssh_remote_connection_kill(connection)!
}

// BEGIN ssh adapted L48
// Whether `kill()` has been called. Separate from the master-process slot because
// END ssh adapted
// BEGIN ssh adapted L49
// reused ControlMaster sessions start with the master-process slot as an empty optional value.
// END ssh adapted
fn ssh_remote_connection_kill(connection &SshRemoteConnection) ! {
	connection.killed.store(true)
	core := connection.host.core.get()
	// The adapter implements Mutex<Option<Child>>::take atomically. A reused
	// external ControlMaster has an empty slot and is never terminated here.
	if connection.master_slot.id == 0 {
		connection.host.log('debug', 'no master process to kill (external ControlMaster session)')
		return
	}
	id := core.api().take_master(core.id, connection.master_slot.id)
	if id == 0 {
		connection.host.log('debug', 'no master process to kill (external ControlMaster session)')
		return
	}
	process := MasterProcess{ host: connection.host.clone(), id: id }
	core.api().kill_process(core.id, process.id) or {}
	core.api().wait_status(core.id, process.id)!
}

pub fn (connection &SshRemoteConnection) has_been_killed() bool { return connection.killed.load() }

pub fn (connection &SshRemoteConnection) connection_options() SshConnectionOptions {
	return connection.socket.connection_options.clone()
}

pub fn (connection &SshRemoteConnection) shell() string { return connection.ssh_shell.clone() }

pub fn (connection &SshRemoteConnection) default_system_shell() string {
	return connection.ssh_default_system_shell.clone()
}

pub fn (connection &SshRemoteConnection) path_style() PathStyle { return connection.ssh_path_style }

pub fn (connection &SshRemoteConnection) remote_platform() RemotePlatform {
	return connection.ssh_platform
}

pub fn (connection &SshRemoteConnection) remote_os_version() Text {
	return connection.ssh_os_version.clone()
}

pub fn (connection &SshRemoteConnection) has_wsl_interop() bool { return false }
