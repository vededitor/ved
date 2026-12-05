// SPDX-License-Identifier: GPL-3.0-or-later
module dockertransport

pub fn (connection &DockerExecConnection) remote_binary_path() !string {
	path := connection.remote_binary_relpath or { return error('Remote binary path not set') }
	return '${connection.remote_dir_for_server.trim_right('/')}/${path.get().value}'
}
pub fn (connection &DockerExecConnection) docker_cli() string { return if connection.options.use_podman { 'podman' } else { 'docker' } }
pub fn (connection &DockerExecConnection) has_wsl_interop() bool { return false }
pub fn (connection &DockerExecConnection) kill() ! {}
pub fn (connection &DockerExecConnection) has_been_killed() bool { return false }
pub fn (connection &DockerExecConnection) connection_options() DockerConnectionOptions { return connection.options.clone() }
pub fn (connection &DockerExecConnection) path_style() PathStyle { return connection.style or { PathStyle.unix } }
pub fn (connection &DockerExecConnection) remote_platform() RemotePlatform {
	// Docker containers are always Linux; the platform is populated during
	// setup, so this fallback is only for the brief pre-detection window.
	return connection.platform or { RemotePlatform{ os: .linux, arch: .x86_64 } }
}
pub fn (connection &DockerExecConnection) remote_os_version() ?string { if value := connection.os_version { return value.clone() }; return none }
pub fn (connection &DockerExecConnection) shell() string { return connection.login_shell.clone() }
pub fn (connection &DockerExecConnection) default_system_shell() string { return '/bin/sh'.to_owned() }

