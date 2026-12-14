// SPDX-License-Identifier: GPL-3.0-or-later
module wsltransport

import modules.remote.remotetransport
import modules.foundation.shellutil
import sync.arc

pub fn new_connection(options WslConnectionOptions, delegate arc.Arc[WslResource], mut host Host) !WslRemoteConnection {
	log(mut host, 'info', 'Connecting to WSL distro ${options.distro_name} with user ${options_user_debug(&options)}')
	globals := host.globals()
	mut connection := WslRemoteConnection{ options: options }
	status := 'Detecting WSL environment'
	host.status(delegate.get(), &status)
	connection.login_shell = connection.detect_shell(mut host) or { return error('failed detecting shell: ${err.msg()}') }
	log(mut host, 'info', 'Remote shell discovered: ${connection.login_shell}')
	runtime := shellutil.ShellRuntime{}
	connection.shell_kind = shellutil.new_kind(&connection.login_shell, false, &runtime)
	connection.wsl_interop = connection.detect_has_wsl_interop(mut host) or { false }
	log(mut host, 'info', 'Remote has wsl interop ${if connection.wsl_interop {
		'enabled'
	} else {
		'disabled'
	}}')
	connection.platform = connection.detect_platform(mut host) or { return error('failed detecting platform: ${err.msg()}') }
	log(mut host, 'info', 'Remote platform discovered: ${connection.platform.os_name()} ${connection.platform.arch_name()}')
	connection.os_version = connection.detect_os_version(mut host)
	log(mut host, 'info', 'Remote OS version discovered: ${os_version_debug(&connection)}')
	connection.home_dir = connection.detect_home_dir(mut host)
	log(mut host, 'info', 'Remote home directory discovered: ${home_dir_debug(&connection)}')
	binary := ensure_server_binary(&connection, delegate.get(), &globals, mut host) or { return error('failed ensuring server binary: ${err.msg()}') }
	connection.remote_binary_path = [binary]
	log(mut host, 'debug', 'Detected WSL environment: distro=${connection.options.distro_name}, shell=${connection.login_shell}, platform=${connection.platform.os_name()}/${connection.platform.arch_name()}, os_version=${os_version_debug(&connection)}, home=${home_dir_debug(&connection)}, interop=${connection.wsl_interop}, binary=${connection.remote_binary_path[0].get().text()}')
	return connection
}

fn options_user_debug(options &WslConnectionOptions) string {
	if text := options.user { return 'Some("${text}")' }
	return 'None'
}

fn os_version_debug(connection &WslRemoteConnection) string {
	if text := connection.os_version { return 'Some("${text}")' }
	return 'None'
}

fn home_dir_debug(connection &WslRemoteConnection) string {
	if text := connection.home_dir { return 'Some("${text}")' }
	return 'None'
}

pub fn (connection &WslRemoteConnection) detect_platform(mut host Host) !remotetransport.Platform {
	uname := 'uname'
	program := connection.shell_kind.prepend_command_prefix(&uname).to_string()
	args := ['-sm']
	output := connection.run_wsl_command_with_output(&program, &args, mut host)!
	return remotetransport.parse_platform(&output)!
}

/// Best-effort detection of the remote OS version for telemetry. Failures
/// result in `None` rather than failing the connection.
pub fn (connection &WslRemoteConnection) detect_os_version(mut host Host) ?string {
	command := remotetransport.os_version_command(connection.platform.os)
	program := connection.shell_kind.prepend_command_prefix(&command.program).to_string()
	output := connection.run_wsl_command_with_output(&program, &command.args, mut host) or {
		log(mut host, 'warn', 'Failed to determine remote OS version: ${err.msg()}')
		return none
	}
	return remotetransport.parse_os_version(connection.platform.os, &output)
}

pub fn (connection &WslRemoteConnection) detect_home_dir(mut host Host) ?string {
	program := connection.shell_kind.prepend_command_prefix(&remotetransport.home_dir_program).to_string()
	output := connection.run_wsl_command_with_output(&program, &remotetransport.home_dir_args, mut host) or {
		log(mut host, 'warn', 'Failed to determine remote home directory: ${err.msg()}')
		return none
	}
	if home := remotetransport.parse_home_dir(&output) { return home }
	log(mut host, 'warn', 'Failed to parse remote home directory from ${output}')
	return none
}

pub fn (connection &WslRemoteConnection) detect_shell(mut host Host) !string {
	fallback := 'sh'
	args := ['-c', 'echo \$SHELL']
	output := connection.run_wsl_command_with_output(&fallback, &args, mut host) or {
		log(mut host, 'error', 'Failed to detect remote shell: ${err.msg()}')
		return fallback.clone()
	}
	return remotetransport.parse_shell(&output, &fallback)
}

pub fn (connection &WslRemoteConnection) detect_has_wsl_interop(mut host Host) !bool {
	program := 'cat'
	args := ['/proc/sys/fs/binfmt_misc/WSLInterop']
	first := connection.run_wsl_command_with_output(&program, &args, mut host) or {
		first_error := err.msg()
		fallback := ['/proc/sys/fs/binfmt_misc/WSLInterop-late']
		second := connection.run_wsl_command_with_output(&program, &fallback, mut host) or {
			log(mut host, 'error', 'Failed to detect wsl interop: ${first_error}; ${err.msg()}')
			return err
		}
		return second.contains('enabled')
	}
	return first.contains('enabled')
}

pub fn (connection &WslRemoteConnection) windows_path_to_wsl_path(source &string, mut host Host) !string {
	return windows_path_to_wsl_path_impl(&connection.options, source, mut host)!
}

pub fn (connection &WslRemoteConnection) run_wsl_command_with_output(program &string, args &[]string, mut host Host) !string {
	return run_output_task(run_wsl_command_with_output_impl(&connection.options, program, args), mut host)!
}

pub fn (connection &WslRemoteConnection) run_wsl_command(program &string, args &[]string, mut host Host) ! {
	output := run_wsl_command_impl(wsl_command_impl(&connection.options, program, args, false), mut host)!
	_ = output.len
}

pub fn (connection &WslRemoteConnection) kill() ! { _ = connection.options.distro_name.len }

pub fn (connection &WslRemoteConnection) has_been_killed() bool {
	_ = connection.options.distro_name.len
	return false
}

pub fn (connection &WslRemoteConnection) shares_network_interface() bool {
	_ = connection.options.distro_name.len
	return true
}

pub fn (connection &WslRemoteConnection) connection_options() RemoteConnectionOptions {
	return RemoteConnectionOptions{ options: connection.options.clone() }
}

pub fn (connection &WslRemoteConnection) path_style() PathStyle {
	_ = connection.options.distro_name.len
	return .unix
}

pub fn (connection &WslRemoteConnection) remote_platform() remotetransport.Platform {
	return connection.platform
}

pub fn (connection &WslRemoteConnection) remote_os_version() ?string {
	return clone_optional(connection.os_version)
}

pub fn (connection &WslRemoteConnection) shell() string { return connection.login_shell.clone() }

pub fn (connection &WslRemoteConnection) default_system_shell() string {
	return connection.system_shell.clone()
}

pub fn (connection &WslRemoteConnection) has_wsl_interop() bool { return connection.wsl_interop }
