// SPDX-License-Identifier: GPL-3.0-or-later
module remotessh

import sync.arc

// The connection owns its temp directory, password proxy and master slot on
// every success/error path. Native executor waits run in the host's task/worker;
// readiness polling preserves the source's biased authentication race.
// BEGIN ssh adapted L816
// On non-Windows, check if the user already has an active ControlMaster
// END ssh adapted
// BEGIN ssh adapted L817
// session for this host. If so, reuse it instead of prompting for auth.
// END ssh adapted
// BEGIN ssh adapted L841
// Start the master SSH process, which does not do anything except
// END ssh adapted
// BEGIN ssh adapted L842
// for establish the connection and keep it open, allowing other ssh
// END ssh adapted
// BEGIN ssh adapted L843
// commands to reuse it via a control socket.
// END ssh adapted
pub fn new_connection(host Host, options SshConnectionOptions, known_os KnownOs,
	local_windows bool, release Release) !SshRemoteConnection {
	core := host.core.get()
	borrowed_literal_1 := 'zed-ssh-session'
	info := core.api().create_temp_dir(core.id, &borrowed_literal_1)!
	temp_dir := resource(&host, .temp_dir, info.id)
	reused := if local_windows { Text{} } else { find_existing_control_master(&options, &host) }
	mut master_slot := resource(&host, .master_slot, 0)
	socket := if reused.present {
		host.status('Connecting (reusing session)')
		host.log('info', 'reusing existing ControlMaster, skipping authentication')
		new_socket_posix(options, reused.value.clone())
	} else {
		askpass_info := core.api().create_askpass(core.id)!
		askpass := resource(&host, .askpass, askpass_info.id)
		host.status('Connecting')
		path := '${info.path}/ssh.sock'
		mut process := if local_windows {
			new_master_windows(&host, &askpass_info.script_path, &askpass_info.socket_path,
				options.additional_args(), options.ssh_destination_args())!
		} else {
			new_master_posix(&host, &askpass_info.script_path, options.additional_args(),
				&path, options.ssh_destination_args())!
		}
		wait_connection_race(mut process, &askpass, local_windows)!
		state := core.api().try_status(core.id, process.id)!
		if state.present {
			stderr := core.api().read_stderr(core.id, process.id)!
			return error('failed to connect: ${stderr.trim_space()}')
		}
		next_socket := if local_windows {
			from_session := core.api().askpass_password(core.id, askpass.id)
			password := if from_session.present {
				from_session.clone()
			} else {
				core.api().encrypt_empty_password(core.id)
			}
			if !password.present { return error('Failed to fetch askpass password') }
			new_socket_windows(options, password, &host)!
		} else {
			new_socket_posix(options, path.clone())
		}
		// Adopt the unique child into the native mutex slot only after socket creation
		// succeeds; before this point the local process owner's Drop cancels it.
		slot := core.api().create_master_slot(core.id, process.take_native())
		master_slot = resource(&host, .master_slot, slot)
		// Explicitly transfer the local owner across this expression boundary.
		// The pinned compiler otherwise drops the terminal local after copying it.
		move_socket(next_socket)
	}
	is_windows := if known_os.present {
		known_os.value == .windows
	} else {
		socket.probe_is_windows(&host)
	}
	host.log('info', 'Remote is windows: ${is_windows}')
	environment := if is_windows {
		socket.environment_windows(&host)!
	} else {
		socket.environment_posix(&host)!
	}
	host.log('info', 'Remote shell discovered: ${environment.shell}')
	kind := core.api().shell_kind(&environment.shell, is_windows)
	host.log('info', 'Remote platform discovered: ${environment.platform}')
	host.log('info', 'Remote OS version discovered: ${environment.os_version}')
	home := if is_windows { Text{} } else { socket.home_dir(kind, &host) }
	host.log('info', 'Remote home directory discovered: ${home}')
	style := if environment.platform.os == .windows { PathStyle.windows } else { PathStyle.unix }
	default_shell := if environment.platform.os == .windows {
		environment.shell.clone()
	} else {
		'/bin/sh'
	}
	mut connection := SshRemoteConnection{
		host:                     host
		killed:                   arc.new_atomic(false)
		master_slot:              master_slot
		temp_dir:                 temp_dir
		socket:                   socket
		ssh_platform:             environment.platform
		ssh_os_version:           environment.os_version
		ssh_path_style:           style
		ssh_shell:                environment.shell
		ssh_shell_kind:           kind
		ssh_default_system_shell: default_shell
		ssh_home_dir:             home
	}
	binary := connection.ensure_server_binary(&release)!
	connection.remote_binary_path = text(binary)
	return connection
}

fn move_socket(socket SshSocket) SshSocket { return socket }

pub fn (connection &SshRemoteConnection) start_proxy(identifier string, reconnect bool,
	channels RpcChannels) !ProxyTask {
	return ssh_remote_connection_start_proxy(connection, identifier, reconnect, channels)
}

// BEGIN ssh adapted L649
// TODO: Set the `VARS` environment variables, we do not have `env` on windows
// END ssh adapted
// BEGIN ssh adapted L650
// so this needs a different approach
// END ssh adapted
// BEGIN ssh adapted L685
// IMPORTANT: we kill this process when we drop the task that uses it.
// END ssh adapted
fn ssh_remote_connection_start_proxy(connection &SshRemoteConnection, identifier string, reconnect bool,
	channels RpcChannels) !ProxyTask {
	connection.host.status('Starting proxy')
	if !connection.remote_binary_path.present { return error('Remote binary path not set') }
	core := connection.host.core.get()
	binary := core.api().normalize_path(&connection.remote_binary_path.value, connection.ssh_path_style)
	mut args := []string{}
	program := if connection.ssh_platform.os == .windows {
		// Upstream leaves RUST_LOG/RUST_BACKTRACE/ZED_GENERATE_MINIDUMPS unset on
		// Windows until it gains an equivalent of the POSIX env invocation.
		binary.clone()
	} else {
		for variable in ['RUST_LOG', 'RUST_BACKTRACE', 'ZED_GENERATE_MINIDUMPS'] {
			value := core.api().environment_variable(core.id, &variable)
			if value.present { args << '${variable}=${value.value}' }
		}
		args << binary.clone()
		'env'
	}
	args << ['proxy', '--identifier', identifier]
	if reconnect { args << '--reconnect' }
	mut command := connection.socket.ssh_command(connection.ssh_shell_kind, &program, &args, false, &connection.host)
	command.kill_on_drop = true
	id := core.api().spawn_process(core.id, command) or { return error('failed to spawn remote server: ${err}') }
	child := MasterProcess{ host: connection.host.clone(), id: id }
	// Transfer the complete process owner, including its actual backend/context.
	// A failed RPC start drops it even if the channels belong to another Host.
	// The returned task retains child and channels until completion/cancellation.
	task_id := core.api().start_rpc(core.id, child, channels)!
	return ProxyTask{ resource: resource(&connection.host, .rpc_task, task_id) }
}
