// SPDX-License-Identifier: GPL-3.0-or-later
module remotessh

fn relative_join(directory &string, file &string) string {
	if directory.len == 0 { return file.clone() }
	return '${*directory}/${*file}'
}

fn parent_path(path &string) Text {
	if at := path.last_index('/') { return text((*path)[..at].clone()) }
	return Text{}
}

fn remote_display(connection &SshRemoteConnection, path &string) string {
	core := connection.host.core.get()
	return core.api().normalize_path(path, connection.ssh_path_style)
}

fn ensure_parent(connection &SshRemoteConnection, path &string) ! {
	parent := parent_path(path)
	if parent.present {
		display := remote_display(connection, &parent.value)
		args := ['-p', display]
		borrowed_literal_1 := 'mkdir'
		connection.socket.run_command(connection.ssh_shell_kind, &borrowed_literal_1, &args, true, &connection.host) or {
			// mkdir can fail when the directory already exists on Windows.
			if connection.ssh_platform.os != .windows { return err }
		}
	}
}

pub fn (connection &SshRemoteConnection) ensure_server_binary(release &Release) !string {
	return ssh_remote_connection_ensure_server_binary(connection, release)
}

fn ssh_remote_connection_ensure_server_binary(connection &SshRemoteConnection, release &Release) !string {
	core := connection.host.core.get()
	version_str := if release.channel == .dev { 'build' } else { release.version.clone() }
	channel_name := core.api().release_name(release.channel)
	suffix := if connection.ssh_platform.os == .windows { '.exe' } else { '' }
	binary_name := 'zed-remote-server-${channel_name}-${version_str}${suffix}'
	directory := core.api().remote_server_dir()
	destination := relative_join(&directory, &binary_name)
	display := remote_display(connection, &destination)
	args := ['version']
	mut exists := true
	connection.socket.run_command(connection.ssh_shell_kind, &display, &args, true, &connection.host) or { exists = false }
	if release.build_from_source {
		built := core.api().build_remote_server(core.id, connection.ssh_platform, exists)!
		if built.present {
			base := built.value.replace('\\', '/').all_after_last('/')
			filename := 'download-${release.process_id}-${base}'
			temp_path := relative_join(&directory, &filename)
			connection.upload_local_server_binary(&built.value, &temp_path)!
			connection.extract_server_binary(&destination, &temp_path)!
			return destination
		}
	}
	if exists { return destination }
	if release.channel == .dev {
		return error('ZED_BUILD_REMOTE_SERVER is not set and no remote server exists at (${destination})')
	}
	wanted_version := if release.channel == .nightly {
		Text{}
	} else {
		text(release.version.clone())
	}
	extension := if connection.ssh_platform.os == .windows { 'zip' } else { 'gz' }
	compressed_name := '${binary_name}-download-${release.process_id}.${extension}'
	compressed := relative_join(&directory, &compressed_name)
	if !connection.socket.connection_options.upload_binary_over_ssh {
		url := core.api().download_url(core.id, connection.ssh_platform, release.channel, &wanted_version)!
		if url.present {
			mut downloaded := true
			connection.download_binary_on_server(&url.value, &compressed) or {
				connection.host.log('error', 'Failed to download binary on server, attempting to download locally and then upload it the server: ${err}')
				downloaded = false
			}
			if downloaded {
				connection.extract_server_binary(&destination, &compressed) or { return error('extracting server binary: ${err}') }
				return destination
			}
		}
	}
	source := core.api().download_local(core.id, connection.ssh_platform, release.channel, &wanted_version) or {
		return error('downloading server binary locally: ${err}')
	}
	connection.upload_local_server_binary(&source, &compressed) or { return error('uploading server binary: ${err}') }
	connection.extract_server_binary(&destination, &compressed) or { return error('extracting server binary: ${err}') }
	return destination
}

