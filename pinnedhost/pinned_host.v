// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/http_proxy/src/pinned_host.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module pinnedhost

import net

#include <arpa/inet.h>
fn C.inet_pton(int, &char, voidptr) int

pub enum FailureKind { resolve no_addresses all_addresses_forbidden }

pub struct PinnedHostError {
pub:
	kind FailureKind
	host string
	port u16
	source string
}

pub fn (err &PinnedHostError) code() int { return int(err.kind) + 1 }
pub fn (err &PinnedHostError) msg() string {
	return match err.kind {
		.resolve { 'resolving ${err.host}:${err.port}: ${err.source}' }
		.no_addresses { '${err.host}:${err.port} did not resolve to any address' }
		.all_addresses_forbidden { '${err.host} resolved only to loopback/private/link-local addresses, which the sandbox never reaches by hostname' }
	}
}

// Socket endpoints contain numeric address bytes only; they cannot resolve a hostname.
pub struct SocketAddr implements Copy {
pub:
	ipv6 bool
	bytes [16]u8
	port u16
	scope_id u32
}

pub fn ipv4(octets [4]u8, port u16) SocketAddr {
	mut bytes := [16]u8{}
	for i in 0 .. 4 { bytes[i] = octets[i] }
	return SocketAddr{bytes: bytes, port: port}
}

pub fn parse_address(text &string, port u16) !SocketAddr {
	if text.contains('\x00') { return error('embedded NUL in IP address') }
	mut bytes := [16]u8{}
	if unsafe { C.inet_pton(C.AF_INET, text.str, &bytes[0]) } == 1 {
		return SocketAddr{bytes: bytes, port: port}
	}
	if unsafe { C.inet_pton(C.AF_INET6, text.str, &bytes[0]) } == 1 {
		return SocketAddr{ipv6: true, bytes: bytes, port: port}
	}
	return error('invalid numeric IP address')
}

pub fn (address SocketAddr) str() string {
	if !address.ipv6 { return '${address.bytes[0]}.${address.bytes[1]}.${address.bytes[2]}.${address.bytes[3]}:${address.port}' }
	ip := net.canonical_ipv6_from_bytes(address.bytes[..]) or { panic(err) }
	if address.scope_id != 0 { return '[${ip}%${address.scope_id}]:${address.port}' }
	return '[${ip}]:${address.port}'
}

// Native DNS and the sibling allowlist are explicit, borrowed external boundaries.
pub interface Dns { resolve(host &string, port u16) ![]SocketAddr }
pub interface Allowlist { allows_any() bool }
pub struct NativeDns {}

pub fn (_ &NativeDns) resolve(host &string, port u16) ![]SocketAddr {
	if host.len == 0 || host.contains('\x00') { return error('invalid host') }
	// Rust's (host, port).to_socket_addrs() parses numeric literals before DNS.
	if parsed := parse_address(host, port) { return [parsed] }
	address := if host.contains(':') { '[${host}]:${port}' } else { '${host}:${port}' }
	resolved := net.resolve_addrs(address, .unspec, .tcp)!
	mut result := []SocketAddr{}
	for endpoint in resolved {
		printed := endpoint.str()
		mut ip := ''
		mut scope := u32(0)
		if endpoint.family() == .ip6 {
			end := printed.index(']') or { return error('invalid IPv6 endpoint') }
			ip = printed[1..end].clone()
			if zone := ip.index('%') {
				scope = ip[zone + 1..].u32()
				ip = ip[..zone].clone()
			}
		} else {
			end := printed.last_index(':') or { return error('invalid IPv4 endpoint') }
			ip = printed[..end].clone()
		}
		parsed := parse_address(&ip, port)!
		result << SocketAddr{...parsed, scope_id: scope}
	}
	return result
}

// Both the numeric endpoint set and the display text belong to this owner.
// Its fields stay private so callers cannot create an unvetted destination.
pub struct PinnedHost implements IClone, Drop {
mut:
	addrs []SocketAddr
	untrusted_host_for_display string
	closed bool
}

