module sandboxbroker

pub struct SocketTarget implements Drop {
pub:
	present bool
	domain  int
mut:
	handles []OwnedFd
}

pub fn (value &'a SocketTarget) socket['a]() &'a OwnedFd { return &value.handles[0] }

@[markused]
pub fn (mut value SocketTarget) drop() { value.handles = []OwnedFd{} }

pub fn (broker &Broker) target_socket(fd int) !SocketTarget {
	shared_state := broker.shared_state
	value := shared_state.services.get().api.fetch_fd(broker.execution.id, broker.tgid()!, fd) or {
		if err.code() == ebadf { return SocketTarget{} }
		return err
	}
	mut target := SocketTarget{ handles: [own_fd(&shared_state.native, value)] }
	if !broker.request.still_valid() {
		target.drop()
		return errno(esrch)
	}
	domain := shared_state.native.get().api.socket_option(value, .domain) or {
		target.drop()
		return SocketTarget{}
	}
	return SocketTarget{ present: true, domain: domain, handles: [target.handles.pop()] }
}

pub fn (broker &Broker) bind(fd int, address u64, length u32) !Response {
	mut target := broker.target_socket(fd)!
	defer { target.drop() }
	if target.present && target.domain == af_unix {
		return broker.unix_address_call(target.socket(), address, length, .bind)
	}
	return continue_response()
}

pub fn (broker &Broker) connect(fd int, address u64, length u32) !Response {
	mut target := broker.target_socket(fd)!
	defer { target.drop() }
	if !target.present { return continue_response() }
	if target.domain == af_unix {
		return broker.unix_address_call(target.socket(), address, length, .connect)
	}
	if target.domain != af_inet && target.domain != af_inet6 { return continue_response() }
	count := int(if length < 128 { length } else { 128 })
	if address == 0 || count == 0 { return continue_response() }
	bytes := broker.request.read_bytes(address, count)!
	shared_state := broker.shared_state
	services := shared_state.services.get()
	destination := services.api.decode_address(&bytes) or { return continue_response() }
	api := shared_state.native.get()
	type_ := api.api.socket_option(target.socket().raw(), .socket_type)!
	protocol := api.api.socket_option(target.socket().raw(), .protocol)!
	if type_ == sock_stream && (protocol == ipproto_tcp || protocol == ipproto_mptcp) {
		outcome := services.api.connect_tcp(broker.execution.id, target.socket(), &destination, broker.request.tid, broker.request.listener, broker.request.id)!
		return if outcome == .relayed { success_response() } else { continue_response() }
	}
	if type_ == sock_dgram && protocol == ipproto_udp {
		services.api.connect_udp(broker.execution.id, &destination)
	}
	return continue_response()
}

pub fn (broker &Broker) unix_address_call(socket &OwnedFd, address u64, length u32, call UnixCall) !Response {
	if address == 0 { return errno(efault) }
	if length < 2 || length > 110 { return errno(einval) }
	bytes := broker.request.read_bytes(address, int(length))!
	mut family := u16(0)
	$if little_endian {
		family = u16(bytes[0]) | u16(bytes[1]) << 8
	} $else {
		family = u16(bytes[0]) << 8 | u16(bytes[1])
	}
	if int(family) != af_unix { return errno(einval) }
	mut output := bytes.clone()
	mut held := []OwnedFd{}
	defer { held = []OwnedFd{} }
	if bytes.len > 2 && bytes[2] != 0 {
		mut end := bytes.len
		for i in 2 .. bytes.len {
			if bytes[i] == 0 {
				end = i
				break
			}
		}
		raw := bytes[2..end].clone()
		mut through := ''.to_owned()
		if call == .connect {
			mut resolved := broker.resolve_bytes(.sandbox, at_fdcwd, &raw, ResolveMode{ kind: .object, follow: true })!
			defer { resolved.drop() }
			if resolved.kind != .object { return errno(enoent) }
			stat := broker.shared_state.native.get().api.fstat(resolved.fd().raw())!
			if stat.mode & s_ifmt != s_ifsock { return errno(econnrefused) }
			maybe_path := broker.object_path(resolved.fd())!
			if !maybe_path.present { return errno(econnrefused) }
			path := maybe_path.value.clone()
			broker.authorize(&[RequestedAccess{ permission: .connect, path: path.clone() }])!
			through = proc_self_fd(resolved.fd())
			held << resolved.handles.pop()
		} else {
			mut entry := broker.entry_bytes(at_fdcwd, &raw, eaddrinuse)!
			defer { entry.drop() }
			broker.authorize(&[RequestedAccess{ permission: .write, path: entry.path.clone() }])!
			parent := proc_self_fd(entry.parent())
			through = join_path(&parent, &entry.name)
			held << entry.handles.pop()
		}
		if through.len >= 108 { return errno(enametoolong) }
		output = bytes[..2].clone()
		output << through.bytes()
		output << u8(0)
	}
	broker.shared_state.native.get().api.unix_call(socket.raw(), &output, call)!
	return success_response()
}