pub fn (connection &SshRemoteConnection) download_binary_on_server(url &string, temporary &string) ! {
	ssh_remote_connection_download_binary_on_server(connection, url, temporary)!
}

// BEGIN ssh adapted L1169
// mkdir fails on windows if the path already exists ...
// END ssh adapted
fn ssh_remote_connection_download_binary_on_server(connection &SshRemoteConnection, url &string, temporary &string) ! {
	ensure_parent(connection, temporary)!
	connection.host.status('Downloading remote development server on host')
	timeout := if connection.socket.connection_options.connection_timeout.present {
		connection.socket.connection_options.connection_timeout.value.str()
	} else {
		'10'
	}
	display := remote_display(connection, temporary)
	args := ['-f', '-L', '--connect-timeout', timeout.clone(), url.clone(), '-o', display.clone()]
	borrowed_literal_2 := 'curl'
	connection.socket.run_command(connection.ssh_shell_kind, &borrowed_literal_2, &args, true, &connection.host) or {
		curl_error := err.msg()
		mut curl_exists := true
		which_args := ['curl']
		borrowed_literal_3 := 'which'
		connection.socket.run_command(connection.ssh_shell_kind, &borrowed_literal_3, &which_args, true, &connection.host) or { curl_exists = false }
		if curl_exists { return error(curl_error) }
		connection.host.log('info', 'curl is not available, trying wget')
		wget_args := ['--connect-timeout', timeout.clone(), '--tries', '1', url.clone(), '-O',
			display.clone()]
		borrowed_literal_4 := 'wget'
		connection.socket.run_command(connection.ssh_shell_kind, &borrowed_literal_4, &wget_args, true, &connection.host) or {
			wget_error := err.msg()
			mut wget_exists := true
			which_wget := ['wget']
			borrowed_literal_5 := 'which'
			connection.socket.run_command(connection.ssh_shell_kind, &borrowed_literal_5, &which_wget, true, &connection.host) or { wget_exists = false }
			if wget_exists { return error(wget_error) }
			return error('Neither curl nor wget is available')
		}
	}
}

pub fn (connection &SshRemoteConnection) upload_local_server_binary(source &string, temporary &string) ! {
	ssh_remote_connection_upload_local_server_binary(connection, source, temporary)!
}

// BEGIN ssh adapted L1269
// mkdir fails on windows if the path already exists ...
// END ssh adapted
fn ssh_remote_connection_upload_local_server_binary(connection &SshRemoteConnection, source &string, temporary &string) ! {
	ensure_parent(connection, temporary)!
	core := connection.host.core.get()
	size := core.api().metadata_size(core.id, source) or { return error('failed to get metadata for ${*source}: ${err}') }
	before := core.api().now_millis(core.id)
	connection.host.status('Uploading remote development server')
	connection.host.log('info', 'uploading remote development server to ${*temporary} (${size / 1024}kb)')
	connection.upload_file(source, temporary) or { return error('failed to upload server binary: ${err}') }
	after := core.api().now_millis(core.id)
	connection.host.log('info', 'uploaded remote development server in ${after - before}ms')
}

pub fn (connection &SshRemoteConnection) extract_server_binary(destination &string, temporary &string) ! {
	ssh_remote_connection_extract_server_binary(connection, destination, temporary)!
}

fn ssh_remote_connection_extract_server_binary(connection &SshRemoteConnection, destination &string, temporary &string) ! {
	connection.host.status('Extracting remote development server')
	if connection.ssh_platform.os == .windows {
		connection.extract_server_binary_windows(destination, temporary)!
	} else {
		connection.extract_server_binary_posix(destination, temporary)!
	}
}

pub fn (connection &SshRemoteConnection) extract_server_binary_posix(destination &string, temporary &string) ! {
	ssh_remote_connection_extract_server_binary_posix(connection, destination, temporary)!
}

