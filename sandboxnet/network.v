// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxnet

import sync.arc

pub fn (network &Network) create(kind SocketKind, address SocketAddress) !OwnedFd {
	state := network.state.get()
	mut guard := lock(&state.factory_lock)
	defer { guard.drop() }
	state.factory.kernel.get().api.factory_send_request(state.factory.raw(), FactoryRequest{ kind: .create_socket, socket_kind: kind, address: address }) or { return errno(enetdown) }
	mut packet := state.factory.kernel.get().api.factory_receive(state.factory.raw(), false, &state.factory.kernel) or { return errno(enetdown) }
	if !packet.eof && packet.response.kind == .created && packet.fds.len == 1 {
		return packet.fds.pop()
	}
	for mut fd in packet.fds { fd.drop() }
	if !packet.eof && packet.response.kind == .failed { return errno(packet.response.native_errno) }
	return errno(enetdown)
}

/// A duplicate of process `pid`'s descriptor `fd`, fetched by the helper:
/// the supervisor may not fetch it itself (see [`FactoryRequest::FetchFd`]).
pub fn (network &Network) fetch_fd(pid int, fd int) !OwnedFd {
	state := network.state.get()
	mut guard := lock(&state.factory_lock)
	defer { guard.drop() }
	state.factory.kernel.get().api.factory_send_request(state.factory.raw(), FactoryRequest{ kind: .fetch_fd, pid: pid, fd: fd }) or { return errno(enetdown) }
	mut packet := state.factory.kernel.get().api.factory_receive(state.factory.raw(), false, &state.factory.kernel) or { return errno(enetdown) }
	if !packet.eof && packet.response.kind == .fetched && packet.fds.len == 1 {
		return packet.fds.pop()
	}
	for mut value in packet.fds { value.drop() }
	if !packet.eof && packet.response.kind == .failed { return errno(packet.response.native_errno) }
	return errno(enetdown)
}

/// The namespace's IPv4 and IPv6 sockets of `protocol` in any of
/// `states` (a bit per TCP state), from `NETLINK_SOCK_DIAG`. Unlike
/// `/proc/net/tcp`, which walks the whole host's connection table, a
/// listening-state query only walks listeners.
// struct nlmsghdr, then struct inet_diag_req_v2 with a zeroed
// inet_diag_sockid: dump everything in `states`.
// SAFETY: sending a buffer we own.
// SAFETY: receiving into a buffer we own.
// Messages are 4-byte aligned.
pub fn (network &Network) diagnose(protocol u8, states u32) ![]DiagnosedSocket {
	mut state := unsafe { network.state.get() }
	mut guard := lock(&state.diagnostics_lock)
	defer { guard.drop() }
	if state.diagnostics.len == 0 {
		state.diagnostics << network.create(.diagnostics, SocketAddress{ ip: ipv4(0, 0, 0, 0) })!
	}
	if state.diagnostics.len == 0 { return errno(enetdown) }
	socket := &state.diagnostics[0]
	mut sockets := []DiagnosedSocket{}
	for family in [u8(af_inet), u8(af_inet6)] {
		mut request := []u8{cap: 72}
		append_ne32(mut request, 72)
		append_ne16(mut request, 20)
		append_ne16(mut request, 1 | 768)
		append_ne32(mut request, 1)
		append_ne32(mut request, 0)
		request << [family, protocol, 0, 0]
		append_ne32(mut request, states)
		request << []u8{len: 48}
		socket.kernel.get().api.send(socket.raw(), request)!
		mut done := false
		for !done {
			buffer := socket.kernel.get().api.receive(socket.raw(), 32 * 1024)!
			mut position := 0
			for buffer.len - position >= netlink_header {
				length := int(ne32(buffer[position..position + 4]))
				kind := int(ne16(buffer[position + 4..position + 6]))
				if length < netlink_header || length > buffer.len - position {
					return errno(eproto)
				}
				if kind == 3 {
					done = true
					break
				}
				if kind == 2 {
					code := if buffer.len - position >= netlink_header + 4 {
						i32(ne32(buffer[position + netlink_header..position + netlink_header + 4]))
					} else {
						-eproto
					}
					return errno(-code)
				}
				if diagnosed := parse_diagnosed(buffer[position + netlink_header..position + length]) {
					sockets << diagnosed
				}
				aligned := (length + 3) & ~3
				position += if aligned < buffer.len - position {
					aligned
				} else {
					buffer.len - position
				}
			}
		}
	}
	return sockets
}

