// SPDX-License-Identifier: GPL-3.0-or-later
module wsltransport

import modules.remote.remotecommand
import modules.foundation.shellbuilder
import modules.foundation.shellutil
import sync.arc
import modules.foundation.utilpaths

fn wsl_shell_command(options &WslConnectionOptions, shell &string, exec string, directory string) CommandTemplate {
	configured_shell := shellutil.program_shell(shell.clone())
	runtime := shellutil.ShellRuntime{}
	builder := shellbuilder.new(&configured_shell, false, &runtime)
	empty := []string{}
	built := builder.build(shellbuilder.owned_command(exec), &empty)
	mut args := ['--distribution', options.distro_name.clone()]
	if user := options.user { args << ['--user', user.clone()] }
	args << ['--cd', directory, '--', built.program.clone()]
	args << built.args.clone()
	return CommandTemplate{ program: 'wsl.exe', args: args }
}

fn unix_directory(value &string) string {
	path := utilpaths.remote_path_new(value.clone(), .unix)
	return utilpaths.remote_path_display(&path)
}

pub fn (connection &WslRemoteConnection) build_command(input CommandInput, args &[]string, env &map[string]string) !CommandTemplate {
	return build_command(connection, input, args, env)!
}

pub fn build_command(connection &WslRemoteConnection, input CommandInput, args &[]string, env &map[string]string) !CommandTemplate {
	if input.port_forward != none {
		return error('WSL shares the network interface with the host system')
	}
	assert input.program.values.len <= 1 && input.working_dir.values.len <= 1
	directory := if input.working_dir.values.len > 0 {
		unix_directory(&input.working_dir.values[0])
	} else {
		'~'.to_owned()
	}
	mut exec := 'exec env '
	for key, value in *env {
		assignment := '${key}=${value}'
		quoted := connection.shell_kind.try_quote(&assignment) or { return error('shell quoting') }
		exec += quoted.to_string() + ' '
	}
	if input.program.values.len > 0 {
		program := &input.program.values[0]
		quoted := connection.shell_kind.try_quote_prefix_aware(program) or { return error('shell quoting') }
		exec += quoted.to_string()
		for arg in *args {
			quoted_arg := connection.shell_kind.try_quote(&arg) or { return error('shell quoting') }
			exec += ' ' + quoted_arg.to_string()
		}
	} else {
		exec += '${connection.login_shell} -l'
	}
	return wsl_shell_command(&connection.options, &connection.login_shell, exec, directory)
}

pub fn (connection &WslRemoteConnection) build_stdio_command(input RemoteCommand, mut host Host) !StdioCommand {
	return build_stdio_command(connection, input, mut host)!
}

pub fn build_stdio_command(connection &WslRemoteConnection, input RemoteCommand, mut _ Host) !StdioCommand {
	if connection.remote_binary_path.len == 0 { return error('Remote binary path not set') }
	directory := command_startup_directory(&input)
	// WSL receives the working directory separately through --cd.
	mut command := remotecommand.RemoteCommand{
		program: input.program
		args: input.args
		env: input.env
	}
	command.retain_valid_env()
	binary := connection.remote_binary_path[0].get().text()
	exec := remotecommand.home_stdio_launcher_command(connection.shell_kind, clone_optional(connection.home_dir), &binary)!
	template := wsl_shell_command(&connection.options, &connection.login_shell, exec, directory)
	return StdioCommand{ template: template, payload: command.encode()! }
}

fn command_startup_directory(command &RemoteCommand) string {
	if directory := command.working_dir { return unix_directory(&directory) }
	return '~'.to_owned()
}

pub fn (connection &WslRemoteConnection) build_forward_ports_command(forwards []PortForward) !CommandTemplate {
	return build_forward_ports_command(connection, forwards)!
}

pub fn build_forward_ports_command(connection &WslRemoteConnection, forwards []PortForward) !CommandTemplate {
	_ = connection.options.distro_name.len
	_ = forwards.len
	return error('WSL shares a network interface with the host')
}

pub fn (connection &WslRemoteConnection) start_proxy(identifier string, reconnect bool, channels RpcChannels, delegate arc.Arc[WslResource], mut host Host) ProxyTask {
	return start_proxy(connection, identifier, reconnect, channels, delegate, mut host)
}

pub fn start_proxy(connection &WslRemoteConnection, identifier string, reconnect bool, channels RpcChannels, delegate arc.Arc[WslResource], mut host Host) ProxyTask {
	status := 'Starting proxy'
	host.status(delegate.get(), &status)
	if connection.remote_binary_path.len == 0 {
		return ProxyTask{ failure: 'Remote binary path not set' }
	}
	mut argv := []string{}
	for name in ['RUST_LOG', 'RUST_BACKTRACE', 'ZED_GENERATE_MINIDUMPS'] {
		if value := host.environment(&name) {
			// We don't quote the value here as it seems excessive and may result in invalid envs for the
			// proxy server. For example, `RUST_LOG='debug'` will result in a warning "invalid logging spec 'debug'', ignoring it"
			// in the proxy server. Therefore, we pass the env vars as is.
			argv << '${name}=${value}'
		}
	}
	argv << connection.remote_binary_path[0].get().text()
	argv << ['proxy', '--identifier', identifier]
	if reconnect { argv << '--reconnect' }
	program := 'env'
	mut command := wsl_command_impl(&connection.options, &program, &argv, true)
	command.kill_on_drop = true
	child := host.spawn_process(&command) or { return ProxyTask{ failure: 'failed to spawn remote server: ${err.msg()}' } }
	return ProxyTask{ pending: [host.spawn_rpc_stdio(child, channels)] }
}

pub fn (connection &WslRemoteConnection) upload_directory(source string, destination utilpaths.RemotePathBuf, mut host Host) TaskHandle {
	return upload_directory(connection, source, destination, mut host)
}

pub fn upload_directory(connection &WslRemoteConnection, source string, destination utilpaths.RemotePathBuf, mut host Host) TaskHandle {
	task := DirectoryTask{ options: connection.options.clone(), source: source, destination: utilpaths.remote_path_display(&destination) }
	return host.spawn_directory(task)
}

pub fn run_directory_upload(task DirectoryTask, mut host Host) ! {
	source := windows_path_to_wsl_path_impl(&task.options, &task.source, mut host)!
	program := 'cp'
	args := ['-r', source, task.destination.clone()]
	mut command := wsl_command_impl(&task.options, &program, &args, true)
	command.kill_on_drop = true
	output := run_wsl_command_impl(command, mut host) or { return error('failed to upload directory ${task.source} -> ${task.destination}: ${err.msg()}') }
	_ = output.len
}

pub fn wait_directory(task TaskHandle, mut host Host) ! { host.await_directory(&task.owner)! }
