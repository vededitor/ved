// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

pub fn locate_bwrap(host &Host) BwrapLocation {
	mut saw_setuid := false
	candidates := candidate_bwrap_paths(host)
	defer { drop_owned(candidates) }
	for i := 0; i < candidates.len; i++ {
		candidate := &candidates[i]
		if !native_bool(host, .is_file, candidate) { continue }
		if is_setuid_root(host, candidate) {
			saw_setuid = true
			continue
		}
		return BwrapLocation{ kind: .found, path: candidate.clone() }
	}
	return BwrapLocation{ kind: if saw_setuid {
		LocationKind.only_setuid
	} else {
		LocationKind.not_found
	} }
}

pub fn candidate_bwrap_paths(host &Host) []string {
	mut candidates := []string{}
	if system := system_bwrap_path(host) { candidates << system }
	if bundled := bundled_bwrap_path() { candidates << bundled }
	return candidates
}

pub fn system_bwrap_path(host &Host) ?string {
	bwrap_name := 'bwrap'
	reply := host.request(NativeCall{ op: .path_env }) or { return none }
	defer { drop_owned(reply) }
	if reply.strings.len == 0 { return none }
	directories := reply.strings[0].split(':')
	defer { drop_owned(directories) }
	for i := 0; i < directories.len; i++ {
		candidate := join_component(&directories[i], &bwrap_name)
		if native_bool(host, .is_file, &candidate) { return candidate }
		drop_owned(candidate)
	}
	return none
}

pub fn bundled_bwrap_path() ?string { return none }

pub fn is_setuid_root(host &Host, path &string) bool {
	reply := host.request(NativeCall{ op: .metadata, path: path.clone() }) or { return false }
	defer { drop_owned(reply) }
	return reply.metadata.mode & 0o4000 != 0 && reply.metadata.uid == 0
}

pub fn probe_bwrap(host &Host, bwrap &string, bwrap_args &[]string) bool {
	mut args := clone_strings(bwrap_args)
	args << '--'.to_owned()
	args << 'true'.to_owned()
	reply := host.request(NativeCall{ op: .probe_command, path: bwrap.clone(), args: args, stdin_null: true, stdout_null: true, stderr_piped: true }) or {
		host.warn('[sandbox] bwrap probe could not be spawned: ${err}. command: ${lossy(bwrap)} ${bwrap_args.join(' ')}')
		return false
	}
	defer { drop_owned(reply) }
	if reply.status.success { return true }
	stderr := reply.data.bytestr()
	defer { drop_owned(stderr) }
	host.warn('[sandbox] bwrap probe failed (${reply.status.display}). command: ${lossy(bwrap)} ${bwrap_args.join(' ')}\nbwrap stderr: ${trim_rust_whitespace(lossy(&stderr))}')
	return false
}

pub fn build_bwrap_args(host &Host, writable_directories &[]string, protected_paths &[]string, permissions SandboxPermissions, cwd ?&string, proxy_socket_path ?&string) []string {
	destinations := if proxy_socket_path != none && permissions.network.kind == .localhost_port {
		[unique_proxy_socket_sandbox_path(host)]
	} else {
		[]string{}
	}
	defer { drop_owned(destinations) }
	destination := if destinations.len > 0 { ?&string(&destinations[0]) } else { ?&string(none) }
	return build_bwrap_args_with_sandbox_paths(host, writable_directories, protected_paths, permissions, cwd, proxy_socket_path, destination, none, none)
}

pub fn build_bwrap_args_with_sandbox_paths(host &Host, writable_directories &[]string, protected_paths &[]string, permissions SandboxPermissions, cwd ?&string, proxy_socket_path ?&string, proxy_socket_sandbox_path ?&string, validation_socket_path ?&string, validation_socket_sandbox_path ?&string) []string {
	mut args := []string{}
	root_path := '/'
	writable_bind := '--bind'
	readonly_bind := '--ro-bind'
	root_bind := if permissions.allow_fs_write { '--bind' } else { '--ro-bind' }
	push_bind(mut args, &root_bind, &root_path, &root_path)
	args << '--dev'.to_owned()
	args << '/dev'.to_owned()
	args << '--proc'.to_owned()
	args << '/proc'.to_owned()
	if !permissions.allow_fs_write {
		args << '--tmpfs'.to_owned()
		args << '/tmp'.to_owned()
		for i := 0; i < writable_directories.len; i++ {
			directory := &(*writable_directories)[i]
			if !native_bool(host, .exists, directory) { continue }
			path := lossy(directory)
			push_bind(mut args, &writable_bind, &path, &path)
			drop_owned(path)
		}
	}
	for i := 0; i < protected_paths.len; i++ {
		protected := &(*protected_paths)[i]
		if !native_bool(host, .exists, protected) { continue }
		path := lossy(protected)
		push_bind(mut args, &readonly_bind, &path, &path)
		drop_owned(path)
	}
	for flag in ['--unshare-user', '--unshare-ipc', '--unshare-uts', '--unshare-pid',
		'--unshare-cgroup-try', '--die-with-parent'] {
		args << flag.clone()
	}
	match permissions.network.kind {
		.none { args << '--unshare-net'.to_owned() }
		.localhost_port {
			args << '--unshare-net'.to_owned()
			if source := proxy_socket_path {
				if destination := proxy_socket_sandbox_path {
					source_path := lossy(source)
					destination_path := lossy(destination)
					push_bind(mut args, &writable_bind, &source_path, &destination_path)
					drop_owned(source_path)
					drop_owned(destination_path)
				}
			}
		}
		.all {}
	}
	if source := validation_socket_path {
		if destination := validation_socket_sandbox_path {
			source_path := lossy(source)
			destination_path := lossy(destination)
			push_bind(mut args, &writable_bind, &source_path, &destination_path)
			drop_owned(source_path)
			drop_owned(destination_path)
		}
	}
	if directory := cwd {
		args << '--chdir'.to_owned()
		args << lossy(directory)
	}
	return args
}

