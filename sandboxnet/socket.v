// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxnet

import sync.arc
import strconv

fn errno(code int) IError { return error_with_code('native errno ${code}', code) }

fn append_ne16(mut bytes []u8, value u16) {
	$if little_endian {
		bytes << u8(value)
		bytes << u8(value >> 8)
	} $else {
		bytes << u8(value >> 8)
		bytes << u8(value)
	}
}

fn append_ne32(mut bytes []u8, value u32) {
	$if little_endian {
		for shift in [0, 8, 16, 24] { bytes << u8(value >> shift) }
	} $else {
		for shift in [24, 16, 8, 0] { bytes << u8(value >> shift) }
	}
}

fn ne16(bytes &[]u8) u16 {
	$if little_endian {
		return u16(bytes[0]) | (u16(bytes[1]) << 8)
	} $else {
		return (u16(bytes[0]) << 8) | u16(bytes[1])
	}
}

fn ne32(bytes &[]u8) u32 {
	$if little_endian {
		return u32(bytes[0]) | (u32(bytes[1]) << 8) | (u32(bytes[2]) << 16) | (u32(bytes[3]) << 24)
	} $else {
		return (u32(bytes[0]) << 24) | (u32(bytes[1]) << 16) | (u32(bytes[2]) << 8) | u32(bytes[3])
	}
}

// Socket addresses as the kernel lays them out.
pub fn encode_address(address SocketAddress) []u8 {
	mut bytes := []u8{}
	append_ne16(mut bytes, u16(if address.ip.family == .ipv4 { af_inet } else { af_inet6 }))
	bytes << u8(address.port >> 8)
	bytes << u8(address.port)
	if address.ip.family == .ipv4 {
		bytes << address.ip.octets[..4]
		bytes << []u8{len: 8}
	} else {
		bytes << []u8{len: 4}
		bytes << address.ip.octets[..]
		append_ne32(mut bytes, address.scope_id)
	}
	return bytes
}

pub fn decode_address(bytes &[]u8) ?SocketAddress {
	if bytes.len < 4 { return none }
	port := (u16(bytes[2]) << 8) | u16(bytes[3])
	match int(ne16(bytes[..2])) {
		af_inet {
			if bytes.len < 8 { return none }
			return SocketAddress{ ip: ipv4(bytes[4], bytes[5], bytes[6], bytes[7]), port: port }
		}
		af_inet6 {
			if bytes.len < 24 { return none }
			mut octets := [16]u8{}
			for index in 0 .. 16 { octets[index] = bytes[8 + index] }
			return SocketAddress{
				ip:       ipv6(octets)
				port:     port
				scope_id: if bytes.len >= 28 {
					ne32(bytes[24..28])
				} else {
					0
				}
			}
		}
		else { return none }
	}
}

// SAFETY: plain old data, filled in by the kernel.
// SAFETY: a sockaddr_storage-sized buffer with its length.
// SAFETY: the kernel initialized the first `length` bytes.
pub fn socket_name(socket &OwnedFd, peer bool) !SocketAddress {
	bytes := socket.kernel.get().api.name(socket.raw(), peer)!
	return decode_address(bytes[..if bytes.len < 128 { bytes.len } else { 128 }]) or { return errno(eafnosupport) }
}

// SAFETY: a correctly laid out sockaddr with its length.
pub fn connect_raw(socket &OwnedFd, address SocketAddress) ! {
	socket.kernel.get().api.connect(socket.raw(), encode_address(address))!
}

/// `connect` that may complete asynchronously (non-blocking sockets).
pub fn connect_and_wait(socket &OwnedFd, address SocketAddress, timeout_ms i64, validity &Validity) ! {
	connect_raw(socket, address) or {
		if err.code() != einprogress { return err }
		socket.kernel.get().api.wait_for(socket.raw(), pollout, timeout_ms, validity)!
		code := socket.kernel.get().api.get_option(socket.raw(), 1, 4)!
		if code != 0 { return errno(code) }
		return
	}
}

pub fn canonical(address SocketAddress) SocketAddress {
	return SocketAddress{ ip: address.ip.canonical(), port: address.port }
}

