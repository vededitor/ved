// SPDX-License-Identifier: GPL-3.0-or-later
module remotessh

import encoding.base64
import encoding.utf16

pub struct CommandRequest implements IClone {
pub:
	program     Text
	args        []string
	env         map[string]string
	working_dir Text
	forward     PortForward
	interactive Interactive
}

fn sequential(shell ShellKind) string { return if shell == .cmd { '&' } else { ';' } }

fn sequential_and(shell ShellKind) string {
	return if shell in [.powershell, .nushell, .elvish] { ';' } else { '&&' }
}

fn shell_args(shell ShellKind, script string) []string {
	if shell in [.powershell, .pwsh] { return ['-C', script] }
	if shell == .cmd { return ['/S', '/C', '"${script}"'] }
	return ['-c', script]
}

pub fn encode_powershell(script &string) string {
	units := utf16.encode(script.clone())
	mut bytes := []u8{cap: units.len * 2}
	for unit in units {
		bytes << u8(unit & 255)
		bytes << u8(unit >> 8)
	}
	return base64.encode(bytes)
}

// BEGIN ssh adapted L2151
// For paths starting with ~/, we need $HOME to expand, but the remainder
// END ssh adapted
// BEGIN ssh adapted L2152
// must be properly quoted to prevent command injection.
// END ssh adapted
// BEGIN ssh adapted L2153
// Pattern: cd "$HOME"/'quoted/remainder' - $HOME expands, rest is single-quoted
// END ssh adapted
pub fn posix_working_dir_prefix(working_dir Text, style PathStyle, shell ShellKind, support &Host) !string {
	core := support.core.get()
	if working_dir.present {
		directory := core.api().normalize_path(&working_dir.value, style)
		if directory.starts_with('~/') {
			mut remainder := directory.clone()
			for remainder.starts_with('~/') { remainder = remainder[2..].clone() }
			rest := Text{ present: remainder.len > 0, value: remainder }
			home_path := core.api().home_relative(shell, &rest)!
			return 'cd ${home_path} ${sequential_and(shell)} '
		}
		quoted := core.api().quote(shell, &directory)!
		return 'cd ${quoted} ${sequential_and(shell)} '
	}
	return 'cd ${sequential_and(shell)} '
}

// BEGIN ssh adapted L2204
// LogLevel=ERROR suppresses the "Connection to ... closed." message while
// END ssh adapted
// BEGIN ssh adapted L2205
// preserving SSH errors.
// END ssh adapted
// BEGIN ssh adapted L2208
// -t forces pseudo-TTY allocation (for interactive use)
// END ssh adapted
// BEGIN ssh adapted L2210
// -T disables pseudo-TTY allocation (for non-interactive piped stdio)
// END ssh adapted
// BEGIN ssh adapted L2213
// The destination must come after all options but before the command
// END ssh adapted
pub fn ssh_command_template(options []string, forward PortForward, interactive Interactive,
	destination []string, exec string, env map[string]string) CommandTemplate {
	mut args := options.clone()
	if forward.present {
		args << '-L'
		args << '${forward.local_port}:${bracket_ipv6(&forward.host)}:${forward.remote_port}'
	}
	// Preserve errors while hiding the benign connection-closed message.
	args << ['-o', 'LogLevel=ERROR']
	args << if interactive == .yes { '-t' } else { '-T' }
	args << destination.clone()
	args << exec
	return CommandTemplate{ program: 'ssh', args: args, env: env }
}

pub fn build_command_posix(input CommandRequest, ssh_env map[string]string, style PathStyle,
	shell &string, kind ShellKind, options []string, destination []string, support &Host) !CommandTemplate {
	core := support.core.get()
	mut exec := posix_working_dir_prefix(input.working_dir.clone(), style, kind, support)!
	exec += 'exec env '
	for key, value in input.env {
		assignment := '${key}=${value}'
		quoted := core.api().quote(kind, &assignment)!
		exec += '${quoted} '
	}
	if input.program.present {
		exec += core.api().quote_program(kind, &input.program.value)!
		for arg in input.args { exec += ' ${core.api().quote(kind, &arg)!}' }
	} else {
		exec += '${*shell} -l'
	}
	return ssh_command_template(options, input.forward.clone(), input.interactive, destination, exec, ssh_env)
}

