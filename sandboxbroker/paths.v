module sandboxbroker

pub fn (broker &'a Broker) sandbox_root['a]() !&'a OwnedFd {
	execution := broker.execution
	rlock execution.root {
		if execution.root.handles.len > 0 { return &execution.root.handles[0] }
	}
	shared_state := broker.shared_state
	path := '/proc/${broker.request.tid}/root'
	mut held := [own_fd(&shared_state.native, shared_state.native.get().api.open(&path, o_path | o_directory, 0)!)]
	defer { held = []OwnedFd{} }
	if !broker.request.still_valid() { return errno(esrch) }
	lock execution.root {
		if execution.root.handles.len == 0 { execution.root.handles << held.pop() }
	}
	return execution.borrow_root()
}

fn (execution &'a Execution) borrow_root['a]() &'a OwnedFd {
	rlock execution.root {
		return &execution.root.handles[0]
	}
}

pub fn (broker &Broker) tgid() !int {
	status := broker.request.status() or { return errno(esrch) }
	return status.tgid
}

pub fn (broker &Broker) absolute_path(dirfd int, raw &[]u8) !string {
	if raw.len == 0 { return errno(enoent) }
	text := raw.bytestr()
	if text.starts_with('/') { return text }
	link := if dirfd == at_fdcwd {
		'/proc/${broker.request.tid}/cwd'
	} else {
		'/proc/${broker.request.tid}/fd/${dirfd}'
	}
	base := broker.shared_state.native.get().api.read_link(&link) or { return errno(ebadf) }
	if is_deleted(&base) { return errno(enoent) }
	if !base.starts_with('/') { return errno(enotdir) }
	return join_path(&base, &text)
}

pub fn (broker &Broker) resolve(view View, dirfd int, path_arg int, mode ResolveMode) !Resolved {
	raw := broker.request.read_string(path_arg)!
	return broker.resolve_bytes(view, dirfd, &raw, mode)
}

pub fn (broker &Broker) resolve_bytes(view View, dirfd int, raw &[]u8, mode ResolveMode) !Resolved {
	path := broker.absolute_path(dirfd, raw)!
	shared_state := broker.shared_state
	root := if view == .sandbox { broker.sandbox_root()! } else { &shared_state.host_root }
	spec := shared_state.services.get().api.resolve(root, broker.request, broker.execution.tree, &path, mode)!
	mut result := Resolved{ kind: spec.kind, name: spec.name.clone(), handles: [own_fd(&shared_state.native, spec.fd)] }
	if !broker.request.still_valid() {
		result.drop()
		return errno(esrch)
	}
	return result
}

pub fn (broker &Broker) object_path(object &OwnedFd) !OptionalPath {
	path := broker.shared_state.native.get().api.fd_path(object.raw())!
	if !path.starts_with('/') { return OptionalPath{} }
	if is_deleted(&path) { return errno(enoent) }
	broker.check_process_path(&path)!
	return OptionalPath{ present: true, value: path }
}

pub fn (broker &Broker) entry_path(parent &OwnedFd, name &string) !string {
	directory := broker.shared_state.native.get().api.fd_path(parent.raw())!
	if is_deleted(&directory) || !directory.starts_with('/') { return errno(enoent) }
	path := join_path(&directory, name)
	broker.check_process_path(&path)!
	return path
}

pub fn (broker &Broker) check_process_path(path &string) ! {
	api := broker.shared_state.services.get()
	if pid := api.api.proc_path_pid(path) {
		if !api.api.tree_contains(broker.execution.tree, pid) { return errno(eacces) }
	}
}

pub fn (broker &Broker) entry(dirfd int, path_arg int) !Entry {
	raw := broker.request.read_string(path_arg)!
	return broker.entry_bytes(dirfd, &raw, einval)
}

pub fn (broker &Broker) entry_bytes(dirfd int, raw &[]u8, exists int) !Entry {
	mut resolved := broker.resolve_bytes(.host, dirfd, raw, ResolveMode{ kind: .entry })!
	defer { resolved.drop() }
	if resolved.kind == .object { return errno(exists) }
	path := broker.entry_path(resolved.fd(), &resolved.name)!
	return Entry{ name: resolved.name.clone(), path: path, handles: [resolved.handles.pop()] }
}

pub fn is_deleted(path &string) bool { return path.ends_with(' (deleted)') }

pub fn is_controlling_terminal_device(stat &FileStat) bool {
	return stat.mode & s_ifmt == s_ifchr && stat.device_major == 5 && stat.device_minor == 0
}

pub fn entry_exists(parent &OwnedFd, name &string) !bool {
	parent.native.get().api.fstat_at(parent.raw(), name, at_symlink_nofollow) or {
		if err.code() == enoent { return false }
		return err
	}
	return true
}

pub fn is_directory_entry(parent &OwnedFd, name &string) !bool {
	stat := parent.native.get().api.fstat_at(parent.raw(), name, at_symlink_nofollow)!
	return stat.mode & s_ifmt == s_ifdir
}

pub fn reopen(object &OwnedFd, flags int) !OwnedFd {
	path := proc_self_fd(object)
	fd := object.native.get().api.open(&path, flags & ~(o_creat | o_excl | o_nofollow) | o_noctty, 0)!
	return own_fd(&object.native, fd)
}

fn join_path(base &string, name &string) string {
	return if base.ends_with('/') { *base + *name } else { *base + '/' + *name }
}

fn proc_self_fd(fd &OwnedFd) string { return '/proc/self/fd/${fd.raw()}' }