// Creating sockets in the sandbox's namespace (the helper's side).
/// Reports each datagram's destination address.
/// A `NETLINK_SOCK_DIAG` socket, for listing the namespace's sockets.
/// Not bound: the address is ignored.
/// A socket bound to `address`, which needn't belong to any interface.
// Unlike IPv4, IPv6 only binds (and sends from) addresses an
// interface has, local route or not.
// SAFETY: a correctly laid out sockaddr with its length.
// SAFETY: plain listen.
pub fn create_socket(kernel &arc.Arc[KernelHolder], kind SocketKind, address SocketAddress) !OwnedFd {
	if kind == .diagnostics {
		raw := kernel.get().api.socket(af_netlink, sock_dgram, 4)!
		return owned_fd(raw, kernel.clone())
	}
	domain := if address.ip.family == .ipv4 { af_inet } else { af_inet6 }
	raw := kernel.get().api.socket(domain, if kind == .tcp_listener {
		sock_stream
	} else {
		sock_dgram
	}, 0)!
	mut fd := owned_fd(raw, kernel.clone())
	kernel.get().api.set_option(raw, 1, 2, 1) or {
		fd.drop()
		return err
	}
	if domain == af_inet6 {
		kernel.get().api.set_option(raw, 41, 26, 1) or {
			fd.drop()
			return err
		}
		kernel.get().api.set_option(raw, 41, 78, 1) or {
			fd.drop()
			return err
		}
	}
	if kind == .udp {
		kernel.get().api.set_option(raw, if domain == af_inet6 { 41 } else { 0 }, if domain == af_inet6 {
			49
		} else {
			8
		}, 1) or {
			fd.drop()
			return err
		}
	}
	kernel.get().api.bind(raw, encode_address(address)) or {
		fd.drop()
		return err
	}
	if kind == .tcp_listener {
		kernel.get().api.listen(raw, 128) or {
			fd.drop()
			return err
		}
	}
	return fd
}

/// The address [`configure_namespace`] gives loopback besides `127.0.0.1`,
/// from TEST-NET-1 (RFC 5737), which no network routes and which is outside
/// the DNS's fake addresses.
/// Route every address to loopback, and give loopback an address that isn't
/// a loopback one. Called by the helper in its new network namespace. (Ping
/// would now get replies from every address, so the seccomp filter refuses
/// ping sockets.)
///
/// Programs such as Nix decide they're offline when no interface has an
/// address outside loopback, and then never connect, so they would never
/// reach a rule that asks. The extra address changes nothing else: every
/// address already routes back into the namespace.
pub fn configure_namespace(kernel &arc.Arc[KernelHolder]) ! {
	add_local_route(kernel, af_inet) or { return error('routing IPv4 in the network namespace: ${err}') }
	if ipv6_available(kernel) {
		add_local_route(kernel, af_inet6) or { return error('routing IPv6 in the network namespace: ${err}') }
	}
	address := ipv4(192, 0, 2, 1)
	add_loopback_address(kernel, address) or { return error('adding ${address} to the namespace loopback: ${err}') }
}

/// The DNS sockets for a new namespace: UDP and TCP on port 53 of every
/// address.
pub fn create_dns_sockets(kernel &arc.Arc[KernelHolder]) ![]OwnedFd {
	mut addresses := [SocketAddress{ ip: ipv4(0, 0, 0, 0), port: dns_port }]
	if ipv6_available(kernel) { addresses << SocketAddress{ ip: ipv6([16]u8{}), port: dns_port } }
	mut sockets := []OwnedFd{}
	for kind in [SocketKind.udp, .tcp_listener] {
		for address in addresses {
			fd := create_socket(kernel, kind, address) or {
				for mut socket in sockets { socket.drop() }
				return error('creating DNS ${kind} socket at ${address}: ${err}')
			}
			sockets << fd
		}
	}
	return sockets
}

pub fn ipv6_available(kernel &arc.Arc[KernelHolder]) bool {
	return kernel.get().api.exists('/proc/net/if_inet6')
}

/// The size of a netlink message header, `struct nlmsghdr`.
// SAFETY: valid NUL-terminated name.
pub fn loopback_index(kernel &arc.Arc[KernelHolder]) !u32 {
	return kernel.get().api.interface_index('lo')
}

/// Starts a netlink request of `message_type` whose body is `body_len`
/// bytes long.
// struct nlmsghdr
pub fn netlink_request(message_type u16, body_len int) []u8 {
	mut message := []u8{cap: netlink_header + body_len}
	append_ne32(mut message, u32(netlink_header + body_len))
	append_ne16(mut message, message_type)
	append_ne16(mut message, 1 | 4 | 1024 | 512)
	append_ne32(mut message, 1)
	append_ne32(mut message, 0)
	return message
}