// A destructor also ties returned references to this owner in current V.
fn (mut host PinnedHost) drop() {
	if host.closed { return }
	host.closed = true
	unsafe { host.addrs.free(); host.untrusted_host_for_display.free() }
}

pub fn resolve(host &string, port u16) !PinnedHost {
	dns := NativeDns{}
	return resolve_inner(host, port, true, &dns)
}

pub fn resolve_allowing_any(host &string, port u16) !PinnedHost {
	dns := NativeDns{}
	return resolve_inner(host, port, false, &dns)
}

pub fn resolve_for_allowlist(host &string, port u16, allowlist &Allowlist) !PinnedHost {
	dns := NativeDns{}
	return resolve_inner(host, port, !allowlist.allows_any(), &dns)
}

pub fn resolve_with(host &string, port u16, allowlist &Allowlist, dns &Dns) !PinnedHost {
	return resolve_inner(host, port, !allowlist.allows_any(), dns)
}

fn resolve_inner(host &string, port u16, vet bool, dns &Dns) !PinnedHost {
	resolved := dns.resolve(host, port) or {
		return PinnedHostError{kind: .resolve, host: host.clone(), port: port, source: err.msg()}
	}
	mut addrs := []SocketAddr{}
	mut saw_any := false
	for addr in resolved {
		saw_any = true
		if vet && is_forbidden_ip(addr) { continue }
		if addr !in addrs { addrs << addr }
	}
	if !saw_any { return PinnedHostError{kind: .no_addresses, host: host.clone(), port: port} }
	if addrs.len == 0 { return PinnedHostError{kind: .all_addresses_forbidden, host: host.clone()} }
	return PinnedHost{addrs: addrs, untrusted_host_for_display: host.clone()}
}

pub struct SocketAddrs['a] { values &'a []SocketAddr }
pub fn (view &SocketAddrs['a]) len['a]() int { return view.values.len }
pub fn (view &SocketAddrs['a]) at['a](index int) SocketAddr { return (*view.values)[index] }
pub fn (host &'a PinnedHost) socket_addrs['a]() SocketAddrs['a] { return SocketAddrs['a]{values: &host.addrs} }
pub fn (host &'a PinnedHost) untrusted_host_display['a]() &'a string { return &host.untrusted_host_for_display }

pub fn is_forbidden_ip(ip SocketAddr) bool {
	if !ip.ipv6 { return is_forbidden_ipv4([ip.bytes[0], ip.bytes[1], ip.bytes[2], ip.bytes[3]]!) }
	mut mapped := true
	for i in 0 .. 10 { if ip.bytes[i] != 0 { mapped = false; break } }
	if mapped && ip.bytes[10] == 0xff && ip.bytes[11] == 0xff {
		return is_forbidden_ipv4([ip.bytes[12], ip.bytes[13], ip.bytes[14], ip.bytes[15]]!)
	}
	mut first_fifteen_zero := true
	for i in 0 .. 15 { if ip.bytes[i] != 0 { first_fifteen_zero = false; break } }
	first := (u16(ip.bytes[0]) << 8) | u16(ip.bytes[1])
	// Link-local (fe80::/10) and unique-local (fc00::/7).
	return (first_fifteen_zero && ip.bytes[15] in [u8(0), 1])
		|| (first & 0xffc0) == 0xfe80 || (first & 0xfe00) == 0xfc00
}

fn is_forbidden_ipv4(octets [4]u8) bool {
	return octets[0] == 127 || octets[0] == 10
		|| (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31)
		|| (octets[0] == 192 && octets[1] == 168)
		|| (octets[0] == 169 && octets[1] == 254)
		|| octets == [u8(0), 0, 0, 0]!
		|| octets == [u8(255), 255, 255, 255]!
		|| (octets[0] == 100 && (octets[1] & 0xc0) == 64)
}
