module proxyupstream

import net
import net.urllib
import strconv

// Typed proxyvars adapter. It parses once, has no DNS side effects, and retains
// curl/Go-style hostname, optional-port, wildcard, CIDR and loopback semantics.
enum RuleKind { all hostname ip }
struct IpAddress { family int; bytes [16]u8 }
struct NoProxyRule { kind RuleKind; host string; subdomains_only bool; port ?u16; address IpAddress; prefix int }
struct NoProxy { rules []NoProxyRule }

fn hex_value(byte u8) int {
	return if byte >= `0` && byte <= `9` { int(byte - `0`) }
		else if byte >= `a` && byte <= `f` { int(byte - `a`) + 10 }
		else if byte >= `A` && byte <= `F` { int(byte - `A`) + 10 } else { -1 }
}

fn parse_ip_address(text &string) ?IpAddress {
	if value := net.parse_ip(text.clone()) {
		return IpAddress{family: 4, bytes: [u8(value >> 24), u8(value >> 16), u8(value >> 8), u8(value), u8(0), u8(0), u8(0), u8(0), u8(0), u8(0), u8(0), u8(0), u8(0), u8(0), u8(0), u8(0)]!}
	}
	mut canonical := net.canonical_ipv6(text.clone()) or { return none }
	if canonical.contains('.') {
		position := canonical.last_index(':') or { return none }
		value := net.parse_ip(canonical[position + 1..]) or { return none }
		canonical = '${canonical[..position + 1]}${(value >> 16).hex()}:${(value & 65535).hex()}'
	}
	parts := canonical.split('::')
	left := if parts[0].len > 0 { parts[0].split(':') } else { []string{} }
	right := if parts.len > 1 && parts[1].len > 0 { parts[1].split(':') } else { []string{} }
	mut bytes := [16]u8{}
	for i, group in left {
		value := strconv.parse_uint(group, 16, 16) or { return none }
		bytes[i * 2] = u8(value >> 8); bytes[i * 2 + 1] = u8(value)
	}
	for i, group in right {
		value := strconv.parse_uint(group, 16, 16) or { return none }
		at := (8 - right.len + i) * 2
		bytes[at] = u8(value >> 8); bytes[at + 1] = u8(value)
	}
	return IpAddress{family: 6, bytes: bytes}
}

fn parse_no_proxy(text &string) NoProxy {
	mut rules := []NoProxyRule{}
	for value in text.split(',') {
		mut rule := value.trim_space().to_lower()
		if rule.len == 0 { continue }
		if rule == '*' { rules << NoProxyRule{kind: .all}; continue }
		if slash := rule.index('/') {
			address_text := rule[..slash].trim('[]')
			address := parse_ip_address(&address_text) or { continue }
			prefix := strconv.atoi(rule[slash + 1..]) or { continue }
			if prefix < 0 || prefix > (if address.family == 4 { 32 } else { 128 }) { continue }
			rules << NoProxyRule{kind: .ip, address: address, prefix: prefix}
			continue
		}
		mut port := ?u16(none)
		if rule.starts_with('[') {
			closing := rule.index(']') or { continue }
			if closing + 1 < rule.len {
				if rule[closing + 1] != `:` { continue }
				port_value := strconv.parse_uint(rule[closing + 2..], 10, 16) or { continue }; port = u16(port_value)
			}
			rule = rule[1..closing].clone()
		} else if rule.count(':') == 1 {
			colon := rule.index(':') or { continue }
			port_value := strconv.parse_uint(rule[colon + 1..], 10, 16) or { continue }; port = u16(port_value)
			rule = rule[..colon].clone()
		}
		if address := parse_ip_address(&rule) {
			rules << NoProxyRule{kind: .ip, address: address, prefix: if address.family == 4 { 32 } else { 128 }, port: port}
		} else {
			subdomains_only := rule.starts_with('.') || rule.starts_with('*.')
			host := rule.trim_string_left('*.').trim_string_left('.').trim_right('.')
			if host.len > 0 { rules << NoProxyRule{kind: .hostname, host: host, subdomains_only: subdomains_only, port: port} }
		}
	}
	return NoProxy{rules: rules}
}

fn is_loopback(address IpAddress) bool {
	if address.family == 4 { return address.bytes[0] == 127 }
	mut zero := true
	for index in 0 .. 15 { if address.bytes[index] != 0 { zero = false } }
	if zero && address.bytes[15] == 1 { return true }
	for index in 0 .. 10 { if address.bytes[index] != 0 { return false } }
	return address.bytes[10] == 255 && address.bytes[11] == 255 && address.bytes[12] == 127
}

fn prefix_matches(address IpAddress, rule &NoProxyRule) bool {
	if address.family != rule.address.family { return false }
	for bit in 0 .. rule.prefix {
		mask := u8(1 << (7 - bit % 8))
		if address.bytes[bit / 8] & mask != rule.address.bytes[bit / 8] & mask { return false }
	}
	return true
}

fn wildcard_matches(pattern &string, text &string) bool {
	mut p := 0; mut t := 0; mut star := -1; mut retry := 0
	for t < text.len {
		if p < pattern.len && ((*pattern)[p] == (*text)[t] || (*pattern)[p] == `?`) { p++; t++ }
		else if p < pattern.len && (*pattern)[p] == `*` { star = p; p++; retry = t }
		else if star >= 0 { p = star + 1; retry++; t = retry }
		else { return false }
	}
	for p < pattern.len && (*pattern)[p] == `*` { p++ }
	return p == pattern.len
}

fn (matcher &NoProxy) matches(url &string) bool {
	parsed := urllib.parse(url.clone()) or { return false }
	host := parsed.hostname().to_lower().trim_right('.')
	if host == 'localhost' { return true }
	ip := parse_ip_address(&host)
	if address := ip { if is_loopback(address) { return true } }
	port := if parsed.port().len > 0 { u16(parsed.port().u32()) } else { u16(80) }
	for rule in matcher.rules {
		if expected := rule.port { if expected != port { continue } }
		match rule.kind {
			.all { return true }
			.ip { if address := ip { if prefix_matches(address, &rule) { return true } } }
			.hostname {
				if ip != none { continue }
				if !rule.subdomains_only && host == rule.host { return true }
				if host.ends_with('.${rule.host}') { return true }
				if rule.host.contains('*') || rule.host.contains('?') { if wildcard_matches(&rule.host, &host) { return true } }
			}
		}
	}
	return false
}
