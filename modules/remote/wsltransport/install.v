// SPDX-License-Identifier: GPL-3.0-or-later
module wsltransport

import modules.foundation.relpath
import sync.arc

pub fn ensure_server_binary(connection &WslRemoteConnection, delegate &WslResource, globals &Globals, mut host Host) !arc.Arc[relpath.RelPathBuf] {
	version := if globals.channel == .dev { 'build'.to_owned() } else { globals.version.clone() }
	binary_name := 'zed-remote-server-${host.release_dev_name(globals.channel)}-${version}'
	base := relpath.from_unix_str(&globals.server_directory) or { panic(err) }
	name := relpath.from_unix_str(&binary_name) or { panic(err) }
	destination := base.join(&name)
	dst := destination.text()
	view := destination.as_rel_path()
	if parent := view.parent() {
		parent_path := parent.display(.unix)
		mkdir := 'mkdir'
		program := connection.shell_kind.prepend_command_prefix(&mkdir).to_string()
		args := ['-p', parent_path]
		connection.run_wsl_command(&program, &args, mut host) or { return error('Failed to create directory: ${err.msg()}') }
	}
	probe_args := ['version']
	mut exists := true
	connection.run_wsl_command(&dst, &probe_args, mut host) or { exists = false }
	if globals.build_from_source {
		built := host.build_from_source(&connection.platform, delegate, exists)!
		if install_source_if_present(connection, &built, &globals.server_directory, &dst, delegate, mut host)! {
			return relpath.arc_from_buffer(destination)
		}
	}
	if exists { return relpath.arc_from_buffer(destination) }
	wanted := if globals.channel in [.nightly, .dev] {
		OptionalText{}
	} else {
		OptionalText{ value: host.current_version() }
	}
	source := host.download_server(connection.platform, globals.channel, &wanted, delegate)!
	temporary := '${dst}.${host.process_id()}.gz'
	checked := relpath.from_unix_str(&temporary) or { panic(err) }
	_ = checked.len()
	upload_file(connection, &source, &temporary, delegate, mut host)!
	extract_and_install(connection, &temporary, &dst, delegate, mut host)!
	return relpath.arc_from_buffer(destination)
}

fn install_source_if_present(connection &WslRemoteConnection, built &OptionalText, directory &string, destination &string, delegate &WslResource, mut host Host) !bool {
	if source := built.value {
		filename := host.native_file_name(&source)
		assert filename.len > 0
		temporary_name := 'download-${host.process_id()}-${filename}'
		base := relpath.from_unix_str(directory) or { panic(err) }
		temporary_part := relpath.from_unix_str(&temporary_name) or { panic(err) }
		temporary := base.join(&temporary_part).text()
		upload_file(connection, &source, &temporary, delegate, mut host)!
		extract_and_install(connection, &temporary, destination, delegate, mut host)!
		return true
	}
	return false
}

pub fn upload_file(connection &WslRemoteConnection, source &string, destination &string, delegate &WslResource, mut host Host) ! {
	status := 'Uploading remote server'
	host.status(delegate, &status)
	relative := relpath.from_unix_str(destination) or { panic(err) }
	if parent := relative.parent() {
		path := parent.display(.unix)
		mkdir := 'mkdir'
		program := connection.shell_kind.prepend_command_prefix(&mkdir).to_string()
		args := ['-p', path]
		connection.run_wsl_command(&program, &args, mut host) or { return error('Failed to create directory when uploading file: ${err.msg()}') }
	}
	started := host.monotonic_millis()
	size := host.metadata_size(source) or { return error('source path does not exist: ${*source}: ${err.msg()}') }
	log(mut host, 'info', 'uploading remote server to WSL ${*destination} (${size / 1024}kb)')
	copy_via_wslpath_and_cp(connection, source, destination, mut host) or {
		copy_error := err.msg()
		log(mut host, 'warn', 'failed to upload remote server via /mnt, falling back to wsl.exe stdin: ${copy_error}')
		streaming := 'Streaming remote server into WSL'
		host.status(delegate, &streaming)
		stream_file_into_wsl(connection, source, destination, mut host) or { return error('failed to stream file into WSL after /mnt copy failed: ${copy_error}: ${err.msg()}') }
	}
	log(mut host, 'info', 'uploaded remote server in ${host.monotonic_millis() - started}ms')
}