/// `ip address add <address>/32 dev lo`.
// struct ifaddrmsg: one host address, scoped like a real interface's.
// struct rtattr
pub fn add_loopback_address(kernel &arc.Arc[KernelHolder], address IpAddress) ! {
	mut request := netlink_request(20, 8 + 2 * 8)
	request << [u8(af_inet), 32, 0, 0]
	append_ne32(mut request, loopback_index(kernel)!)
	for kind in [u16(2), 1] {
		append_ne16(mut request, 8)
		append_ne16(mut request, kind)
		request << address.octets[..4]
	}
	send_netlink_request(kernel, request)!
}

/// `ip route add local <family's whole space> dev lo table local`.
// struct rtmsg: no destination prefix bits, i.e. every address.
// struct rtattr: RTA_OIF
pub fn add_local_route(kernel &arc.Arc[KernelHolder], family int) ! {
	mut request := netlink_request(24, 12 + 8)
	request << [u8(family), 0, 0, 0, 255, 3, 254, 2]
	append_ne32(mut request, 0)
	append_ne16(mut request, 8)
	append_ne16(mut request, 4)
	append_ne32(mut request, loopback_index(kernel)!)
	send_netlink_request(kernel, request)!
}

/// Sends one request to the kernel's routing netlink and waits for its
/// acknowledgement.
// SAFETY: sending a buffer we own; netlink addresses the kernel by
// default.
// SAFETY: receiving into a buffer we own.
// An NLMSG_ERROR acknowledgement: the header, then a negated errno.
pub fn send_netlink_request(kernel &arc.Arc[KernelHolder], message &[]u8) ! {
	mut socket := owned_fd(kernel.get().api.socket(af_netlink, sock_raw, 0)!, kernel.clone())
	defer { socket.drop() }
	kernel.get().api.send(socket.raw(), message)!
	// Rust reads the fixed initialized reply buffer rather than the received
	// length; preserve its zero-fill behavior for short acknowledgements.
	received := kernel.get().api.receive(socket.raw(), 1024)!
	mut reply := []u8{len: 1024}
	for index in 0 .. if received.len < 1024 { received.len } else { 1024 } {
		reply[index] = received[index]
	}
	if ne16(reply[4..6]) != 2 { return errno(eproto) }
	code := i32(ne32(reply[netlink_header..netlink_header + 4]))
	if code != 0 { return errno(-code) }
}

/// Serve the supervisor's [`FactoryRequest`]s until it hangs up (the
/// helper's side).
pub fn serve_factory(input OwnedFd) {
	mut socket := input
	defer { socket.drop() }
	for {
		mut packet := socket.kernel.get().api.factory_receive(socket.raw(), true, &socket.kernel) or {
			socket.kernel.get().api.log('zed sandbox: ${err}')
			return
		}
		for mut fd in packet.fds { fd.drop() }
		packet.fds = []OwnedFd{}
		if packet.eof { return }
		request := packet.request
		mut descriptors := []OwnedFd{}
		mut response := FactoryResponse{ kind: .failed, native_errno: eio }
		if request.kind == .create_socket {
			created := create_socket(&socket.kernel, request.socket_kind, request.address) or {
				response = FactoryResponse{
					kind:         .failed
					native_errno: if err.code() != 0 {
						err.code()
					} else {
						eio
					}
				}
				socket.kernel.get().api.factory_send_response(socket.raw(), response, []int{}) or {
					socket.kernel.get().api.log('zed sandbox: ${err}')
					return
				}
				continue
			}
			descriptors << created
			response = FactoryResponse{ kind: .created }
		} else {
			raw := socket.kernel.get().api.pidfd_getfd(request.pid, request.fd) or {
				response = FactoryResponse{
					kind:         .failed
					native_errno: if err.code() != 0 {
						err.code()
					} else {
						eio
					}
				}
				socket.kernel.get().api.factory_send_response(socket.raw(), response, []int{}) or {
					socket.kernel.get().api.log('zed sandbox: ${err}')
					return
				}
				continue
			}
			descriptors << owned_fd(raw, socket.kernel.clone())
			response = FactoryResponse{ kind: .fetched }
		}
		socket.kernel.get().api.factory_send_response(socket.raw(), response, [descriptors[0].raw()]) or {
			for mut fd in descriptors { fd.drop() }
			socket.kernel.get().api.log('zed sandbox: ${err}')
			return
		}
		for mut fd in descriptors { fd.drop() }
	}
}