pub fn push_bind(mut args []string, flag &string, source &string, destination &string) {
	args << flag.clone()
	args << source.clone()
	args << destination.clone()
}

pub fn resolve_bwrap(host &Host) !string {
	location := locate_bwrap(host)
	defer { drop_owned(location) }
	return match location.kind {
		.found { location.path.clone() }
		.only_setuid { return LauncherError{ status: .setuid_rejected } }
		.not_found { return LauncherError{ status: .bwrap_not_found } }
	}
}

pub fn prepare_sandbox(host &Host, permissions SandboxPermissions) !PreparedSandbox {
	bwrap := resolve_bwrap(host) or {
		host.warn('[sandbox] cannot create sandbox: ${err.msg()}')
		return err
	}
	args := build_bwrap_args(host, &[]string{}, &[]string{}, permissions, none, none)
	if !probe_bwrap(host, &bwrap, &args) { return LauncherError{ status: .sandbox_probe_failed } }
	return PreparedSandbox{ bwrap: bwrap, args: args }
}

pub fn check_can_create_sandbox(host &Host, permissions SandboxPermissions) ! {
	prepared := prepare_sandbox(host, permissions)!
	drop_owned(prepared)
}

pub fn wrap_invocation['a](host &Host, bridge_program &string, permissions SandboxPermissions, writable_dirs &[]string, protected_paths &[]string, cwd ?&string, program &string, args &[]string, proxy_socket_path ?&string, validation_socket ?ValidationSocket['a]) !CommandLine {
	if permissions.network.kind == .localhost_port && proxy_socket_path == none {
		return error('restricted Linux network access requires a proxy Unix socket path')
	}
	if writable_dirs.len > max_validated_binds {
		return error('too many writable binds to validate (${writable_dirs.len} > ${max_validated_binds})')
	}
	if !permissions.allow_fs_write {
		for i := 0; i < writable_dirs.len; i++ {
			if !native_bool(host, .exists, &(*writable_dirs)[i]) {
				return error('failed to provide writable sandbox path ${lossy(&(*writable_dirs)[i])}: it no longer exists')
			}
		}
	}
	bwrap := resolve_bwrap(host)!
	defer { drop_owned(bwrap) }
	proxy_destinations := if permissions.network.kind == .localhost_port {
		[unique_proxy_socket_sandbox_path(host)]
	} else {
		[]string{}
	}
	defer { drop_owned(proxy_destinations) }
	proxy_destination := if proxy_destinations.len > 0 {
		?&string(&proxy_destinations[0])
	} else {
		?&string(none)
	}
	validation_host := if socket := validation_socket {
		?&string(socket.host_socket_path)
	} else {
		?&string(none)
	}
	validation_destination := if socket := validation_socket {
		?&string(socket.sandbox_socket_path)
	} else {
		?&string(none)
	}
	mut result := build_bwrap_args_with_sandbox_paths(host, writable_dirs, protected_paths, permissions, cwd, proxy_socket_path, proxy_destination, validation_host, validation_destination)
	result << '--'.to_owned()
	result << bridge_program.clone()
	result << launcher_flag.to_owned()
	if socket := validation_socket {
		result << lossy(socket.sandbox_socket_path)
	} else {
		result << launcher_none.to_owned()
	}
	if permissions.network.kind == .localhost_port {
		if proxy_destinations.len == 0 { return error('missing in-sandbox proxy socket path') }
		result << lossy(&proxy_destinations[0])
		result << permissions.network.port.str()
	} else {
		result << launcher_none.to_owned()
		result << launcher_none.to_owned()
	}
	if validation_socket != none {
		result << writable_dirs.len.str()
		for i := 0; i < writable_dirs.len; i++ { result << lossy(&(*writable_dirs)[i]) }
	} else {
		result << '0'.to_owned()
	}
	result << '--'.to_owned()
	result << program.clone()
	for i := 0; i < args.len; i++ { result << (*args)[i].clone() }
	if !valid_utf8(&bwrap) { return error('bwrap path contains invalid UTF-8: ${lossy(&bwrap)}') }
	return CommandLine{ program: bwrap.clone(), args: result }
}
