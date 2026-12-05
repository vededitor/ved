// SPDX-License-Identifier: GPL-3.0-or-later
module dockertransport

import sync.arc

/// Uploads the regular files under `src_path` to the same paths under `dst_path`
/// as the remote user, creating files with mode 600 and directories with mode 700;
/// symlinks to files are uploaded as copies of their targets,
/// other entries are not supported, and empty directories are not created.
pub fn upload_directory_as_remote_user(docker_cli string, options DockerConnectionOptions, source NativePath, destination string, host &Host) ! {
	// More parallel podman --remote calls over SSH, as Podman machine makes,
	// start failing at sshd's default MaxStartups of 10.
	max_concurrent_uploads := 4
	mut files := []FileUpload{}
	mut pending := [FileUpload{ source: source, destination: destination }]
	for pending.len > 0 {
		directory := pending.pop()
		entries := host.read_directory(&directory.source) or { return error('failed to read ${host.debug_path(&directory.source)}: ${err}') }
		for entry in entries {
			file := FileUpload{ source: entry.path.clone(), destination: '${directory.destination}/${entry.file_name}' }
			if entry.is_directory { pending << file } else { files << file }
		}
	}
	mut tasks := []arc.Arc[Resource]{}
	for file in files {
		tasks << host.spawn_upload(UploadWork{ docker_cli: docker_cli.clone(), options: options.clone(), source: file.source.clone(), destination: file.destination.clone() })
		if tasks.len == max_concurrent_uploads {
			index := host.await_any_upload(&tasks)!
			if index < 0 || index >= tasks.len { return error('invalid completed upload index') }
			tasks.delete(index)
		}
	}
	for task in tasks { host.await_upload(&task)! }
}

pub fn upload_file_as_remote_user(docker_cli &string, options &DockerConnectionOptions, source &NativePath, destination &string, exit_timeout u64, host &Host) ! {
	upload_file_inner(docker_cli, options, source, destination, exit_timeout, host) or {
		return error('failed to upload ${host.debug_path(source)} -> ${*destination}: ${err}')
	}
}
fn upload_file_inner(docker_cli &string, options &DockerConnectionOptions, source &NativePath, destination &string, exit_timeout u64, host &Host) ! {
	file := host.open_file(source) or { return error('failed to read ${host.debug_path(source)}: ${err}') }
	// OrbStack can lose the end of an empty docker exec -i stdin
	// and leave cat waiting forever.
	has_content := host.file_size(&file)! != 0
	mut args := ['exec']
	if has_content { args << '-i' }
	args << ['-u', options.remote_user.clone(), options.container_id.clone(), 'sh', '-c', 'umask 077 && mkdir -p "\${1%/*}" && cat > "\$1"', 'sh', destination.clone()]
	child := host.spawn_process(ProcessSpec{
		command: CommandTemplate{ program: docker_cli.clone(), args: args }
		kill_on_drop: true
		stdin: if has_content { Stdio.piped } else { Stdio.null }
		stdout: .null
		stderr: .piped
	})!
	// An empty-file copy is ready immediately. The output future keeps the child
	// and kill-on-drop ownership while a nonempty copy owns its file and stdin.
	mut copy := []arc.Arc[Resource]{}
	if has_content { copy << host.start_copy(file, &child)! }
	output_task := host.start_output(child)
	mut selected := UploadSelection{ first: .copied }
	if copy.len > 0 { selected = host.select_copy_output(resource_at(&copy), &output_task)! }
	mut output := ProcessOutput{}
	mut write_errors := []string{}
	if message := selected.copy_failure() { write_errors << message }
	if selected.first == .copied {
		timed := host.await_output_timeout(&output_task, exit_timeout)!
		if timed.timed_out {
			if write_errors.len > 0 { return error(write_errors[0].clone()) }
			return error('${*docker_cli} exec did not exit within ${exit_timeout}s after its input was closed')
		}
		if message := timed.failure() { return error(message) }
		output = timed.result()!
	} else {
		if copy.len > 0 { host.await_copy(resource_at(&copy)) or { write_errors.clear(); write_errors << err.msg().clone() } }
		if message := selected.output_failure() { return error(message) }
		output = selected.result()!
	}
	if !output.success { return error('${*docker_cli} exec (${output.status}): ${output.stderr.trim_space()}') }
	if write_errors.len > 0 { return error(write_errors[0].clone()) }
}
pub fn (connection &DockerExecConnection) upload_file(source &NativePath, destination &string, directory &string, host &Host) ! {
	host.log('debug', 'uploading file ${host.debug_path(source)} to ${host.debug_string(destination)}')
	display := host.display_relative_path(destination, connection.path_style())
	task := host.spawn_upload(UploadWork{
		docker_cli: connection.docker_cli().to_owned()
		options: connection.options.clone()
		source: source.clone()
		destination: '${*directory}/${display}'
	})
	host.await_upload(&task)!
}
pub fn (connection &DockerExecConnection) upload_directory(source NativePath, destination string, host &Host) arc.Arc[Resource] {
	return host.spawn_directory(DirectoryWork{
		docker_cli: connection.docker_cli().to_owned(), options: connection.options.clone(), source: source, destination: destination
	})
}
pub fn (connection &DockerExecConnection) start_proxy(identifier string, reconnect bool, channels RpcChannels, host &Host) !arc.Arc[Resource] {
	host.set_status('Starting proxy')
	relative := connection.remote_binary_relpath or { return error('Remote binary path not set') }
	mut args := ['exec']
	push_environment(mut args, &connection.options.remote_env, host)
	for name in ['RUST_LOG', 'RUST_BACKTRACE', 'ZED_GENERATE_MINIDUMPS'] {
		if value := host.environment(&name) { args << '-e'; args << '${name}=${value}' }
	}
	args << ['-u', connection.options.remote_user.clone(), '-w', connection.remote_dir_for_server.clone(), '-i', connection.options.container_id.clone()]
	args << host.display_relative_path(&relative.get().value, connection.path_style())
	args << ['proxy', '--identifier', identifier]
	if reconnect { args << '--reconnect' }
	child := host.spawn_process(ProcessSpec{
		command: CommandTemplate{ program: connection.docker_cli().to_owned(), args: args }
		kill_on_drop: true, stdin: .piped, stdout: .piped, stderr: .piped
	}) or { return error('Failed to start remote server process') }
	return host.spawn_proxy(ProxyWork{ child: child, channels: channels })
}

fn resource_at(resources &'a []arc.Arc[Resource]) &'a arc.Arc[Resource] { return unsafe { &resources[0] } }