fn ssh_remote_connection_extract_server_binary_posix(connection &SshRemoteConnection, destination &string, temporary &string) ! {
	core := connection.host.core.get()
	borrowed_literal_6 := '755'
	mode := core.api().quote(.posix, &borrowed_literal_6)!
	orig_temp := remote_display(connection, temporary)
	dst := remote_display(connection, destination)
	quoted_dst := core.api().quote(.posix, &dst)!
	orig_quoted := core.api().quote(.posix, &orig_temp)!
	script := if orig_temp.ends_with('.gz') {
		raw := orig_temp[..orig_temp.len - 3]
		unpacked := core.api().quote(.posix, &raw)!
		'gunzip -f ${orig_quoted} && chmod ${mode} ${unpacked} && mv ${unpacked} ${quoted_dst}'
	} else {
		'chmod ${mode} ${orig_quoted} && mv ${orig_quoted} ${quoted_dst}'
	}
	args := shell_args(.posix, script)
	borrowed_literal_7 := 'sh'
	connection.socket.run_command(connection.ssh_shell_kind, &borrowed_literal_7, &args, true, &connection.host)!
}

pub fn (connection &SshRemoteConnection) extract_server_binary_windows(destination &string, temporary &string) ! {
	ssh_remote_connection_extract_server_binary_windows(connection, destination, temporary)!
}

fn ssh_remote_connection_extract_server_binary_windows(connection &SshRemoteConnection, destination &string, temporary &string) ! {
	core := connection.host.core.get()
	orig_temp := remote_display(connection, temporary)
	dst := remote_display(connection, destination)
	quoted_dst := core.api().quote(.pwsh, &dst)!
	orig_quoted := core.api().quote(.pwsh, &orig_temp)!
	script := if orig_temp.ends_with('.zip') {
		raw := orig_temp[..orig_temp.len - 4]
		unpacked := core.api().quote(.pwsh, &raw)!
		// Preserve the pinned expression order: join onto the quoted temp directory
		// before quoting the resulting remote_server.exe path again.
		exe_path := '${unpacked}\\remote_server.exe'
		quoted_exe := core.api().quote(.pwsh, &exe_path)!
		'Expand-Archive -Force -Path ${orig_quoted} -DestinationPath ${unpacked} -ErrorAction Stop; Move-Item -Force ${quoted_exe} ${quoted_dst}; Remove-Item -Force ${unpacked} -Recurse; Remove-Item -Force ${orig_quoted}'
	} else {
		'Move-Item -Force ${orig_quoted} ${quoted_dst}'
	}
	args := shell_args(.pwsh, script)
	borrowed_literal_8 := 'powershell'
	connection.socket.run_command(connection.ssh_shell_kind, &borrowed_literal_8, &args, true, &connection.host)!
}

pub fn is_sftp_available(host &Host) bool {
	core := host.core.get()
	borrowed_literal_9 := 'sftp'
	return core.api().executable_available(core.id, &borrowed_literal_9)
}

pub fn (connection &SshRemoteConnection) upload_file(source &string, destination &string) ! {
	ssh_remote_connection_upload_file(connection, source, destination)!
}

