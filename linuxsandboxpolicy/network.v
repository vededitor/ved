// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxpolicy

import net

#include <arpa/inet.h>
fn C.inet_pton(family i32, saddr &char, addr voidptr) i32

pub struct DomainPattern implements IClone, Drop {
mut:
	source string
	released bool
}
fn (mut pattern DomainPattern) drop() {
	if pattern.released { return }
	pattern.released = true
	unsafe { pattern.source.free() }
}

pub fn normalize_domain(source &string) string {
	mut end := source.len
	for end > 0 && (*source)[end - 1] == `.` { end-- }
	mut bytes := []u8{len: end}
	for index in 0 .. end {
		value := (*source)[index]
		bytes[index] = if value >= `A` && value <= `Z` { value + 32 } else { value }
	}
	return bytes.bytestr()
}
fn valid_domain(source &string) bool {
	start := if source.starts_with('*.') { 2 } else { 0 }
	mut label_length := 0
	for index in start .. source.len {
		value := (*source)[index]
		if value == `.` {
			if label_length == 0 { return false }
			label_length = 0
		} else {
			if !((value >= `a` && value <= `z`) || (value >= `0` && value <= `9`) || value == `-` || value == `_`) { return false }
			label_length++
		}
	}
	return label_length > 0
}
pub fn new_domain_pattern(input string) !DomainPattern {
	source := normalize_domain(&input)
	if !valid_domain(&source) { return error('`${source}` is not a domain name or `*.` followed by one') }
	return DomainPattern{source: source}
}
pub fn (pattern &'a DomainPattern) as_str['a]() &'a string { return &pattern.source }
pub fn (pattern &DomainPattern) matches(name &string) bool {
	if pattern.source.starts_with('*.') {
		parent := pattern.source[2..]
		prefix_length := name.len - parent.len
		return prefix_length > 1 && name.ends_with(parent) && (*name)[prefix_length - 1] == `.`
	}
	return *name == pattern.source
}
pub fn domain_pattern_try_from(source string) !DomainPattern { return new_domain_pattern(source) }
fn (pattern &DomainPattern) owned_source() string { return pattern.source.clone() }
pub fn domain_pattern_into_string(pattern DomainPattern) string {
	result := pattern.owned_source()
	drop_owned(pattern)
	return result
}

pub enum IpFamily { v4 v6 }
pub struct IpAddress implements Copy {
pub:
	family IpFamily
	octets [16]u8
}

// std::net's strict address parser is supplied by libc's address-only parser.
// This does not resolve names, open sockets, or accept scoped addresses.
pub fn parse_ip_address(source &string) !IpAddress {
	for byte in *source { if byte == 0 { return error('invalid IP address') } }
	mut octets := [16]u8{}
	if unsafe { C.inet_pton(i32(net.AddrFamily.ip), &char(source.str), &octets[0]) } == 1 {
		return IpAddress{family: .v4, octets: octets}
	}
	if unsafe { C.inet_pton(i32(net.AddrFamily.ip6), &char(source.str), &octets[0]) } == 1 {
		return IpAddress{family: .v6, octets: octets}
	}
	return error('invalid IP address')
}
pub fn (address IpAddress) canonical() IpAddress {
	if address.family == .v4 { return address }
	for index in 0 .. 10 { if address.octets[index] != 0 { return address } }
	if address.octets[10] != 255 || address.octets[11] != 255 { return address }
	mut octets := [16]u8{}
	for index in 0 .. 4 { octets[index] = address.octets[12 + index] }
	return IpAddress{family: .v4, octets: octets}
}
pub fn (address IpAddress) str() string {
	if address.family == .v4 { return '${address.octets[0]}.${address.octets[1]}.${address.octets[2]}.${address.octets[3]}' }
	canonical := address.canonical()
	if canonical.family == .v4 { return '::ffff:${canonical.str()}' }
	mut groups := [8]u16{}
	for index in 0 .. 8 { groups[index] = (u16(address.octets[index * 2]) << 8) | u16(address.octets[index * 2 + 1]) }
	mut best_start := -1
	mut best_length := 1
	mut index := 0
	for index < 8 {
		if groups[index] != 0 { index++; continue }
		start := index
		for index < 8 && groups[index] == 0 { index++ }
		if index - start > best_length { best_start = start; best_length = index - start }
	}
	mut result := ''
	index = 0
	for index < 8 {
		if index == best_start {
			result += '::'
			index += best_length
			continue
		}
		if result.len > 0 && !result.ends_with(':') { result += ':' }
		result += groups[index].hex()
		index++
	}
	return result
}

pub struct IpNet implements Copy {
pub:
	address IpAddress
	prefix u8
}
pub fn new_ip_net(input IpAddress, prefix u8) !IpNet {
	address := input.canonical()
	bits := if address.family == .v4 { 32 } else { 128 }
	if int(prefix) > bits { return error('prefix /${prefix} is too long for ${address}') }
	return IpNet{address: mask(address, prefix), prefix: prefix}
}
fn mask(address IpAddress, prefix u8) IpAddress {
	mut bytes := address.octets
	length := if address.family == .v4 { 4 } else { 16 }
	for index in 0 .. length {
		remaining := int(prefix) - index * 8
		if remaining <= 0 { bytes[index] = 0 }
		else if remaining < 8 { bytes[index] &= u8(u32(255) << (8 - remaining)) }
	}
	return IpAddress{family: address.family, octets: bytes}
}
pub fn (network IpNet) contains(input IpAddress) bool {
	address := input.canonical()
	return address.family == network.address.family && mask(address, network.prefix) == network.address
}
pub fn parse_ip_net(source &string) !IpNet {
	slash := source.index('/') or { -1 }
	text := if slash < 0 { source.clone() } else { (*source)[..slash].clone() }
	address := parse_ip_address(&text) or { return error('`${source}` is not an IP address or CIDR block') }
	mut prefix := if address.canonical().family == .v4 { u8(32) } else { u8(128) }
	if slash >= 0 {
		value := (*source)[slash + 1..].clone()
		prefix = u8(parse_unsigned(&value, 255) or { return error('`${source}` has an invalid prefix length') })
	}
	return new_ip_net(address, prefix)
}
pub fn (network IpNet) str() string { return '${network.address}/${network.prefix}' }
pub fn ip_net_try_from(source string) !IpNet { return parse_ip_net(&source) }
pub fn ip_net_into_string(network IpNet) string { return network.str() }