// BEGIN ssh adapted L2257
// Windows OpenSSH has an 8K character limit for command lines. Sending a lot of environment variables easily puts us over the limit.
// END ssh adapted
// BEGIN ssh adapted L2258
// Until we have a better solution for this, we just won't set environment variables for now.
// END ssh adapted
// BEGIN ssh adapted L2259
// The disabled V equivalent would iterate: for key, value in input.env {
// END ssh adapted
// BEGIN ssh adapted L2260
//     assignment := key + "=" + value
// END ssh adapted
// BEGIN ssh adapted L2261
//     // Write an environment assignment to the PowerShell command.
// END ssh adapted
// BEGIN ssh adapted L2262
//     // Prefix its variable with $env: and quote its value.
// END ssh adapted
// BEGIN ssh adapted L2263
//     // Keep the original environment key.
// END ssh adapted
// BEGIN ssh adapted L2264
//     // Use NativeApi.quote(.powershell, &value) for the value.
// END ssh adapted
// BEGIN ssh adapted L2265
//     // Separate assignments with sequential_and(.powershell).
// END ssh adapted
// BEGIN ssh adapted L2266
//     // Propagate any quoting error before command construction.
// END ssh adapted
// BEGIN ssh adapted L2267
// } // Keep this block disabled until the Windows command-length limit is addressed.
// END ssh adapted
// BEGIN ssh adapted L2282
// Launch an interactive shell session
// END ssh adapted
// BEGIN ssh adapted L2299
// LogLevel=ERROR suppresses the "Connection to ... closed." message while
// END ssh adapted
// BEGIN ssh adapted L2300
// preserving SSH errors.
// END ssh adapted
// BEGIN ssh adapted L2303
// -t forces pseudo-TTY allocation (for interactive use)
// END ssh adapted
// BEGIN ssh adapted L2305
// -T disables pseudo-TTY allocation (for non-interactive piped stdio)
// END ssh adapted
// BEGIN ssh adapted L2309
// The destination must come after all options but before the command
// END ssh adapted
// BEGIN ssh adapted L2312
// Windows OpenSSH server incorrectly escapes the command string when the PTY is used.
// END ssh adapted
// BEGIN ssh adapted L2313
// The simplest way to work around this is to use a base64 encoded command, which doesn't require escaping.
// END ssh adapted
// BEGIN ssh adapted L2318
// Windows OpenSSH server automatically quotes the command for `ssh -T` (non-PTY),
// END ssh adapted
// BEGIN ssh adapted L2319
// but leaves it unquoted for `ssh -t` (PTY).
// END ssh adapted
// BEGIN ssh adapted L2320
// Related issue: https://github.com/PowerShell/Win32-OpenSSH/issues/2478
// END ssh adapted
pub fn build_command_windows(input CommandRequest, ssh_env map[string]string, style PathStyle,
	shell &string, options []string, destination []string, support &Host) !CommandTemplate {
	core := support.core.get()
	kind := ShellKind.powershell
	mut exec := ''
	if input.working_dir.present {
		directory := core.api().normalize_path(&input.working_dir.value, style)
		exec += 'Set-Location -Path ${core.api().quote(kind, &directory)!} ${sequential_and(kind)} '
	}
	// Windows OpenSSH limits command lines to 8K. Keep environment assignments
	// disabled exactly as upstream; input.env is intentionally not applied here.
	if input.program.present {
		prefixed := core.api().prepend_program(kind, &input.program.value)
		exec += core.api().quote_program(kind, &prefixed)!
		for arg in input.args { exec += ' ${core.api().quote(kind, &arg)!}' }
	} else {
		exec += *shell
	}
	encoded := encode_powershell(&exec)
	command := if input.interactive == .yes {
		'"powershell.exe -E ${encoded}"'
	} else {
		'powershell.exe -E ${encoded}'
	}
	// Only PTY mode needs the outer quotes; non-PTY OpenSSH adds them itself.
	return ssh_command_template(options, input.forward.clone(), input.interactive, destination, command, ssh_env)
}

pub fn (connection &SshRemoteConnection) build_command(input CommandRequest) !CommandTemplate {
	return ssh_remote_connection_build_command(connection, input)
}

fn ssh_remote_connection_build_command(connection &SshRemoteConnection, input CommandRequest) !CommandTemplate {
	if connection.ssh_platform.os == .windows {
		return build_command_windows(input, connection.socket.envs.clone(), connection.ssh_path_style,
			&connection.ssh_shell, connection.socket.ssh_command_options(),
			connection.socket.connection_options.ssh_destination_args(), &connection.host)
	}
	return build_command_posix(input, connection.socket.envs.clone(), connection.ssh_path_style,
		&connection.ssh_shell, connection.ssh_shell_kind, connection.socket.ssh_command_options(),
		connection.socket.connection_options.ssh_destination_args(), &connection.host)
}