pub fn copy_via_wslpath_and_cp(connection &WslRemoteConnection, source &string, destination &string, mut host Host) ! {
	wsl_source := connection.windows_path_to_wsl_path(source, mut host)!
	cp := 'cp'
	program := connection.shell_kind.prepend_command_prefix(&cp).to_string()
	args := ['-f', wsl_source.clone(), destination.clone()]
	connection.run_wsl_command(&program, &args, mut host) or { return error('Failed to copy file ${*source}(${wsl_source}) to WSL ${*destination}: ${err.msg()}') }
}

pub fn stream_file_into_wsl(connection &WslRemoteConnection, source &string, destination &string, mut host Host) ! {
	file := host.open_file(source) or { return error('failed to open ${*source} for streaming into WSL: ${err.msg()}') }
	program := 'sh'
	args := ['-c', 'cat > "\$1"', 'zed-upload', destination.clone()]
	mut command := wsl_command_impl(&connection.options, &program, &args, true)
	command.kill_on_drop = true
	child := host.spawn_process(&command) or { return error('failed to spawn wsl.exe for stdin upload: ${err.msg()}') }
	stdin_pipe := host.take_stdin(&child) or { return error('wsl.exe child did not expose stdin: ${err.msg()}') }
	results := copy_flush_close(&file, stdin_pipe, mut host)
	output := host.wait_output(&child) or { return error('failed to await wsl.exe stdin-upload child: ${err.msg()}') }
	if !output.success {
		stderr := utf8_lossy(&output.stderr)
		status := if code := output.status_code { 'Some(${code})' } else { 'None' }
		return error('wsl.exe stdin upload failed (status ${status}): ${trim_output(&stderr)}')
	}
	check_stream_results(&results, source)!
}

fn check_stream_results(results &StreamResults, source &string) ! {
	if failure := results.copy_failure {
		return error('failed to write ${*source} into wsl.exe stdin: ${failure}')
	}
	if failure := results.flush_failure {
		return error('failed to flush wsl.exe stdin: ${failure}')
	}
}

fn copy_flush_close(file &WslResource, stdin_pipe WslResource, mut host Host) StreamResults {
	mut copy_failure := ?string(none)
	mut flush_failure := ?string(none)
	host.copy(file, &stdin_pipe) or { copy_failure = err.msg() }
	host.flush(&stdin_pipe) or { flush_failure = err.msg() }
	// The ordinary owning function closes stdin before the caller waits for EOF.
	return StreamResults{ copy_failure: copy_failure, flush_failure: flush_failure }
}

pub fn extract_and_install(connection &WslRemoteConnection, temporary &string, destination &string, delegate &WslResource, mut host Host) ! {
	status := 'Extracting remote server'
	host.status(delegate, &status)
	// Build extraction script with proper error handling
	mut script := ''
	if temporary.ends_with('.gz') {
		mut end := temporary.len
		for end >= 3 && (*temporary)[end - 3..end] == '.gz' { end -= 3 }
		uncompressed := &(*temporary)[..end]
		script = "set -e; gunzip -f '${*temporary}' && chmod 755 '${*uncompressed}' && mv -f '${*uncompressed}' '${*destination}'"
	} else {
		script = "set -e; chmod 755 '${*temporary}' && mv -f '${*temporary}' '${*destination}'"
	}
	program := 'sh'
	args := ['-c', script]
	connection.run_wsl_command(&program, &args, mut host) or { return error('Failed to extract server binary: ${err.msg()}') }
}
