// SPDX-License-Identifier: GPL-3.0-or-later
module remotessh

// BEGIN ssh adapted L202
// Remove extra whitespaces
// END ssh adapted
pub fn posix_script() string {
	return r' platform=$(uname -sm) || exit; printf "\000%s\000%s\000" "$SHELL" "$platform"; status=0; case "$platform" in "Linux "*) cat /etc/os-release || status=$?;; "Darwin "*) sw_vers -productVersion || status=$?;; esac; printf "\000%s" "$status"; '
}

// BEGIN ssh adapted L235
// Remove extra whitespaces
// END ssh adapted
pub fn windows_script() string {
	return r' $shell = ""; try { $process = Get-CimInstance Win32_Process -Filter "ProcessId=$PID" -ErrorAction Stop; $shell = (Get-CimInstance Win32_Process -Filter "ProcessId=$($process.ParentProcessId)" -ErrorAction Stop).Name; } catch { Write-Error -ErrorRecord $_ -ErrorAction Continue; };  $architecture = $env:PROCESSOR_ARCHITEW6432; if (-not $architecture) { $architecture = $env:PROCESSOR_ARCHITECTURE; };  $version = ""; $status = 1; try { $version = cmd.exe /c ver; $status = $LASTEXITCODE; } catch { Write-Error -ErrorRecord $_ -ErrorAction Continue; };  Write-Output ([string]::Join([char]0, @("", $shell, ($architecture -join "`n"), ($version -join "`n"), $status))); '
}

fn split_fields(output &string) []string {
	mut fields := []string{}
	mut start := 0
	for i, byte in output.bytes() {
		if byte == 0 && fields.len < 4 {
			fields << (*output)[start..i].clone()
			start = i + 1
		}
	}
	fields << (*output)[start..].clone()
	return fields
}

pub fn parse_posix_environment(output &string, support &Host) !RemoteEnvironment {
	fields := split_fields(output)
	core := support.core.get()
	if fields.len < 2 { return error('Missing remote shell') }
	borrowed_literal_1 := 'sh'
	shell := core.api().parse_shell(&fields[1], &borrowed_literal_1)
	if fields.len < 3 { return error('Missing remote platform') }
	platform := core.api().parse_platform(&fields[2])!
	if fields.len < 4 { return error('Missing remote OS version') }
	if fields.len < 5 { return error('Missing remote OS version exit status') }
	version := if fields[4] == '0' {
		core.api().parse_os_version(platform.os, &fields[3])
	} else {
		support.log('warn', 'Failed to determine remote OS version: exit status ${fields[4]}')
		Text{}
	}
	return RemoteEnvironment{ shell: shell, platform: platform, os_version: version }
}

pub fn parse_windows_environment(output &string, support &Host) !RemoteEnvironment {
	fields := split_fields(output)
	core := support.core.get()
	if fields.len < 2 { return error('Missing remote shell') }
	borrowed_literal_2 := 'cmd.exe'
	shell := core.api().parse_shell(&fields[1], &borrowed_literal_2)
	if fields.len < 3 { return error('Missing remote Windows architecture') }
	architecture := fields[2].trim_space()
	arch := windows_architecture(&architecture)!
	if fields.len < 4 { return error('Missing remote OS version') }
	if fields.len < 5 { return error('Missing remote OS version exit status') }
	version := if fields[4].trim_space() == '0' {
		core.api().parse_os_version(.windows, &fields[3])
	} else {
		support.log('warn', 'Failed to determine remote OS version: exit status ${fields[4].trim_space()}')
		Text{}
	}
	return RemoteEnvironment{ shell: shell, platform: RemotePlatform{ os: .windows, arch: arch }, os_version: version }
}

fn windows_architecture(value &string) !RemoteArch {
	return match *value {
		'AMD64' { RemoteArch.x86_64 }
		'ARM64' { RemoteArch.aarch64 }
		else {
			return error('Prebuilt remote servers are not yet available for windows-${*value}. See https://zed.dev/docs/remote-development')
		}
	}
}

pub fn command_output(command CommandTemplate, input CommandInput, support &Host) !string {
	core := support.core.get()
	mut request := command.clone()
	if input.present { request.kill_on_drop = true }
	// execute joins stdout/stderr drainage with stdin write+flush and always closes
	// stdin. Result ordering here preserves the command failure over a write error.
	output := core.api().execute(core.id, &request, &input)!
	support.log('debug', '${request}: ${output}')
	if output.status != 0 {
		return error('failed to run command ${request.program} ${request.args}: ${output.stderr}')
	}
	if output.write_error.present {
		return error('writing stdin for command ${request.program} ${request.args}: ${output.write_error.value}')
	}
	return output.stdout
}

pub fn (socket &SshSocket) run_command(shell ShellKind, program &string, args &[]string,
	allow_pseudo_tty bool, support &Host) !string {
	return ssh_socket_run_command(socket, shell, program, args, allow_pseudo_tty, support)
}

fn ssh_socket_run_command(socket &SshSocket, shell ShellKind, program &string, args &[]string,
	allow_pseudo_tty bool, support &Host) !string {
	command := socket.ssh_command(shell, program, args, allow_pseudo_tty, support)
	return command_output(command, CommandInput{}, support)
}

pub fn (socket &SshSocket) environment_posix_command(support &Host) CommandTemplate {
	return ssh_socket_environment_posix_command(socket, support)
}

fn ssh_socket_environment_posix_command(socket &SshSocket, support &Host) CommandTemplate {
	args := ['-s']
	borrowed_literal_3 := 'sh'
	return socket.ssh_command(.posix, &borrowed_literal_3, &args, false, support)
}

pub fn (socket &SshSocket) environment_posix_argument_command(script &string, support &Host) CommandTemplate {
	return ssh_socket_environment_posix_argument_command(socket, script, support)
}