pub struct StdioCommand {
pub:
	template CommandTemplate
	input    []u8
}

pub fn (connection &SshRemoteConnection) build_stdio_command(input RemoteCommand) !StdioCommand {
	return ssh_remote_connection_build_stdio_command(connection, input)
}

fn ssh_remote_connection_build_stdio_command(connection &SshRemoteConnection, input RemoteCommand) !StdioCommand {
	mut command := input
	if connection.ssh_platform.os == .windows {
		template := connection.build_command(CommandRequest{
			program:     text(command.program.clone())
			args:        command.args.clone()
			working_dir: command.working_dir.clone()
			interactive: .no
		})!
		return StdioCommand{ template: template }
	}
	if !connection.remote_binary_path.present { return error('Remote binary path not set') }
	core := connection.host.core.get()
	core.api().retain_valid_env(mut command)
	directory := command.working_dir.clone()
	command.working_dir = Text{}
	mut exec := posix_working_dir_prefix(directory, connection.ssh_path_style, connection.ssh_shell_kind, &connection.host)!
	exec += core.api().stdio_launcher(connection.ssh_shell_kind, &connection.ssh_home_dir, &connection.remote_binary_path.value)!
	template := ssh_command_template(connection.socket.ssh_command_options(), PortForward{}, .no,
		connection.socket.connection_options.ssh_destination_args(), exec, connection.socket.envs.clone())
	encoded := core.api().encode_command(&command)!
	return StdioCommand{ template: template, input: encoded }
}

pub fn (connection &SshRemoteConnection) build_forward_ports_command(forwards []PortForward) CommandTemplate {
	return ssh_remote_connection_build_forward_ports_command(connection, forwards)
}

fn ssh_remote_connection_build_forward_ports_command(connection &SshRemoteConnection, forwards []PortForward) CommandTemplate {
	mut args := connection.socket.ssh_command_options()
	args << '-N'
	for forward in forwards {
		args << '-L'
		args << '${forward.local_port}:${bracket_ipv6(&forward.host)}:${forward.remote_port}'
	}
	args << connection.socket.connection_options.ssh_destination_args()
	return CommandTemplate{ program: 'ssh', args: args }
}

pub fn (socket &SshSocket) ssh_options(mut command CommandTemplate,
	include_port_forwards bool, deny_args &[]string) &CommandTemplate {
	return ssh_socket_ssh_options(socket, mut command, include_port_forwards, deny_args)
}

// BEGIN ssh adapted L1600
// draining all arguments that are explicitly denied
// END ssh adapted
fn ssh_socket_ssh_options(socket &SshSocket, mut command CommandTemplate,
	include_port_forwards bool, deny_args &[]string) &CommandTemplate {
	args := if include_port_forwards {
		socket.connection_options.additional_args()
	} else {
		socket.connection_options.additional_args_for_scp()
	}
	command.stdin = .piped
	command.stdout = .piped
	command.stderr = .piped
	for arg in args { if arg !in *deny_args { command.args << arg.clone() } }
	if socket.local_windows {
		command.env = socket.envs.clone()
	} else {
		command.args << ['-o', 'ControlMaster=no', '-o', 'ControlPath=${socket.socket_path}']
	}
	return &command
}

pub fn (socket &SshSocket) ssh_command_options() []string {
	return ssh_socket_ssh_command_options(socket)
}

// BEGIN ssh adapted L1622
// Returns the SSH command-line options (without the destination) for building commands.
// END ssh adapted
// BEGIN ssh adapted L1623
// On Linux, this includes the ControlPath option to reuse the existing connection.
// END ssh adapted
// BEGIN ssh adapted L1624
// Note: The destination must be added separately after all options to ensure proper
// END ssh adapted
// BEGIN ssh adapted L1625
// SSH command structure: ssh [options] destination [command]
// END ssh adapted
fn ssh_socket_ssh_command_options(socket &SshSocket) []string {
	mut args := socket.connection_options.additional_args()
	if !socket.local_windows {
		args << ['-o', 'ControlMaster=no', '-o', 'ControlPath=${socket.socket_path}']
	}
	return args
}

