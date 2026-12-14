// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/sandbox_linux/src/policy.rs at the pinned top400 revision.
module linuxsandboxpolicy

import sync.arc

pub enum AccessKind { allow deny ask }

// The optional handler is a zero-or-one owned vector. This avoids an optional
// Arc payload while preserving both the Rust discriminant and shared ownership.
pub struct Access implements IClone {
pub:
	kind AccessKind = .deny
	handlers []Handler
}

pub fn access_allow() Access { return Access{kind: .allow} }
pub fn access_deny() Access { return Access{} }
pub fn access_ask(handler Handler) Access { return Access{kind: .ask, handlers: [handler]} }

pub struct Handler implements IClone {
pub:
	owner arc.Arc[NativeHandler]
}

pub fn new_handler(callback NativeHandler) Handler { return Handler{owner: arc.new(callback)} }
pub fn (_ &Handler) debug() string { return 'Handler' }
pub fn (handler &Handler) call(request AccessRequest, responder Responder) {
	handler.owner.get().invoke(handler.owner.get().id, request, responder)
}

pub struct FsRule implements IClone {
pub:
	path PathPattern
pub mut:
	read_access []Access
	write_access []Access
	connect_access []Access
}

pub fn new_fs_rule(path string) !FsRule { return FsRule{path: new_path_pattern(path)!} }
pub fn (rule FsRule) with_connect(access Access) FsRule {
	mut result := rule
	result.connect_access = [access]
	return result
}
pub fn (rule FsRule) with_read(access Access) FsRule {
	mut result := rule
	result.read_access = [access]
	return result
}
pub fn (rule FsRule) with_write(access Access) FsRule {
	mut result := rule
	result.write_access = [access]
	return result
}

pub struct NetRule implements IClone {
pub:
	target NetTarget
pub mut:
	ports PortSet
	tcp bool = true
	udp bool = true
	connect Access
	local_network bool
}

pub fn new_net_rule(target NetTarget, connect Access) NetRule {
	return NetRule{target: target, connect: connect}
}
pub fn (rule NetRule) reaching_local_network() NetRule {
	mut result := rule
	result.local_network = true
	return result
}
pub fn (rule NetRule) with_ports(ports PortSet) NetRule {
	mut result := rule
	result.ports = ports
	return result
}
pub fn (rule NetRule) tcp_only() NetRule {
	mut result := rule
	result.udp = false
	return result
}
pub fn (rule NetRule) udp_only() NetRule {
	mut result := rule
	result.tcp = false
	return result
}

pub type Rule = FsRule | NetRule

pub struct SandboxPolicy implements IClone {
pub mut:
	fs []FsRule
	net []NetRule
}

pub fn unrestricted() SandboxPolicy {
	return SandboxPolicy{
		fs: [FsRule{path: root_pattern(), read_access: [access_allow()], write_access: [access_allow()], connect_access: [access_allow()]}]
		net: [new_net_rule(any_target(), access_allow())]
	}
}

pub enum Permission { read write connect }
pub const all_permissions = [Permission.read, .write, .connect]!
pub enum Protocol { tcp udp }

pub struct FilesystemAccess implements IClone {
pub:
	permission Permission
	path string
}
pub struct NetworkAccess implements IClone {
pub:
	host NetHost
	port u16
	protocol Protocol
}
pub type RequestedAccess = FilesystemAccess | NetworkAccess

pub struct AccessRequest implements IClone {
pub:
	items []RequestedAccess
	pid i32
	executable ?string
}

pub enum HostKind { domain ip }
pub struct NetHost implements IClone {
pub:
	kind HostKind
	domain string
	address IpAddress
}
pub fn domain_host(domain string) NetHost { return NetHost{domain: domain} }
pub fn ip_host(address IpAddress) NetHost { return NetHost{kind: .ip, address: address} }
pub fn (host &NetHost) str() string {
	return if host.kind == .domain { host.domain.clone() } else { host.address.str() }
}

pub struct Decision implements IClone {
pub mut:
	allow bool
	remember []Rule
}
pub fn allow_decision() Decision { return Decision{allow: true} }
pub fn deny_decision() Decision { return Decision{} }

pub enum TargetKind { any domain ip loopback local_network }
pub struct NetTarget implements IClone {
pub:
	kind TargetKind
	domain DomainPattern
	network IpNet
}
pub fn any_target() NetTarget { return NetTarget{} }
pub fn domain_target(domain DomainPattern) NetTarget { return NetTarget{kind: .domain, domain: domain} }
pub fn ip_target(network IpNet) NetTarget { return NetTarget{kind: .ip, network: network} }
pub fn loopback_target() NetTarget { return NetTarget{kind: .loopback} }
pub fn local_network_target() NetTarget { return NetTarget{kind: .local_network} }

pub fn (target &NetTarget) matches(host &NetHost) bool {
	if host.kind == .domain { return target.matches_domain(&host.domain) }
	return match target.kind {
		.any { true }
		.domain { false }
		.ip { target.network.contains(host.address) }
		.loopback { address_class(host.address) == .loopback }
		.local_network { address_class(host.address) == .local_network }
	}
}
pub fn (target &NetTarget) matches_domain(name &string) bool {
	return match target.kind {
		.any { true }
		.domain { target.domain.matches(name) }
		else { false }
	}
}

pub struct PortRange implements Copy {
pub:
	first u16
	last u16
}
pub enum PortSetKind { all ranges }
pub struct PortSet implements IClone {
pub:
	kind PortSetKind
	ranges []PortRange
}
pub fn all_ports() PortSet { return PortSet{} }
pub fn range_ports(ranges []PortRange) PortSet { return PortSet{kind: .ranges, ranges: ranges} }
pub fn single_port(port u16) PortSet { return range_ports([PortRange{first: port, last: port}]) }
pub fn (ports &PortSet) contains(port u16) bool {
	if ports.kind == .all { return true }
	for interval in ports.ranges { if interval.first <= port && port <= interval.last { return true } }
	return false
}