pub enum AddressClass { public_address loopback local_network }
pub fn address_class(input IpAddress) AddressClass {
	address := input.canonical()
	bytes := address.octets
	if address.family == .v4 {
		if bytes[0] == 127 || (bytes[0] == 0 && bytes[1] == 0 && bytes[2] == 0 && bytes[3] == 0) { return .loopback }
		if bytes[0] == 10 || (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) || (bytes[0] == 192 && bytes[1] == 168) || (bytes[0] == 169 && bytes[1] == 254) || (bytes[0] == 100 && bytes[1] >= 64 && bytes[1] <= 127) || (bytes[0] >= 224 && bytes[0] <= 239) || (bytes[0] == 255 && bytes[1] == 255 && bytes[2] == 255 && bytes[3] == 255) { return .local_network }
		return .public_address
	}
	mut leading_zero := true
	for index in 0 .. 15 { if bytes[index] != 0 { leading_zero = false; break } }
	if leading_zero && bytes[15] <= 1 { return .loopback }
	if bytes[0] & 0xfe == 0xfc || (bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80) || bytes[0] == 0xff { return .local_network }
	return .public_address
}

fn parse_unsigned(text &string, maximum u32) !u32 {
	mut index := 0
	if text.len > 0 && (*text)[0] == `+` { index++ }
	if index == text.len { return error('empty unsigned number') }
	mut value := u32(0)
	for index < text.len {
		byte := (*text)[index]
		if byte < `0` || byte > `9` { return error('invalid unsigned number') }
		digit := u32(byte - `0`)
		if value > (maximum - digit) / 10 { return error('unsigned number overflow') }
		value = value * 10 + digit
		if value > maximum { return error('unsigned number overflow') }
		index++
	}
	return value
}
fn rust_whitespace(value rune) bool {
	return (value >= 0x09 && value <= 0x0d) || value == 0x20 || value == 0x85 || value == 0xa0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a) || value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}
fn rust_trim(text &string) string {
	characters := text.runes()
	mut first := 0
	mut last := characters.len
	for first < last && rust_whitespace(characters[first]) { first++ }
	for last > first && rust_whitespace(characters[last - 1]) { last-- }
	return characters[first..last].string()
}

pub fn parse_net_rule(input &string, connect Access) !NetRule {
	destination := rust_trim(input)
	mut rest := destination.clone()
	mut protocol := ''
	if slash := rest.index('/') {
		candidate := rest[..slash]
		if candidate == 'tcp' || candidate == 'udp' {
			protocol = candidate.clone()
			rest = rest[slash + 1..].clone()
		}
	}
	mut target_text := ''
	mut ports_text := ''
	mut has_ports := false
	if rest.starts_with('[') {
		close := rest.index(']') or { return error('`${destination}` has an unclosed `[`') }
		target_text = rest[1..close].clone()
		after := rest[close + 1..]
		if after.starts_with(':') { ports_text = after[1..].clone(); has_ports = true }
		else if after.len != 0 { return error('`${destination}`: expected `:` after `]`') }
	} else if rest.count(':') > 1 {
		target_text = rest.clone()
	} else if colon := rest.index(':') {
		target_text = rest[..colon].clone()
		ports_text = rest[colon + 1..].clone()
		has_ports = true
	} else { target_text = rest.clone() }
	mut target := any_target()
	match target_text {
		'*' {}
		'loopback' { target = loopback_target() }
		'local' { target = local_network_target() }
		else {
			if network := parse_ip_net(&target_text) { target = ip_target(network) }
			else { target = domain_target(new_domain_pattern(target_text.clone())!) }
		}
	}
	mut ports := all_ports()
	if has_ports && ports_text != '*' {
		mut ranges := []PortRange{}
		for interval in ports_text.split(',') {
			dash := interval.index('-') or { -1 }
			first_text := if dash < 0 { interval.clone() } else { interval[..dash].clone() }
			last_text := if dash < 0 { interval.clone() } else { interval[dash + 1..].clone() }
			first := rust_trim(&first_text)
			last := rust_trim(&last_text)
			start := parse_unsigned(&first, 65535) or { return error('`${destination}` has an invalid port `${interval}`') }
			end := parse_unsigned(&last, 65535) or { return error('`${destination}` has an invalid port `${interval}`') }
			ranges << PortRange{first: u16(start), last: u16(end)}
		}
		ports = range_ports(ranges)
	}
	mut rule := new_net_rule(target, connect).with_ports(ports)
	if protocol == 'tcp' { rule.udp = false } else if protocol == 'udp' { rule.tcp = false }
	return rule
}
