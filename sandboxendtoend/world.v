// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

/// The echo peers and free ports scenarios connect to.
pub struct World implements Drop {
pub:
	tcp_allowed u16
	tcp_asked u16
	tcp_unlisted u16
	/// Allowed by policy, but nothing listens there.
	tcp_closed u16
	tcp_rebinding u16
	udp_allowed u16
	udp_unlisted u16
pub mut:
	unix_allowed string
	unix_denied string
	unix_denied_bind string
mut:
	// Kept bound, never listened: tcp_closed stays deterministically refused.
	peers []Peer
}

pub enum PeerKind { tcp unix udp closed_tcp }
pub interface PeerFactory {
	make_directory(path &string) !
	bind(kind PeerKind, path &string) !Peer
}

pub fn tcp_echo_server(factory &PeerFactory) !Peer { path := ''; return factory.bind(.tcp, &path)! }
pub fn unix_echo_server(factory &PeerFactory, path &string) !Peer { return factory.bind(.unix, path)! }
pub fn udp_echo_server(factory &PeerFactory) !Peer { path := ''; return factory.bind(.udp, &path)! }

/// A TCP socket bound to a free loopback port but never listened on:
/// connecting to it is deterministically refused.
pub fn bound_not_listening(factory &PeerFactory) !Peer { path := ''; return factory.bind(.closed_tcp, &path)! }

/// Build the world of peers and free ports under `root`.
pub fn world(root &string, factory &PeerFactory) !World {
	// A socket bound but never listened on: connecting is deterministically
	// refused. (`TcpListener::bind` listens, so its backlog would accept.)
	closed := bound_not_listening(factory)!
	factory.make_directory(root)!
	sockets := '${*root}/sockets'
	factory.make_directory(&sockets)!
	allowed_path := '${sockets}/allowed.sock'
	denied_path := '${sockets}/denied.sock'
	denied_bind := '${root.all_before_last('/')}/denied-bind.sock'
	allowed_unix := unix_echo_server(factory, &allowed_path)!
	denied_unix := unix_echo_server(factory, &denied_path)!
	allowed := tcp_echo_server(factory)!
	asked := tcp_echo_server(factory)!
	unlisted := tcp_echo_server(factory)!
	rebinding := tcp_echo_server(factory)!
	allowed_udp := udp_echo_server(factory)!
	unlisted_udp := udp_echo_server(factory)!
	closed_port := closed.port
	allowed_port := allowed.port
	asked_port := asked.port
	unlisted_port := unlisted.port
	rebinding_port := rebinding.port
	allowed_udp_port := allowed_udp.port
	unlisted_udp_port := unlisted_udp.port
	return World{
		tcp_allowed: allowed_port
		tcp_asked: asked_port
		tcp_unlisted: unlisted_port
		tcp_closed: closed_port
		tcp_rebinding: rebinding_port
		udp_allowed: allowed_udp_port
		udp_unlisted: unlisted_udp_port
		unix_allowed: allowed_path
		unix_denied: denied_path
		unix_denied_bind: denied_bind
		peers: [closed, allowed_unix, denied_unix, allowed, asked, unlisted, rebinding, allowed_udp, unlisted_udp]
	}
}

@[markused]
pub fn (mut value World) drop() {
	for value.peers.len > 0 { mut item := value.peers.pop(); item.drop() }
	value.peers = []Peer{}
	value.unix_allowed = ''
	value.unix_denied = ''
	value.unix_denied_bind = ''
}

pub fn policy_for(kind PolicyKind, home &string, world &World) Policy {
	mut rules := []FsRule{}
	mut net := []NetRule{}
	// Policies, as closures over (handler, home).
	if kind == .loader_only {
		// Enough for the loader and `sh` to run, nothing for the target.
		for path in ['/nix', '/run/current-system', '/dev/null'] {
			rules << FsRule{ path: path.clone(), read: .allow }
		}
		return Policy{ rules: rules }
	}
	rules << FsRule{ path: '/', read: .allow }
	match kind {
		.writable { rules << FsRule{ path: home.clone(), write: .allow } }
		.protected {
			rules << FsRule{ path: '${*home}/proj', write: .allow }
			rules << FsRule{ path: '${*home}/proj/.git', write: .deny }
			rules << FsRule{ path: '${*home}/secret', read: .deny }
			rules << FsRule{ path: '/**/*.env', read: .deny }
		}
		.ask_write { rules << FsRule{ path: '${*home}/ask', write: .ask } }
		.unix {
			rules << FsRule{ path: home.clone(), write: .allow }
			rules << FsRule{ path: world.unix_allowed.clone(), connect: .allow }
		}
		.net {
			net << NetRule{ kind: .ip, target: '127.0.0.1', access: .allow,
				ports: [world.tcp_allowed, world.tcp_closed], tcp_only: true }
			net << NetRule{ kind: .ip, target: '127.0.0.1', access: .allow,
				ports: [world.udp_allowed], udp_only: true }
			net << NetRule{ kind: .domain, target: 'localhost', access: .allow,
				ports: [world.tcp_allowed, world.tcp_rebinding], tcp_only: true }
			net << NetRule{ kind: .loopback, access: .ask, ports: [world.tcp_asked], tcp_only: true }
			net << NetRule{ kind: .domain, target: 'ask.test', access: .ask }
		}
		.asked_name {
			net << NetRule{ kind: .domain, target: 'localhost', access: .allow,
				ports: [world.tcp_allowed, world.tcp_rebinding], tcp_only: true }
			net << NetRule{ kind: .domain, target: 'localhost', access: .ask,
				ports: [world.tcp_asked], tcp_only: true }
			net << NetRule{ kind: .ip, target: '127.0.0.1', access: .allow, tcp_only: true }
		}
		else {}
	}
	return Policy{ rules: rules, net: net }
}

// Actual stream and datagram I/O belongs to a typed native adapter; echo
// progress and termination remain local logic, including partial writes.
pub interface EchoStream {
	read(maximum int) ![]u8
	write_all(bytes &[]u8) !
}
pub fn echo_stream(stream &EchoStream) {
	for {
		bytes := stream.read(1024) or { break }
		if bytes.len == 0 { break }
		stream.write_all(&bytes) or { break }
	}
}
pub struct Datagram {
pub:
	bytes []u8
	source string
}
pub interface EchoDatagram {
	receive(maximum int) !Datagram
	send(bytes &[]u8, source &string) !
}
pub fn echo_datagrams(socket &EchoDatagram) {
	for {
		packet := socket.receive(1024) or { break }
		socket.send(&packet.bytes, &packet.source) or {}
	}
}
