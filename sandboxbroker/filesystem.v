module sandboxbroker

pub fn (broker &Broker) open_file(dirfd int, path_arg int, flags int, mode u32) !Response {
	access_mode := flags & o_accmode
	reads := access_mode != o_wronly
	writes := access_mode != o_rdonly || flags & (o_creat | o_trunc) != 0
	exclusive := flags & (o_creat | o_excl) == (o_creat | o_excl)
	follow := flags & o_nofollow == 0 && !exclusive
	cloexec := flags & o_cloexec != 0
	view := if writes { View.host } else { View.sandbox }
	mut resolved := broker.resolve(view, dirfd, path_arg, ResolveMode{ kind: .object, follow: follow })!
	defer { resolved.drop() }
	api := broker.shared_state.native.get()
	if resolved.kind == .object {
		if exclusive { return errno(eexist) }
		object := resolved.fd()
		stat := api.api.fstat(object.raw())!
		if stat.mode & s_ifmt == s_iflnk { return errno(eloop) }
		maybe_path := broker.object_path(object)!
		if !maybe_path.present { return install_response(reopen(object, flags)!, cloexec) }
		path := maybe_path.value.clone()
		mut checks := []RequestedAccess{}
		if writes { checks << RequestedAccess{ permission: .write, path: path.clone() } }
		if reads && stat.mode & s_ifmt != s_ifdir {
			checks << RequestedAccess{ permission: .read, path: path.clone() }
		}
		broker.authorize(&checks)!
		fd := if is_controlling_terminal_device(&stat) {
			broker.open_controlling_terminal(flags)!
		} else {
			reopen(object, flags)!
		}
		return install_response(fd, cloexec)
	}
	if flags & o_creat == 0 { return errno(enoent) }
	path := broker.entry_path(resolved.fd(), &resolved.name)!
	mut checks := [RequestedAccess{ permission: .write, path: path.clone() }]
	if reads { checks << RequestedAccess{ permission: .read, path: path.clone() } }
	broker.authorize(&checks)!
	creation_mode := mode & 0o7777 & ~broker.request.umask()
	created := api.api.open_at(resolved.fd().raw(), &resolved.name, flags | o_excl | o_nofollow | o_noctty, creation_mode) or {
		if err.code() == eexist && !exclusive {
			fd := api.api.open_at(resolved.fd().raw(), &resolved.name, flags & ~o_creat | o_nofollow | o_noctty, 0)!
			return install_response(own_fd(&broker.shared_state.native, fd), cloexec)
		}
		return err
	}
	mut holders := [own_fd(&broker.shared_state.native, created)]
	defer { holders = []OwnedFd{} }
	api.api.filesystem(&FsCall{ kind: .fchmod, fd: holders[0].raw(), mode: creation_mode })!
	return install_response(holders.pop(), cloexec)
}

pub fn (broker &Broker) open_controlling_terminal(flags int) !OwnedFd {
	api := broker.shared_state.native.get()
	device := api.api.controlling_terminal(broker.tgid()!) or { Device{} }
	path := if device.major >= 136 && device.major <= 143 {
		'/dev/pts/${(device.major - 136) * 256 + device.minor}'
	} else if device.major == 4 && device.minor < 64 {
		'/dev/tty${device.minor}'
	} else {
		return errno(enxio)
	}
	fd := api.api.open(&path, flags & ~(o_creat | o_excl | o_trunc) | o_noctty, 0)!
	return own_fd(&broker.shared_state.native, fd)
}

pub fn (broker &Broker) mkdir(dirfd int, path_arg int, mode u32) !Response {
	mut entry := broker.entry(dirfd, path_arg)!
	defer { entry.drop() }
	broker.refuse_existing_entry(entry.parent(), &entry.name)!
	broker.authorize(&[RequestedAccess{ permission: .write, path: entry.path.clone() }])!
	creation_mode := mode & 0o7777 & ~broker.request.umask()
	api := broker.shared_state.native.get()
	api.api.filesystem(&FsCall{ kind: .mkdirat, fd: entry.parent().raw(), path: entry.name.clone(), mode: creation_mode })!
	api.api.filesystem(&FsCall{ kind: .fchmodat, fd: entry.parent().raw(), path: entry.name.clone(), mode: creation_mode })!
	return success_response()
}

pub fn (broker &Broker) unlink(dirfd int, path_arg int, flags int) !Response {
	mut entry := broker.entry(dirfd, path_arg)!
	defer { entry.drop() }
	broker.authorize(&[RequestedAccess{ permission: .write, path: entry.path.clone() }])!
	broker.shared_state.native.get().api.filesystem(&FsCall{ kind: .unlinkat, fd: entry.parent().raw(), path: entry.name.clone(), flags: flags })!
	return success_response()
}