fn ssh_socket_environment_posix_argument_command(socket &SshSocket, script &string, support &Host) CommandTemplate {
	args := ['-c', script.clone()]
	borrowed_literal_4 := 'sh'
	return socket.ssh_command(.posix, &borrowed_literal_4, &args, false, support)
}

pub fn probe_environment_posix(socket &SshSocket, support &Host) !RemoteEnvironment {
	script := posix_script()
	output := command_output(socket.environment_posix_command(support),
		CommandInput{ present: true, bytes: script.bytes() }, support) or {
		return error('determining remote environment: ${err}')
	}
	environment := parse_posix_environment(&output, support) or {
		support.log('warn', 'Failed to parse the remote environment probed via stdin, retrying with the script as an argument: ${err}')
		retry := command_output(socket.environment_posix_argument_command(&script, support), CommandInput{}, support) or {
			return error('determining remote environment: ${err}')
		}
		return parse_posix_environment(&retry, support)
	}
	return environment
}

pub fn (socket &SshSocket) environment_posix(support &Host) !RemoteEnvironment {
	return ssh_socket_environment_posix(socket, support)
}

fn ssh_socket_environment_posix(socket &SshSocket, support &Host) !RemoteEnvironment {
	return probe_environment_posix(socket, support)
}

pub fn (socket &SshSocket) os_version(os RemoteOs, shell ShellKind, support &Host) Text {
	return ssh_socket_os_version(socket, os, shell, support)
}

// BEGIN ssh adapted L1660
// Best-effort detection of the remote OS version. Failures are logged and
// END ssh adapted
// BEGIN ssh adapted L1661
// result in an empty optional value rather than failing the connection, since this is only
// END ssh adapted
// BEGIN ssh adapted L1662
// used for telemetry.
// END ssh adapted
fn ssh_socket_os_version(socket &SshSocket, os RemoteOs, shell ShellKind, support &Host) Text {
	core := support.core.get()
	command := core.api().os_version_command(os)
	output := socket.run_command(shell, &command.program, &command.args, false, support) or {
		support.log('warn', 'Failed to determine remote OS version: ${err}')
		return Text{}
	}
	return core.api().parse_os_version(os, &output)
}

pub fn (socket &SshSocket) home_dir(shell ShellKind, support &Host) Text {
	return ssh_socket_home_dir(socket, shell, support)
}

fn ssh_socket_home_dir(socket &SshSocket, shell ShellKind, support &Host) Text {
	core := support.core.get()
	command := core.api().home_dir_command()
	output := socket.run_command(shell, &command.program, &command.args, false, support) or {
		support.log('warn', 'Failed to determine remote home directory: ${err}')
		return Text{}
	}
	home := core.api().parse_home_dir(&output)
	if !home.present { support.log('warn', 'Failed to parse remote home directory from ${output}') }
	return home
}

pub fn (socket &SshSocket) platform_windows(shell ShellKind, support &Host) !RemotePlatform {
	return ssh_socket_platform_windows(socket, shell, support)
}

fn ssh_socket_platform_windows(socket &SshSocket, shell ShellKind, support &Host) !RemotePlatform {
	args := ['/c', 'echo', '%PROCESSOR_ARCHITECTURE%']
	borrowed_literal_5 := 'cmd.exe'
	output := socket.run_command(shell, &borrowed_literal_5, &args, false, support) or {
		return error("Failed to run 'echo %PROCESSOR_ARCHITECTURE%' to determine Windows architecture: ${err}")
	}
	arch_text := output.trim_space()
	return RemotePlatform{ os: .windows, arch: windows_architecture(&arch_text)! }
}

pub fn (socket &SshSocket) probe_is_windows(support &Host) bool {
	return ssh_socket_probe_is_windows(socket, support)
}

// BEGIN ssh adapted L1718
// Probes whether the remote host is running Windows.
// END ssh adapted
// BEGIN ssh adapted L1719
// Continue the explanation below.
// END ssh adapted
// BEGIN ssh adapted L1720
// This is done by attempting to run a simple Windows-specific command.
// END ssh adapted
// BEGIN ssh adapted L1721
// If it succeeds and returns Windows-like output, we assume it's Windows.
// END ssh adapted
// BEGIN ssh adapted L1727
// Windows 'ver' command outputs something like "Microsoft Windows [Version 10.0.19045.5011]"
// END ssh adapted
fn ssh_socket_probe_is_windows(socket &SshSocket, support &Host) bool {
	args := ['/c', 'ver']
	borrowed_literal_6 := 'cmd.exe'
	output := socket.run_command(.cmd, &borrowed_literal_6, &args, false, support) or { return false }
	return output.trim_space().contains('indows')
}

pub fn (socket &SshSocket) environment_windows(support &Host) !RemoteEnvironment {
	return ssh_socket_environment_windows(socket, support)
}

// BEGIN ssh adapted L1737
// The SSH shell is still unknown, encode the script to avoid quoting issues.
// END ssh adapted
fn ssh_socket_environment_windows(socket &SshSocket, support &Host) !RemoteEnvironment {
	script := windows_script()
	encoded := encode_powershell(&script)
	args := ['-E', encoded]
	borrowed_literal_7 := 'powershell'
	output := socket.run_command(.cmd, &borrowed_literal_7, &args, false, support) or {
		support.log('error', 'Failed to determine remote Windows environment: ${err}')
		platform := socket.platform_windows(.cmd, support)!
		version := socket.os_version(.windows, .cmd, support)
		return RemoteEnvironment{ shell: 'cmd.exe', platform: platform, os_version: version }
	}
	// A successful process with malformed output is a parse error, not a fallback.
	return parse_windows_environment(&output, support)
}