/// Connect the command's `socket` to a temporary listener at
/// `destination` (where it asked to connect) and return the accepted
/// end.
// Something in the sandbox holds that exact address; the command
// will see another port as its peer's.
// In the command's own family (an IPv6 socket may have asked for an
// IPv4-mapped address).
// Something else raced to the listener (e.g. a TCP Fast Open
// `sendto`, which isn't trapped). Turn it away.
pub fn (network &Network) bridge(socket &OwnedFd, destination SocketAddress) !OwnedFd {
	target := canonical(destination)
	mut guard := lock(&network.state.get().bridge_lock)
	defer { guard.drop() }
	mut listener := network.create(.tcp_listener, target) or {
		if err.code() == eaddrinuse {
			network.create(.tcp_listener, SocketAddress{ ip: target.ip })!
		} else {
			return err
		}
	}
	defer { listener.drop() }
	port := socket_name(&listener, false)!.port
	validity := Validity(AlwaysValid{})
	connect_and_wait(socket, SocketAddress{ ip: destination.ip, port: port }, bridge_timeout, &validity)!
	command_address := canonical(socket_name(socket, false)!)
	listener.kernel.get().api.set_nonblocking(listener.raw(), true)!
	deadline := listener.kernel.get().api.now_ms() + bridge_timeout
	for {
		mut accepted := listener.kernel.get().api.accept(listener.raw(), &listener.kernel) or {
			if err.code() != eagain { return err }
			if listener.kernel.get().api.now_ms() >= deadline { return errno(etimedout) }
			listener.kernel.get().api.wait_for(listener.raw(), pollin, bridge_timeout, &validity) or {
				if err.code() != etimedout { return err }
			}
			continue
		}
		if canonical(accepted.peer) == command_address {
			accepted.socket.kernel.get().api.set_nonblocking(accepted.socket.raw(), false) or {
				accepted.socket.drop()
				return err
			}
			return accepted.socket
		}
		accepted.socket.drop()
	}
	return errno(etimedout)
}

/// The host a connection to `address` in the sandbox is for. `None` for a
/// fake address no name was given.
pub fn destination_host(policy &SandboxPolicy, address IpAddress) ?NetHost {
	if address.family == .ipv4 && policy.is_fake(address) {
		name := policy.name_for(address) or { return none }
		return NetHost{ kind: .domain, name: name }
	}
	return NetHost{ kind: .ip, ip: address }
}

// SAFETY: F_GETFL on a valid descriptor. Our duplicate shares the
// target's open file description, and so its flags.
pub fn is_nonblocking(socket &OwnedFd) !bool {
	return socket.kernel.get().api.flags(socket.raw())! & sock_nonblock != 0
}

pub fn upstream_addresses(kernel &arc.Arc[KernelHolder], host &NetHost, port u16) ![]SocketAddress {
	if host.kind == .ip { return [SocketAddress{ ip: host.ip, port: port }] }
	return kernel.get().api.resolve(host.name, port) or { return errno(ehostunreach) }
}

/// A name that resolves to a loopback or local-network address (e.g. by DNS
/// rebinding) only reaches it if the address is allowed too, or, for a
/// local-network address, the rule allowing the name says it may.
pub fn may_reach(services &Services, policy &SandboxPolicy, host &NetHost, address SocketAddress, protocol Protocol, caller &Caller) bool {
	if host.kind == .ip || policy.classify(address.ip) == .public_address { return true }
	if host.kind == .domain && policy.classify(address.ip) == .local_network && policy.name_reaches_local_network(host.name, address.port, protocol) {
		return true
	}
	request := AccessRequest{ host: NetHost{ kind: .ip, ip: address.ip.canonical() }, port: address.port, protocol: protocol }
	return services.authorizer.authorize(policy, &request, caller.tid, caller.still_valid)
}

pub fn connect_upstream(kernel &arc.Arc[KernelHolder], address SocketAddress, validity &Validity) !OwnedFd {
	domain := if address.ip.family == .ipv4 { af_inet } else { af_inet6 }
	mut socket := owned_fd(kernel.get().api.socket(domain, sock_stream | sock_nonblock, 0)!, kernel.clone())
	connect_and_wait(&socket, address, upstream_connect_timeout, validity) or {
		socket.drop()
		return err
	}
	kernel.get().api.set_nonblocking(socket.raw(), false) or {
		socket.drop()
		return err
	}
	return socket
}

/// Connect on the host to the first of `host`'s addresses that may be
/// reached and answers.
pub fn connect_host(services &Services, policy &SandboxPolicy, host &NetHost, port u16, caller &Caller) !OwnedFd {
	mut last_error := errno(ehostunreach)
	for address in upstream_addresses(&services.kernel, host, port)! {
		if !caller.still_valid.valid() { return errno(econnaborted) }
		if !may_reach(services, policy, host, address, .tcp, caller) {
			last_error = errno(eacces)
			continue
		}
		if !caller.still_valid.valid() { return errno(econnaborted) }
		socket := connect_upstream(&services.kernel, address, caller.still_valid) or {
			last_error = err
			if !caller.still_valid.valid() { break }
			continue
		}
		return socket
	}
	return last_error
}