pub fn (broker &Broker) rename(old PathArg, new PathArg, flags u32) !Response {
	mut source := broker.entry(old.dirfd, old.index)!
	defer { source.drop() }
	mut destination := broker.entry(new.dirfd, new.index)!
	defer { destination.drop() }
	broker.authorize(&[
		RequestedAccess{ permission: .write, path: source.path.clone() },
		RequestedAccess{ permission: .write, path: destination.path.clone() },
	])!
	broker.check_move(source.parent(), &source.name, &source.path, &destination.path)!
	if flags & rename_exchange != 0 {
		broker.check_move(destination.parent(), &destination.name, &destination.path, &source.path)!
	}
	broker.shared_state.native.get().api.filesystem(&FsCall{ kind: .renameat2, fd: source.parent().raw(), path: source.name.clone(), other_fd: destination.parent().raw(), other_path: destination.name.clone(), flags: int(flags) })!
	return success_response()
}

pub fn (broker &Broker) link(old PathArg, new PathArg, flags int) !Response {
	if flags & at_empty_path != 0 { return errno(eperm) }
	mut destination := broker.entry(new.dirfd, new.index)!
	defer { destination.drop() }
	broker.refuse_existing_entry(destination.parent(), &destination.name)!
	api := broker.shared_state.native.get()
	if flags & at_symlink_follow != 0 {
		mut resolved := broker.resolve(.host, old.dirfd, old.index, ResolveMode{ kind: .object, follow: true })!
		defer { resolved.drop() }
		if resolved.kind != .object { return errno(enoent) }
		maybe_source := broker.object_path(resolved.fd())!
		if !maybe_source.present { return errno(enoent) }
		source := maybe_source.value.clone()
		broker.check_link_source(&source, &destination.path)!
		api.api.filesystem(&FsCall{ kind: .linkat, fd: at_fdcwd, path: proc_self_fd(resolved.fd()), other_fd: destination.parent().raw(), other_path: destination.name.clone(), flags: at_symlink_follow })!
	} else {
		mut source := broker.entry(old.dirfd, old.index)!
		defer { source.drop() }
		broker.check_link_source(&source.path, &destination.path)!
		api.api.filesystem(&FsCall{ kind: .linkat, fd: source.parent().raw(), path: source.name.clone(), other_fd: destination.parent().raw(), other_path: destination.name.clone() })!
	}
	return success_response()
}

pub fn (broker &Broker) symlink(content_arg int, link PathArg) !Response {
	content := broker.request.read_string(content_arg)!.bytestr()
	mut entry := broker.entry(link.dirfd, link.index)!
	defer { entry.drop() }
	broker.refuse_existing_entry(entry.parent(), &entry.name)!
	broker.authorize(&[RequestedAccess{ permission: .write, path: entry.path.clone() }])!
	broker.shared_state.native.get().api.filesystem(&FsCall{ kind: .symlinkat, fd: entry.parent().raw(), path: entry.name.clone(), other_path: content })!
	return success_response()
}

// The owned operation record is the FnOnce capture; the object remains held
// until the native operation returns, including every error branch.
pub fn (broker &Broker) with_object(dirfd int, path_arg int, follow bool, operation FsCall) !Response {
	mut resolved := broker.resolve(.host, dirfd, path_arg, ResolveMode{ kind: .object, follow: follow })!
	defer { resolved.drop() }
	if resolved.kind != .object { return errno(enoent) }
	maybe_path := broker.object_path(resolved.fd())!
	if !maybe_path.present { return errno(eperm) }
	path := maybe_path.value.clone()
	broker.authorize(&[RequestedAccess{ permission: .write, path: path.clone() }])!
	call := FsCall{ kind: operation.kind, fd: at_fdcwd, path: proc_self_fd(resolved.fd()), mode: operation.mode, flags: operation.flags, length: operation.length, times: operation.times.clone() }
	broker.shared_state.native.get().api.filesystem(&call)!
	return success_response()
}

pub fn (broker &Broker) chmod(dirfd int, path_arg int, mode u32) !Response {
	return broker.with_object(dirfd, path_arg, true, FsCall{ kind: .fchmodat, mode: mode })
}

pub fn (broker &Broker) truncate(length i64) !Response {
	return broker.with_object(at_fdcwd, 0, true, FsCall{ kind: .truncate, length: length })
}

pub fn (broker &Broker) access(dirfd int, path_arg int, mode int, flags int) !Response {
	return broker.with_object(dirfd, path_arg, flags & at_symlink_nofollow == 0, FsCall{ kind: .faccessat, mode: u32(mode), flags: flags & at_eaccess })
}

pub fn (broker &Broker) utimens() !Response {
	request := broker.request
	mut times := []TimeSpec{}
	if request.args[2] != 0 {
		bytes := request.read_bytes(request.args[2], 32)!
		times << TimeSpec{ seconds: native_i64(&bytes, 0), nanoseconds: native_i64(&bytes, 8) }
		times << TimeSpec{ seconds: native_i64(&bytes, 16), nanoseconds: native_i64(&bytes, 24) }
	}
	return broker.with_object(request.int_arg(0), 1, request.int_arg(3) & at_symlink_nofollow == 0, FsCall{ kind: .utimensat, times: times })
}

fn native_i64(bytes &[]u8, start int) i64 {
	mut value := u64(0)
	$if little_endian {
		for i in 0 .. 8 { value |= u64(bytes[start + i]) << u32(i * 8) }
	} $else {
		for i in 0 .. 8 { value = (value << 8) | u64(bytes[start + i]) }
	}
	return i64(value)
}
