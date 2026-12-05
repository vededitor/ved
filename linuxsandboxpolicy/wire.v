// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxpolicy

pub struct WireAccess implements Copy {
pub:
	kind AccessKind = .deny
	handler_id u64
}
pub fn wire_allow() WireAccess { return WireAccess{kind: .allow} }
pub fn wire_deny() WireAccess { return WireAccess{} }
pub fn wire_ask(id u64) WireAccess { return WireAccess{kind: .ask, handler_id: id} }

pub struct WireFsRule implements IClone {
pub:
	path PathPattern
	read_access ?WireAccess
	write_access ?WireAccess
	connect_access ?WireAccess
}
pub fn (rule &WireFsRule) sets(permission Permission) ?WireAccess {
	return match permission { .read { rule.read_access } .write { rule.write_access } .connect { rule.connect_access } }
}
pub struct WireNetRule implements IClone {
pub:
	target NetTarget
	ports PortSet
	tcp bool = true
	udp bool = true
	connect WireAccess
	local_network bool
}
pub fn (rule &WireNetRule) covers(port u16, protocol Protocol) bool {
	return (if protocol == .tcp { rule.tcp } else { rule.udp }) && rule.ports.contains(port)
}
pub type WireRule = WireFsRule | WireNetRule
pub enum NameVerdict { deny ask allow }
pub const max_udp_ports = 256
pub struct WirePolicy implements IClone {
pub mut:
	fs []WireFsRule
	net []WireNetRule
}
pub fn (mut policy WirePolicy) add(rule WireRule) {
	match rule {
		WireFsRule { policy.fs << rule }
		WireNetRule { policy.net << rule }
	}
}
pub fn (policy &WirePolicy) access(request &RequestedAccess) WireAccess {
	match request {
		FilesystemAccess { return policy.fs_access(&request.path, request.permission) }
		NetworkAccess {
			mut index := policy.net.len
			for index > 0 {
				index--
				rule := &policy.net[index]
				if rule.covers(request.port, request.protocol) && rule.target.matches(&request.host) { return WireAccess{kind: rule.connect.kind, handler_id: rule.connect.handler_id} }
			}
			return wire_deny()
		}
	}
}
pub fn (policy &WirePolicy) name_reaches_local_network(name &string, port u16, protocol Protocol) bool {
	mut index := policy.net.len
	for index > 0 {
		index--
		rule := &policy.net[index]
		if rule.covers(port, protocol) && rule.target.matches_domain(name) { return rule.connect.kind == .allow && rule.local_network }
	}
	return false
}
pub fn (policy &WirePolicy) name_verdict(name &string) NameVerdict {
	mut ask := false
	mut index := policy.net.len
	for index > 0 {
		index--
		rule := &policy.net[index]
		if !rule.target.matches_domain(name) { continue }
		match rule.connect.kind {
			.allow { return .allow }
			.ask { ask = true }
			.deny { if rule.ports.kind == .all && rule.tcp && rule.udp { break } }
		}
	}
	return if ask { .ask } else { .deny }
}
pub fn (policy &WirePolicy) udp_may_allow(port u16) bool {
	for rule in policy.net { if rule.connect.kind != .deny && rule.covers(port, .udp) { return true } }
	return false
}
pub fn (policy &WirePolicy) udp_ports() []u16 {
	mut ports := []u16{}
	for rule in policy.net {
		if rule.ports.kind != .ranges || !rule.udp || rule.connect.kind == .deny { continue }
		for interval in rule.ports.ranges {
			mut port := u32(interval.first)
			for port <= u32(interval.last) {
				if ports.len >= max_udp_ports { return ports }
				value := u16(port)
				if value !in ports {
					mut index := 0
					for index < ports.len && ports[index] < value { index++ }
					ports.insert(index, value)
				}
				port++
			}
		}
	}
	return ports
}
pub fn (policy &WirePolicy) fs_access(path &string, permission Permission) WireAccess {
	components := matching_components(path) or { return wire_deny() }
	mut index := policy.fs.len
	for index > 0 {
		index--
		rule := &policy.fs[index]
		access := rule.sets(permission) or { continue }
		if rule.path.matches_components(components, path) { return access }
	}
	return wire_deny()
}
pub fn (policy &WirePolicy) same_beneath(a &string, b &string, permission Permission) bool {
	for rule in policy.fs {
		_ := rule.sets(permission) or { continue }
		if rule.path.state_after(a) != rule.path.state_after(b) { return false }
	}
	return true
}
pub fn (policy &WirePolicy) widens(from &string, to &string, permission Permission) bool {
	return policy.fs_access(from, permission).kind != .allow && policy.fs_access(to, permission).kind == .allow
}
pub fn (rule &Rule) to_wire(mut register HandlerRegistry) WireRule {
	match rule {
		FsRule { return WireRule(rule.to_wire(mut register)) }
		NetRule { return WireRule(rule.to_wire(mut register)) }
	}
}
pub fn (access &Access) to_wire(mut register HandlerRegistry) WireAccess {
	return match access.kind {
		.allow { wire_allow() }
		.deny { wire_deny() }
		.ask {
			assert access.handlers.len == 1
			wire_ask(register.register(&access.handlers[0]))
		}
	}
}
pub fn (rule &NetRule) to_wire(mut register HandlerRegistry) WireNetRule {
	return WireNetRule{target: rule.target.clone(), ports: rule.ports.clone(), tcp: rule.tcp, udp: rule.udp, connect: rule.connect.to_wire(mut register), local_network: rule.local_network}
}
fn access_slot_to_wire(slot &[]Access, mut register HandlerRegistry) ?WireAccess {
	assert slot.len <= 1
	if slot.len == 0 { return none }
	return slot[0].to_wire(mut register)
}
pub fn (rule &FsRule) to_wire(mut register HandlerRegistry) WireFsRule {
	return WireFsRule{
		path: rule.path.clone()
		read_access: access_slot_to_wire(&rule.read_access, mut register)
		write_access: access_slot_to_wire(&rule.write_access, mut register)
		connect_access: access_slot_to_wire(&rule.connect_access, mut register)
	}
}