/// Close `stream` with a reset, as a refused connection would look once
/// established.
// SAFETY: a `linger` with its length. Closing with a zero linger time
// sends a reset.
// A plain close still ends the connection.
pub fn reset(socket &OwnedFd) {
	socket.kernel.get().api.set_linger(socket.raw(), true, 0) or {
		socket.kernel.get().api.shutdown(socket.raw(), .both) or {}
	}
}

fn listens_at(local SocketAddress, target SocketAddress) bool {
	return local.port == target.port && (local.ip.is_unspecified() || target.ip.is_unspecified() || local.ip == target.ip)
}

/// Whether something in the sandbox listens where `target` (a loopback
/// address) points, so connecting there stays inside.
// Socket diagnostics unavailable (no `inet_diag`): read `/proc`.
pub fn listening_in_sandbox(network &Network, tid int, target SocketAddress) bool {
	listeners := network.diagnose(6, 1 << 10) or {
		for socket in proc_sockets(&network.state.get().factory.kernel, tid, 'tcp') {
			if socket.state == '0A' && listens_at(socket.local, target) { return true }
		}
		return false
	}
	for socket in listeners { if listens_at(socket.local, target) { return true } }
	return false
}

/// The thread a decision is made for, and whether it still waits for one.
/// Let the kernel connect: the destination is in the sandbox.
/// Connected and relayed.
/// A trapped `connect` of the TCP socket `socket` to `destination`.
// Served by the sandbox's own DNS listener.
// Holding the syscall until the host answers would freeze the
// caller's event loop for a round trip per connection. Connect it
// now and the host in the background instead; if that fails, its
// connection is reset (rather than `connect` failing).
pub fn connect_tcp(services &arc.Arc[Services], execution &arc.Arc[Execution], socket &OwnedFd, destination SocketAddress, caller &Caller) !TcpOutcome {
	target := canonical(destination)
	if target.port == dns_port { return .continue_kernel }
	if _ := socket_name(socket, true) { return errno(eisconn) }
	current := execution.get()
	if current.policy.classify(target.ip) == .loopback {
		mut guard := lock(&current.network.state.get().bridge_lock)
		inside := listening_in_sandbox(&current.network, caller.tid, target)
		guard.drop()
		if inside { return .continue_kernel }
	}
	host := destination_host(&current.policy, target.ip) or { return errno(econnrefused) }
	request := AccessRequest{ host: host.clone(), port: target.port, protocol: .tcp }
	if !services.get().authorizer.authorize(&current.policy, &request, caller.tid, caller.still_valid) {
		return errno(eacces)
	}
	if is_nonblocking(socket)! {
		inside := current.network.bridge(socket, destination)!
		services.get().executor.spawn('zed-sandbox-connect', Job{ kind: .connect, services: [services.clone()], execution: [execution.clone()], sockets: [arc.new(inside)], tid: caller.tid, host: host, port: target.port })!
		return .relayed
	}
	mut upstream := connect_host(services.get(), &current.policy, &host, target.port, caller)!
	inside := current.network.bridge(socket, destination) or {
		upstream.drop()
		return err
	}
	relay(services, inside, upstream)
	return .relayed
}

pub fn spawn_thread(services &arc.Arc[Services], name string, job Job) {
	services.get().executor.spawn(name, job) or { services.get().kernel.get().api.log('zed sandbox supervisor: starting ${name}: ${err}') }
}

/// Start serving a new execution's namespace: answer DNS on `dns_sockets`
/// and relay the UDP ports its policy names.
pub fn start(services &arc.Arc[Services], execution &arc.Arc[Execution], sockets []OwnedFd) {
	mut values := sockets
	values.reverse_in_place()
	for values.len > 0 {
		socket := values.pop()
		kind := socket.kernel.get().api.get_option(socket.raw(), 1, 3) or { 0 }
		watched := execution.get().network.watch(socket)
		spawn_thread(services, 'zed-sandbox-dns', Job{
			kind:      if kind == sock_stream {
				.dns_tcp
			} else {
				.dns_udp
			}
			services:  [services.clone()]
			execution: [execution.clone()]
			sockets:   [watched]
		})
	}
	ensure_udp_ports(services, execution)
}

/// Relay every UDP port the policy names explicitly.
pub fn ensure_udp_ports(services &arc.Arc[Services], execution &arc.Arc[Execution]) {
	for port in execution.get().policy.udp_ports() { ensure_udp_port(services, execution, port) }
}