pub fn (socket &SshSocket) ssh_command(shell ShellKind, program &string, args &[]string,
	allow_pseudo_tty bool, support &Host) CommandTemplate {
	return ssh_socket_ssh_command(socket, shell, program, args, allow_pseudo_tty, support)
}

// BEGIN ssh adapted L1532
// :WARNING: ssh unquotes arguments when executing on the remote :WARNING:
// END ssh adapted
// BEGIN ssh adapted L1533
// e.g. $ ssh host sh -c 'ls -l' is equivalent to $ ssh host sh -c ls -l
// END ssh adapted
// BEGIN ssh adapted L1534
// and passes -l as an argument to sh, not to ls.
// END ssh adapted
// BEGIN ssh adapted L1535
// Furthermore, some setups (e.g. Coder) will change directory when SSH'ing
// END ssh adapted
// BEGIN ssh adapted L1536
// into a machine. You must use `cd` to get back to $HOME.
// END ssh adapted
// BEGIN ssh adapted L1537
// You need to do it like this: $ ssh host "cd; sh -c 'ls -l /tmp'"
// END ssh adapted
// BEGIN ssh adapted L1552
// We're trying to work with: sh, bash, zsh, fish, tcsh, ...?
// END ssh adapted
// BEGIN ssh adapted L1561
// 'cd' prints the current directory in CMD
// END ssh adapted
fn ssh_socket_ssh_command(socket &SshSocket, shell ShellKind, program &string, args &[]string,
	allow_pseudo_tty bool, support &Host) CommandTemplate {
	core := support.core.get()
	prefixed := core.api().prepend_program(shell, program)
	mut to_run := core.api().quote_program(shell, &prefixed) or { panic('shell quoting: ${err}') }
	for arg in *args {
		$if !prod {
			assert !arg.contains('\n'), 'multiline arguments do not work in all shells'
		}
		quoted := core.api().quote(shell, &arg) or { panic('shell quoting: ${err}') }
		to_run += ' ${quoted}'
	}
	if shell != .cmd { to_run = 'cd${sequential(shell)} ${to_run}' }
	mut command := CommandTemplate{ program: 'ssh' }
	deny := []string{}
	socket.ssh_options(mut command, true, &deny)
	if !allow_pseudo_tty { command.args << '-T' }
	command.args << socket.connection_options.ssh_destination_args()
	command.args << to_run
	support.log('debug', 'ssh ${command}')
	return command
}

pub fn (connection &SshRemoteConnection) build_scp_command(source &string, destination &string,
	additional &[]string) CommandTemplate {
	return ssh_remote_connection_build_scp_command(connection, source, destination, additional)
}

// BEGIN ssh adapted L1386
// These arguments exist for `ssh` but don't exist / don't have the same semantic for `scp`.
// END ssh adapted
// BEGIN ssh adapted L1402
// scp and sftp have no option for the username, so `--` keeps a destination beginning
// END ssh adapted
// BEGIN ssh adapted L1403
// with `-` from being parsed as an option. They pass the username on to ssh via `-l`.
// END ssh adapted
fn ssh_remote_connection_build_scp_command(connection &SshRemoteConnection, source &string, destination &string,
	additional &[]string) CommandTemplate {
	mut command := CommandTemplate{ program: 'scp' }
	deny := ['-X', '-Y']
	connection.socket.ssh_options(mut command, false, &deny)
	if connection.socket.connection_options.port.present {
		command.args << ['-P', connection.socket.connection_options.port.value.str()]
	}
	command.args << additional.clone()
	command.args << ['--', source.clone(),
		'${connection.socket.connection_options.scp_destination()}:${*destination}']
	return command
}

pub fn (connection &SshRemoteConnection) build_sftp_command() CommandTemplate {
	return ssh_remote_connection_build_sftp_command(connection)
}

// BEGIN ssh adapted L1413
// these arguments exist for "ssh" but don't exist / don't have the same semantic for "sftp"
// END ssh adapted
fn ssh_remote_connection_build_sftp_command(connection &SshRemoteConnection) CommandTemplate {
	mut command := CommandTemplate{ program: 'sftp' }
	deny := ['-X', '-Y']
	connection.socket.ssh_options(mut command, false, &deny)
	if connection.socket.connection_options.port.present {
		command.args << ['-P', connection.socket.connection_options.port.value.str()]
	}
	command.args << ['-b', '-', '--', connection.socket.connection_options.scp_destination()]
	command.stdin = .piped
	return command
}