// BEGIN ssh adapted L1440
// We will try SFTP first, and if that fails, we will fall back to SCP.
// END ssh adapted
// BEGIN ssh adapted L1441
// If SCP fails also, we give up and return an error.
// END ssh adapted
// BEGIN ssh adapted L1442
// The reason we allow a fallback from SFTP to SCP is that if the user has to specify a password,
// END ssh adapted
// BEGIN ssh adapted L1443
// depending on the implementation of SSH stack, SFTP may disable interactive password prompts in batch mode.
// END ssh adapted
// BEGIN ssh adapted L1444
// This is for example the case on Windows as evidenced by this implementation snippet:
// END ssh adapted
// BEGIN ssh adapted L1445
// https://github.com/PowerShell/openssh-portable/blob/b8c08ef9da9450a94a9c5ef717d96a7bd83f3332/sshconnect2.c#L417
// END ssh adapted
fn ssh_remote_connection_upload_file(connection &SshRemoteConnection, source &string, destination &string) ! {
	connection.host.log('debug', 'uploading file ${*source} to ${*destination}')
	display := remote_display(connection, destination)
	core := connection.host.core.get()
	if is_sftp_available(&connection.host) {
		connection.host.log('debug', 'using SFTP for file upload')
		command := connection.build_sftp_command()
		batch := sftp_put_command(source, &display)
		output := core.api().execute(core.id, &command, &CommandInput{ present: true, bytes: batch.bytes(), optional_stdin: true })!
		// Spawn/write/output failures propagate. Only a completed nonzero SFTP
		// process falls through to SCP (or absence of an sftp executable).
		if output.write_error.present { return error(output.write_error.value) }
		if output.status == 0 { return }
		connection.host.log('debug', 'failed to upload file via SFTP ${*source} -> ${display}: ${output.stderr}')
	}
	connection.host.log('debug', 'using SCP for file upload')
	extra := []string{}
	command := connection.build_scp_command(source, &display, &extra)
	output := core.api().execute(core.id, &command, &CommandInput{})!
	if output.status == 0 { return }
	connection.host.log('debug', 'failed to upload file via SCP ${*source} -> ${display}: ${output.stderr}')
	return error('failed to upload file via STFP/SCP ${*source} -> ${display}: ${output.stderr}')
}

pub fn (connection &SshRemoteConnection) upload_directory(source string, destination string) ! {
	ssh_remote_connection_upload_directory(connection, source, destination)!
}

// BEGIN ssh adapted L587
// We will try SFTP first, and if that fails, we will fall back to SCP.
// END ssh adapted
// BEGIN ssh adapted L588
// If SCP fails also, we give up and return an error.
// END ssh adapted
// BEGIN ssh adapted L589
// The reason we allow a fallback from SFTP to SCP is that if the user has to specify a password,
// END ssh adapted
// BEGIN ssh adapted L590
// depending on the implementation of SSH stack, SFTP may disable interactive password prompts in batch mode.
// END ssh adapted
// BEGIN ssh adapted L591
// This is for example the case on Windows as evidenced by this implementation snippet:
// END ssh adapted
// BEGIN ssh adapted L592
// https://github.com/PowerShell/openssh-portable/blob/b8c08ef9da9450a94a9c5ef717d96a7bd83f3332/sshconnect2.c#L417
// END ssh adapted
fn ssh_remote_connection_upload_directory(connection &SshRemoteConnection, source string, destination string) ! {
	core := connection.host.core.get()
	mut sftp := connection.build_sftp_command()
	sftp.kill_on_drop = true
	extra := ['-C', '-r']
	mut scp := connection.build_scp_command(&source, &destination, &extra)
	scp.kill_on_drop = true
	if is_sftp_available(&connection.host) {
		connection.host.log('debug', 'using SFTP for directory upload')
		// Directory uploads intentionally retain upstream's raw double-quoted paths;
		// file uploads use escape_sftp_path. Changing this is a separate upstream fix.
		batch := 'put -r "${source}" "${destination}"\n'
		output := core.api().execute(core.id, &sftp, &CommandInput{ present: true, bytes: batch.bytes(), optional_stdin: true })!
		if output.write_error.present { return error(output.write_error.value) }
		if output.status == 0 { return }
		connection.host.log('debug', 'failed to upload directory via SFTP ${source} -> ${destination}: ${output.stderr}')
	}
	connection.host.log('debug', 'using SCP for directory upload')
	output := core.api().execute(core.id, &scp, &CommandInput{})!
	if output.status == 0 { return }
	connection.host.log('debug', 'failed to upload directory via SCP ${source} -> ${destination}: ${output.stderr}')
	return error('failed to upload directory via SFTP/SCP ${source} -> ${destination}: ${output.stderr}')
}
