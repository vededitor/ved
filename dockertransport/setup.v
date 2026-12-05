// SPDX-License-Identifier: GPL-3.0-or-later
module dockertransport

import sync.arc

pub fn new_connection(options DockerConnectionOptions, host &Host) !DockerExecConnection {
	mut connection := DockerExecConnection{ options: options }
	globals := host.globals()
	platform := connection.check_remote_platform(host)!
	connection.style = if platform.os == .windows { PathStyle.windows } else { PathStyle.unix }
	connection.platform = platform
	host.log('info', 'Remote platform discovered: ${platform}')
	connection.os_version = connection.discover_os_version(platform.os, host)
	host.log('info', 'Remote OS version discovered: ${connection.os_version}')
	connection.login_shell = connection.discover_shell(host)
	host.log('info', 'Remote shell discovered: ${connection.login_shell}')
	connection.remote_dir_for_server = connection.docker_user_home_dir(host)!.trim_space()
	directory := connection.remote_dir_for_server.clone()
	connection.remote_binary_relpath = connection.ensure_server_binary(&globals, &directory, host)!
	return connection
}

/// Run a shell command inside the container and reliably extract its output
/// using unique delimiters, so that shell initialization noise (e.g. from
/// BASH_ENV or .bashrc) does not corrupt the result.
pub fn (connection &DockerExecConnection) run_docker_exec_delimited(script &string, host &Host) !string {
	marker := '=====ZED_DELIM_7f3a9c====='
	wrapped := "printf '${marker}'; ${*script}; __exit=\$?; printf '${marker}'; exit \$__exit"
	output := connection.run_docker_exec(&shell_sh, none, &map[string]string{}, &['-c', wrapped], host)!
	start := if index := output.index(marker) { index + marker.len } else { 0 }
	end := if index := output[start..].index(marker) { start + index } else { output.len }
	return output[start..end]
}
pub fn (connection &DockerExecConnection) discover_shell(host &Host) string {
	if shell := connection.run_docker_exec_delimited(&shell_script, host) {
		trimmed := shell.trim_space()
		if trimmed != '' { return trimmed.clone() }
		host.log('info', '\$SHELL is not set, checking passwd for user')
	} else { host.log('error', 'Failed to get \$SHELL: ${err}. Checking passwd for user') }
	if shell := connection.run_docker_exec_delimited(&passwd_script, host) {
		trimmed := shell.trim_space()
		if trimmed != '' { return trimmed.clone() }
		host.log('info', 'No shell found in passwd, falling back to sh')
	} else { host.log('info', 'Error getting shell from passwd: ${err}. Falling back to sh') }
	return 'sh'.to_owned()
}
pub fn (connection &DockerExecConnection) check_remote_platform(host &Host) !RemotePlatform {
	uname := connection.run_docker_exec_delimited(&platform_script, host)!
	return host.parse_platform(&uname)
}
/// Best-effort detection of the container's OS version for telemetry.
pub fn (connection &DockerExecConnection) discover_os_version(os RemoteOs, host &Host) ?string {
	command := host.os_version_command(os)
	if output := connection.run_docker_exec(&command.program, none, &map[string]string{}, &command.args, host) {
		return host.parse_os_version(os, &output)
	} else { host.log('warn', 'Failed to determine remote OS version: ${err}') }
	return none
}
pub fn (connection &DockerExecConnection) docker_user_home_dir(host &Host) !string {
	return connection.run_docker_exec_delimited(&home_script, host)
}
pub fn (connection &DockerExecConnection) ensure_server_binary(globals &Globals, directory &string, host &Host) !arc.Arc[RelPath] {
	platform := connection.platform or { return error('No remote platform defined; cannot proceed.') }
	version := match globals.release_channel {
		.nightly { '${globals.version}-${globals.commit or { '' }}' }
		.dev { 'build'.to_owned() }
		else { globals.version.clone() }
	}
	binary := 'zed-remote-server-${host.release_dev_name(globals.release_channel)}-${version}'
	server_dir := host.server_directory()
	destination := '${server_dir}/${binary}'
	display := host.display_relative_path(&destination, connection.path_style())
	exists := if _ := connection.run_docker_exec(&display, directory.clone(), &map[string]string{}, &['version'], host) { true } else { false }
	// The native build hook implements the original debug/build-feature cfg and
	// returns none when it is disabled; local upload/extract decisions stay here.
	local_result := host.build_from_source(platform, exists)!
	if local := local_result.value {
		temporary := '${server_dir}/download-${host.process_id()}-${host.native_file_name(&local)}'
		connection.upload_local_server_binary(&local, &temporary, directory, host)!
		connection.extract_server_binary(&destination, &temporary, directory, host)!
		return relative_path(destination)
	}
	if exists { return relative_path(destination) }
	mut wanted := OptionalText{}
	match globals.release_channel {
		.nightly {}
		.dev { return error('ZED_BUILD_REMOTE_SERVER is not set and no remote server exists at (${host.debug_string(&destination)})') }
		else { wanted.value = host.current_version() }
	}
	temporary := '${server_dir}/${binary}-download-${host.process_id()}.gz'
	if !connection.options.upload_binary_over_docker_exec {
		url_result := host.get_download_url(platform, globals.release_channel, &wanted)!
		if url := url_result.value {
			if _ := connection.download_binary_on_server(&url, &temporary, directory, host) {
				connection.extract_server_binary(&destination, &temporary, directory, host) or { return error('extracting server binary: ${err}') }
				return relative_path(destination)
			} else { host.log('error', 'Failed to download binary on server, attempting to download locally and then upload it the server: ${err}') }
		}
	}
	source := host.download_server_locally(platform, globals.release_channel, &wanted) or { return error('downloading server binary locally: ${err}') }
	connection.upload_local_server_binary(&source, &temporary, directory, host) or { return error('uploading server binary: ${err}') }
	connection.extract_server_binary(&destination, &temporary, directory, host) or { return error('extracting server binary: ${err}') }
	return relative_path(destination)
}
pub fn (connection &DockerExecConnection) extract_server_binary(destination &string, temporary &string, directory &string, host &Host) ! {
	host.set_status('Extracting remote development server')
	mode := host.quote_posix(&mode_script) or { return error('shell quoting: ${err}') }
	destination_display := host.display_relative_path(destination, connection.path_style())
	dest := host.quote_posix(&destination_display) or { return error('shell quoting: ${err}') }
	orig := host.display_relative_path(temporary, connection.path_style())
	quoted := host.quote_posix(&orig) or { return error('shell quoting: ${err}') }
	mut script := ''
	if orig.ends_with('.gz') {
		path := orig[..orig.len - 3]
		plain := host.quote_posix(&path) or { return error('shell quoting: ${err}') }
		script = 'gunzip -f ${quoted} && chmod ${mode} ${plain} && mv ${plain} ${dest}'
	} else { script = 'chmod ${mode} ${quoted} && mv ${quoted} ${dest}' }
	connection.run_docker_exec(&shell_sh, directory.clone(), &map[string]string{}, &['-c', script], host) or { host.log('error', '${err}') }
}
pub fn (connection &DockerExecConnection) upload_local_server_binary(source &NativePath, temporary &string, directory &string, host &Host) ! {
	connection.ensure_parent(temporary, directory, host)!
	size := host.metadata_size(source)!
	started := host.now_millis()
	host.set_status('Uploading remote development server')
	host.log('info', 'uploading remote development server to ${host.debug_string(temporary)} (${size / 1024}kb)')
	connection.upload_file(source, temporary, directory, host) or { return error('failed to upload server binary: ${err}') }
	host.log('info', 'uploaded remote development server in ${host.now_millis() - started}ms')
}
fn (connection &DockerExecConnection) ensure_parent(path &string, directory &string, host &Host) ! {
	if slash := path.last_index('/') {
		parent := path[..slash]
		display := host.display_relative_path(&parent, connection.path_style())
		connection.run_docker_exec(&mkdir_program, directory.clone(), &map[string]string{}, &['-p', display], host)!
	}
}
pub fn (connection &DockerExecConnection) download_binary_on_server(url &string, temporary &string, directory &string, host &Host) ! {
	connection.ensure_parent(temporary, directory, host)!
	host.set_status('Downloading remote development server on host')
	display := host.display_relative_path(temporary, connection.path_style())
	connection.run_docker_exec(&curl_program, directory.clone(), &map[string]string{}, &['-f', '-L', url.clone(), '-o', display.clone()], host) or {
		curl_error := err.msg()
		if _ := connection.run_docker_exec(&which_program, none, &map[string]string{}, &['curl'], host) { return error(curl_error) }
		host.log('info', 'curl is not available, trying wget')
		connection.run_docker_exec(&wget_program, directory.clone(), &map[string]string{}, &[url.clone(), '-O', display.clone()], host) or {
			wget_error := err.msg()
			if _ := connection.run_docker_exec(&which_program, none, &map[string]string{}, &['wget'], host) { return error(wget_error) }
			return error('Neither curl nor wget is available')
		}
	}
}