pub fn push_environment(mut args []string, environment &map[string]string, host &Host) {
	mut names := environment.keys()
	names.sort()
	for name in names {
		if !host.valid_environment_name(&name) {
			host.log('warn', 'Skipping environment variable with invalid name')
			continue
		}
		args << '-e'
		args << '${name}=${environment[name]}'
	}
}
pub fn (connection &DockerExecConnection) docker_exec_arguments(inner_program &string, working_directory ?string, env &map[string]string, program_args &[]string, host &Host) []string {
	mut args := []string{}
	if dir := working_directory { args << '-w'; args << dir.clone() }
	args << '-u'
	args << connection.options.remote_user.clone()
	push_environment(mut args, &connection.options.remote_env, host)
	push_environment(mut args, env, host)
	args << connection.options.container_id.clone()
	args << inner_program.clone()
	for arg in program_args { args << arg.clone() }
	return args
}
pub fn redact_environment(assignment &string) string {
	if at := assignment.index('=') { return '${assignment[..at]}=<redacted>' }
	return assignment.clone()
}
pub fn redact_arguments(docker_cli &string, subcommand &string, args &[]string, host &Host) string {
	mut redacted := '${host.debug_string(docker_cli)} ${host.debug_string(subcommand)}'
	mut next_environment := false
	for arg in args {
		argument := if next_environment {
			next_environment = false
			redact_environment(arg)
		} else if *arg == '-e' {
			next_environment = true
			arg.clone()
		} else { host.redact_command(arg) }
		redacted += ' ${host.debug_string(&argument)}'
	}
	return redacted
}
pub fn docker_command_error(docker_cli &string, subcommand &string, args &[]string, stderr &string, host &Host) string {
	return 'failed to run command ${redact_arguments(docker_cli, subcommand, args, host)}: ${host.redact_command(stderr)}'
}
pub fn (connection &DockerExecConnection) run_docker_command(subcommand &string, args &[]string, host &Host) !string {
	mut arguments := [subcommand.clone()]
	for arg in args { arguments << arg.clone() }
	output := host.run_output(ProcessSpec{ command: CommandTemplate{ program: connection.docker_cli().to_owned(), args: arguments } })!
	cli := connection.docker_cli()
	host.log('debug', '${redact_arguments(&cli, subcommand, args, host)}: ${output.status}')
	if !output.success { return error(docker_command_error(&cli, subcommand, args, &output.stderr, host)) }
	return output.stdout.clone()
}
pub fn (connection &DockerExecConnection) run_docker_exec(program &string, working_dir ?string, env &map[string]string, args &[]string, host &Host) !string {
	arguments := connection.docker_exec_arguments(program, working_dir, env, args, host)
	return connection.run_docker_command(&exec_command_name, &arguments, host)
}
pub fn (connection &DockerExecConnection) tcp_proxy_commands(address &string, timeout u64, program ?string, args &[]string) !ProxyCommands {
	proxy_program := connection.remote_binary_path()!
	mut arguments := ['tcp', address.clone(), timeout.str()]
	attach_args := arguments.clone()
	if value := program { arguments << '--'; arguments << value.clone(); for arg in args { arguments << arg.clone() } }
	return ProxyCommands{
		proxy: CommandTemplate{ program: proxy_program.clone(), args: arguments }
		attach: CommandTemplate{ program: proxy_program, args: attach_args }
	}
}
pub fn (connection &DockerExecConnection) build_command(program ?string, args &[]string, env &map[string]string, working_dir ?string, port_forward ?PortForward, interactive Interactive, host &Host) !CommandTemplate {
	if port_forward != none { return error('Port forwarding is not supported by docker exec') }
	mut parsed_working_dir := ?string(none)
	if directory := working_dir {
		normalized := host.normalize_remote_path(&directory, connection.path_style())
		parsed_working_dir = if normalized.starts_with('~/') {
			'${connection.remote_dir_for_server}/${normalized.trim_left('~').trim_left('/')}'
		} else { normalized.clone() }
	}
	mut inner := []string{}
	if value := program { inner << value.clone(); for arg in args { inner << arg.clone() } }
	else { inner << connection.shell(); inner << '-l' }
	mut docker_args := ['exec', '-u', connection.options.remote_user.clone()]
	if directory := parsed_working_dir { docker_args << '-w'; docker_args << directory.clone() }
	push_environment(mut docker_args, &connection.options.remote_env, host)
	push_environment(mut docker_args, env, host)
	docker_args << if interactive == .yes { '-it' } else { '-i' }
	docker_args << connection.options.container_id.clone()
	for arg in inner { docker_args << arg.clone() }
	return CommandTemplate{
		program: connection.docker_cli().to_owned()
		args: docker_args
		// Docker-exec pipes in environment via the "-e" argument
		env: map[string]string{}
	}
}
pub fn (connection &DockerExecConnection) build_stdio_command(input RemoteCommand, host &Host) !StdioCommand {
	mut command := input
	mut environment := connection.options.remote_env.clone()
	for name, value in command.env { environment[name] = value.clone() }
	for name in environment.keys() { if !host.valid_environment_name(&name) { environment.delete(name) } }
	command.env = environment
	if dir := command.working_directory() {
		normalized := host.normalize_remote_path(&dir, connection.path_style())
		command.working_dir = if normalized.starts_with('~/') {
			'${connection.remote_dir_for_server.trim_right('/')}/${normalized[2..].trim_left('/')}'
		} else { normalized.clone() }
	}
	mut args := ['exec', '-u', connection.options.remote_user.clone()]
	if dir := command.working_directory() { args << '-w'; args << dir.clone() }
	args << ['-i', connection.options.container_id.clone(), connection.remote_binary_path()!, 'exec']
	payload := host.encode_remote_command(&command)!
	return StdioCommand{ command: CommandTemplate{ program: connection.docker_cli().to_owned(), args: args }, payload: payload }
}
pub fn (connection &DockerExecConnection) build_forward_ports_command(forwards []PortForward) !CommandTemplate {
	return error('Not currently supported for docker_exec')
}

const shell_sh = 'sh'
const exec_command_name = 'exec'
const shell_script = 'echo \$SHELL'
const passwd_script = 'getent passwd "\$(id -un)" | cut -d: -f7'
const platform_script = 'uname -sm'
const home_script = 'echo \$HOME'
const mode_script = '755'
const mkdir_program = 'mkdir'
const curl_program = 'curl'
const which_program = 'which'
const wget_program = 'wget'