pub fn ensure_udp_port(services &arc.Arc[Services], execution &arc.Arc[Execution], port u16) {
	network := &execution.get().network
	if port == dns_port { return }
	mut state := unsafe { network.state.get() }
	mut guard := lock(&state.ports_lock)
	if port in state.udp_ports {
		guard.drop()
		return
	}
	state.udp_ports[port] = true
	guard.drop()
	mut addresses := [SocketAddress{ ip: ipv4(0, 0, 0, 0), port: port }]
	if ipv6_available(&services.get().kernel) {
		addresses << SocketAddress{ ip: ipv6([16]u8{}), port: port }
	}
	for address in addresses {
		socket := network.create(.udp, address) or {
			services.get().kernel.get().api.log('zed sandbox supervisor: relaying UDP on ${address}: ${err}')
			continue
		}
		spawn_thread(services, 'zed-sandbox-udp', Job{ kind: .udp_port, services: [services.clone()], execution: [execution.clone()], sockets: [network.watch(socket)], port: port })
	}
}

/// A trapped `connect` of a UDP socket: the kernel does it, but datagrams
/// to that port need a relay socket first.
pub fn connect_udp(services &arc.Arc[Services], execution &arc.Arc[Execution], destination SocketAddress) {
	if execution.get().policy.udp_may_allow(destination.port) {
		ensure_udp_port(services, execution, destination.port)
	}
}

/// Copy both ways between the sandbox's end of a connection and the host's
/// until both sides have finished.
// Pass the end of the stream on; the other direction may
// still be going.
// A reset (or worse): end both directions.
pub fn relay(services &arc.Arc[Services], inside OwnedFd, outside OwnedFd) {
	inside_owner := arc.new(inside)
	outside_owner := arc.new(outside)
	spawn_thread(services, 'zed-sandbox-relay', Job{
		kind:    .relay
		sockets: [
			inside_owner.clone(),
			outside_owner.clone(),
		]
	})
	spawn_thread(services, 'zed-sandbox-relay', Job{
		kind:    .relay
		sockets: [
			outside_owner,
			inside_owner,
		]
	})
}

fn splice_retry(kernel &arc.Arc[KernelHolder], from int, to int, length int) !int {
	for {
		moved := kernel.get().api.splice(from, to, length) or {
			if err.code() != eintr { return err }
			continue
		}
		return moved
	}
	return errno(eio)
}

/// Move bytes from `from` to `to` through a pipe, without copying them
/// through userspace, until `from` ends.
// SAFETY: pipe2 fills in two descriptors.
// SAFETY: fresh descriptors that nothing else owns.
// SAFETY: splice between descriptors we hold.
pub fn splice_all(from &OwnedFd, to &OwnedFd) ! {
	mut pipes := from.kernel.get().api.pipe(&from.kernel)!
	defer {
		for mut pipe in pipes { pipe.drop() }
	}
	if pipes.len != 2 { return errno(eproto) }
	for {
		read := splice_retry(&from.kernel, from.raw(), pipes[1].raw(), 1 << 16)!
		if read == 0 { return }
		mut left := read
		for left > 0 {
			written := splice_retry(&from.kernel, pipes[0].raw(), to.raw(), left)!
			if written == 0 { return errno(epipe) }
			left -= written
		}
	}
}

pub fn (input Job) run() {
	mut job := input
	defer { job.drop() }
	match job.kind {
		.dns_tcp {
			job.services[0].get().dns.serve_tcp(job.execution[0].get(), job.sockets[0].get())
		}
		.dns_udp {
			job.services[0].get().dns.serve_udp(job.execution[0].get(), job.sockets[0].get())
		}
		.udp_port { serve_udp_port(&job.services[0], &job.execution[0], &job.sockets[0], job.port) }
		.flow {
			run_flow(job.services[0].get(), job.execution[0].get(), job.sockets[0].get(), job.source, job.destination, &job.flows[0])
		}
		.relay {
			from := job.sockets[0].get()
			to := job.sockets[1].get()
			splice_all(from, to) or {
				from.kernel.get().api.shutdown(from.raw(), .both) or {}
				to.kernel.get().api.shutdown(to.raw(), .both) or {}
				return
			}
			to.kernel.get().api.shutdown(to.raw(), .write) or {}
		}
		.connect {
			validity := Validity(NetworkValidity{ network: job.execution[0].get().network.clone() })
			caller := Caller{ tid: job.tid, still_valid: &validity }
			mut upstream := connect_host(job.services[0].get(), &job.execution[0].get().policy, &job.host, job.port, &caller) or {
				reset(job.sockets[0].get())
				return
			}
			if validity.valid() {
				outside := arc.new(upstream)
				spawn_thread(&job.services[0], 'zed-sandbox-relay', Job{
					kind:    .relay
					sockets: [
						job.sockets[0].clone(),
						outside.clone(),
					]
				})
				spawn_thread(&job.services[0], 'zed-sandbox-relay', Job{
					kind:    .relay
					sockets: [
						outside,
						job.sockets[0].clone(),
					]
				})
			} else {
				upstream.drop()
				reset(job.sockets[0].get())
			}
		}
	}
}
