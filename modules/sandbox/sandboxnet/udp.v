// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxnet

import sync.arc

fn flow_key(source SocketAddress, destination SocketAddress) string {
	return '${source}|${destination}'
}

// A previous reply bounced (ICMP unreachable).
pub fn serve_udp_port(services &arc.Arc[Services], execution &arc.Arc[Execution], socket &arc.Arc[OwnedFd], port u16) {
	mut buffer := []u8{len: max_datagram_size}
	for !execution.get().network.is_closed() {
		received := receive_datagram(socket.get(), mut buffer) or {
			if err.code() in [eintr, econnrefused, ehostunreach] { continue }
			services.get().kernel.get().api.log('zed sandbox supervisor: receiving UDP on port ${port}: ${err}')
			return
		}
		datagram := received.value or { continue }
		destination := SocketAddress{ ip: datagram.destination, port: port }
		relay_datagram(services, execution, socket, datagram.source, destination, buffer[..datagram.length])
	}
}

// UDP is lossy: a failed send is a lost datagram.
pub fn relay_datagram(services &arc.Arc[Services], execution &arc.Arc[Execution], socket &arc.Arc[OwnedFd], source SocketAddress, destination SocketAddress, payload &[]u8) {
	key := flow_key(source, destination)
	mut state := unsafe { execution.get().network.state.get() }
	mut map_guard := lock(&state.flows_lock)
	mut owners := []arc.Arc[Flow]{}
	if key in state.flows {
		owners << state.flows[key].clone()
	} else {
		flow := new_flow(services.get().kernel.clone())
		state.flows[key] = flow.clone()
		spawn_thread(services, 'zed-sandbox-udp-flow', Job{ kind: .flow, services: [services.clone()], execution: [execution.clone()], sockets: [socket.clone()], flows: [flow.clone()], source: source, destination: destination })
		owners << flow
	}
	map_guard.drop()
	defer {
		for mut owner in owners { owner.drop() }
	}
	owners[0].get().touch()
	mut flow := unsafe { owners[0].get() }
	mut guard := lock(&flow.mutex)
	defer { guard.drop() }
	match flow.state {
		.pending {
			if flow.queue.len < max_queued_datagrams { flow.queue << payload.clone() }
		}
		.open {
			if flow.upstream.len > 0 {
				fd := flow.upstream[0].get()
				fd.kernel.get().api.send(fd.raw(), payload) or {}
			}
		}
		.denied {}
	}
}

/// Decide a new flow, then relay its replies until it goes idle.
// Replies come from where the command sent to.
// Timeouts, and ICMP errors from the far end.
pub fn run_flow(services &Services, execution &Execution, socket &OwnedFd, source SocketAddress, destination SocketAddress, flow &arc.Arc[Flow]) {
	mut opened := []OwnedFd{}
	upstream := open_flow(services, execution, source, destination) or {
		mut value := unsafe { flow.get() }
		mut guard := lock(&value.mutex)
		value.state = .denied
		value.queue = [][]u8{}
		for mut fd in value.upstream { fd.drop() }
		value.upstream = []arc.Arc[OwnedFd]{}
		guard.drop()
		denied := services.kernel.get().api.now_ms()
		for !execution.network.is_closed() && services.kernel.get().api.now_ms() - denied < denied_flow_timeout {
			services.kernel.get().api.sleep_ms(250)
		}
		remove_current_flow(&execution.network, source, destination, flow)
		return
	}
	opened << upstream
	owner := arc.new(opened.pop())
	mut value := unsafe { flow.get() }
	mut guard := lock(&value.mutex)
	mut queued := [][]u8{}
	if value.state == .pending {
		queued = value.queue
		value.queue = [][]u8{}
	}
	for mut fd in value.upstream { fd.drop() }
	value.upstream = [owner.clone()]
	value.state = .open
	guard.drop()
	for payload in queued { owner.get().kernel.get().api.send(owner.get().raw(), payload) or {} }
	for !execution.network.is_closed() && flow.get().idle() < flow_idle_timeout {
		payload := owner.get().kernel.get().api.receive(owner.get().raw(), max_datagram_size) or { continue }
		flow.get().touch()
		send_datagram(socket, payload, source, destination.ip) or {}
	}
	remove_current_flow(&execution.network, source, destination, flow)
}

fn remove_current_flow(network &Network, source SocketAddress, destination SocketAddress, flow &arc.Arc[Flow]) {
	mut state := unsafe { network.state.get() }
	mut guard := lock(&state.flows_lock)
	defer { guard.drop() }
	key := flow_key(source, destination)
	if key in state.flows && arc.ptr_eq(unsafe { &state.flows[key] }, flow) {
		state.flows.delete(key)
	}
}

pub fn open_flow(services &Services, execution &Execution, source SocketAddress, destination SocketAddress) !OwnedFd {
	target := canonical(destination)
	host := destination_host(&execution.policy, target.ip) or { return errno(econnrefused) }
	validity := Validity(NetworkValidity{ network: execution.network.clone() })
	caller := Caller{ tid: udp_sender(&execution.network, &execution.tree, source), still_valid: &validity }
	request := AccessRequest{ host: host.clone(), port: target.port, protocol: .udp }
	if !services.authorizer.authorize(&execution.policy, &request, caller.tid, caller.still_valid) {
		return errno(eacces)
	}
	mut permitted := []SocketAddress{}
	for address in upstream_addresses(&services.kernel, &host, target.port)! {
		if may_reach(services, &execution.policy, &host, address, .udp, &caller) {
			permitted << address
			break
		}
	}
	if permitted.len == 0 { return errno(eacces) }
	address := permitted[0]
	domain := if address.ip.family == .ipv4 { af_inet } else { af_inet6 }
	local := SocketAddress{
		ip: if address.ip.family == .ipv4 {
			ipv4(0, 0, 0, 0)
		} else {
			ipv6([16]u8{})
		}
	}
	mut upstream := owned_fd(services.kernel.get().api.socket(domain, sock_dgram, 0)!, services.kernel.clone())
	services.kernel.get().api.bind(upstream.raw(), encode_address(local)) or {
		upstream.drop()
		return err
	}
	connect_raw(&upstream, address) or {
		upstream.drop()
		return err
	}
	services.kernel.get().api.set_read_timeout(upstream.raw(), 1000) or {
		upstream.drop()
		return err
	}
	return upstream
}

/// The process that owns the sandbox socket bound to `source`, for prompts
/// and denial reports; the helper if it can't be found.
pub fn udp_sender(network &Network, tree &ProcessTree, source SocketAddress) int {
	target := canonical(source)
	sockets := network.diagnose(17, u32(0xffffffff)) or { return tree.helper }
	mut inodes := []u64{}
	for socket in sockets {
		if socket.local == target || (socket.local.ip.is_unspecified() && socket.local.port == target.port) {
			inodes << socket.inode
			break
		}
	}
	if inodes.len == 0 { return tree.helper }
	link := 'socket:[${inodes[0]}]'
	for pid in tree.members {
		links := network.state.get().factory.kernel.get().api.read_links('/proc/${pid}/fd') or { continue }
		for target_link in links { if target_link == link { return pid } }
	}
	return tree.helper
}