/// `struct inet_diag_msg`: family, state, timer, retransmits, then
/// `inet_diag_sockid` (source port and address, in network order), ...,
/// and the inode at offset 68.
pub fn parse_diagnosed(message &[]u8) ?DiagnosedSocket {
	if message.len < 72 { return none }
	port := (u16(message[4]) << 8) | u16(message[5])
	mut ip := IpAddress{}
	if int(message[0]) == af_inet {
		ip = ipv4(message[8], message[9], message[10], message[11])
	} else if int(message[0]) == af_inet6 {
		mut bytes := [16]u8{}
		for index in 0 .. 16 { bytes[index] = message[8 + index] }
		ip = ipv6(bytes)
	} else {
		return none
	}
	return DiagnosedSocket{ local: SocketAddress{ ip: ip.canonical(), port: port }, inode: u64(ne32(message[68..72])) }
}

/// One line of `/proc/net/{tcp,udp}{,6}`: addresses are hex words in host
/// byte order.
pub fn parse_proc_socket(line string) ?ProcSocket {
	fields := line.fields()
	if fields.len < 4 { return none }
	parts := fields[1].split(':')
	if parts.len != 2 { return none }
	port := strconv.parse_uint(parts[1], 16, 16) or { return none }
	mut octets := []u8{}
	for start := 0; start < parts[0].len; start += 8 {
		end := if start + 8 < parts[0].len { start + 8 } else { parts[0].len }
		word := strconv.parse_uint(parts[0][start..end], 16, 32) or { return none }
		append_ne32(mut octets, u32(word))
	}
	mut ip := IpAddress{}
	if octets.len == 4 {
		ip = ipv4(octets[0], octets[1], octets[2], octets[3])
	} else if octets.len == 16 {
		mut bytes := [16]u8{}
		for index in 0 .. 16 { bytes[index] = octets[index] }
		ip = ipv6(bytes)
	} else {
		return none
	}
	return ProcSocket{ local: SocketAddress{ ip: ip.canonical(), port: u16(port) }, state: fields[3] }
}

/// The sockets in `pid`'s network namespace from `/proc/<pid>/net/<table>`
/// and its IPv6 counterpart, with canonical addresses.
pub fn proc_sockets(kernel &arc.Arc[KernelHolder], pid int, table string) []ProcSocket {
	mut sockets := []ProcSocket{}
	for name in [table, '${table}6'] {
		contents := kernel.get().api.read_file('/proc/${pid}/net/${name}') or { continue }
		lines := contents.split_into_lines()
		for index in 1 .. lines.len {
			socket := parse_proc_socket(lines[index]) or { continue }
			sockets << socket
		}
	}
	return sockets
}

// SAFETY: `as_ptr` and `len` describe the storage's initialized sockaddr.
pub fn storage_address(storage &[]u8) ?SocketAddress { return decode_address(storage) }

pub struct OptionalDatagram {
pub:
	value ?Datagram
}

// UDP.
/// The address it was sent to (any address reaches a wildcard socket).
/// Receive into `buffer` from a [`SocketKind::Udp`] socket. `None` for a
/// datagram without addresses (as after shutting the socket down).
// `s_addr` holds the address's bytes in network order.
pub fn receive_datagram(socket &OwnedFd, mut buffer []u8) !OptionalDatagram {
	message := socket.kernel.get().api.receive_message(socket.raw(), buffer.len)!
	if message.payload.len > buffer.len { return errno(eproto) }
	for index in 0 .. message.payload.len { buffer[index] = message.payload[index] }
	mut destinations := []IpAddress{}
	for control in message.control { destinations = [control.address] }
	source := storage_address(message.source) or { return OptionalDatagram{} }
	if destinations.len == 0 { return OptionalDatagram{} }
	return OptionalDatagram{ value: Datagram{ length: message.payload.len, source: source, destination: destinations[0] } }
}

/// Send `payload` to `to` from address `from` (which no interface needs to
/// have: every address is local in the sandbox).
pub fn send_datagram(socket &OwnedFd, payload &[]u8, to SocketAddress, from IpAddress) ! {
	socket.kernel.get().api.send_message(socket.raw(), payload, encode_address(to), PacketInfo{ family: from.family, address: from }, true)!
}
