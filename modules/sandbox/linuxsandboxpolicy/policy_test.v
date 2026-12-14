// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxpolicy

import sync.arc

#flag -Wl,--wrap=malloc -Wl,--wrap=calloc -Wl,--wrap=realloc
#include "@VMODROOT/modules/sandbox/linuxsandboxpolicy/allocation_probe.h"
fn C.policy_allocation_begin()
fn C.policy_allocation_end() u64

__global (
	handlers_released int
	responses_sent int
	responses_abandoned int
	callback_requests int
)

fn release_handler(_ u64) { handlers_released++ }
fn send_response(_ u64, decision Decision) { assert decision.allow; responses_sent++ }
fn abandon_response(_ u64) { responses_abandoned++ }
fn allow_callback(_ u64, request AccessRequest, responder Responder) {
	assert request.pid == 42
	callback_requests += request.items.len
	respond(responder, allow_decision())
}
fn make_handler() Handler {
	return new_handler(NativeHandler{id: 17, invoke: allow_callback, release: release_handler})
}
struct TestRegistry {
mut:
	ids []u64
}
fn (mut registry TestRegistry) register(handler &Handler) u64 {
	registry.ids << handler.owner.get().id
	return u64(registry.ids.len - 1)
}
fn p(text string) PathPattern { return new_path_pattern(text) or { panic(err) } }
fn ip(text string) IpAddress { return parse_ip_address(&text) or { panic(err) } }
fn ipnet(text string) IpNet { return parse_ip_net(&text) or { panic(err) } }
fn net_rule(text string) NetRule { return parse_net_rule(&text, access_allow()) or { panic(err) } }
fn fs_wire(text string, permission Permission, access WireAccess) WireFsRule {
	return match permission {
		.read { WireFsRule{path: p(text), read_access: access} }
		.write { WireFsRule{path: p(text), write_access: access} }
		.connect { WireFsRule{path: p(text), connect_access: access} }
	}
}
fn parsed_wire(text string, access Access) WireNetRule {
	rule := parse_net_rule(&text, access) or { panic(err) }
	mut registry := TestRegistry{}
	return rule.to_wire(mut registry)
}

fn test_path_validation_and_owned_conversions() {
	for source in ['a', './a', '/a/./b', '/a/../b', '/ab**', '/**a'] {
		if _ := new_path_pattern(source.clone()) { assert false, source }
	}
	for source in ['/', '//a//b/', '/**/a?*/tail'] {
		pattern := path_pattern_try_from(source.clone()) or { panic(err) }
		assert *pattern.as_str() == source
		assert path_pattern_into_string(pattern) == source
	}
	if _ := literal_path_text('/a*') { assert false }
	raw := [u8(`/`), 255].bytestr()
	if _ := literal_path(&raw) { assert false }
	literal := literal_path_text('/a/b') or { panic(err) }
	assert literal.matches_text('/a/b/child')
	assert !literal.matches_text('/a/bb')
}

fn test_whole_path_validation_and_unix_components() {
	root := root_pattern()
	pattern := p('/a')
	assert pattern.matches_text('a')
	assert pattern.matches_text('/a/./b')
	assert pattern.matches_text('//a//b/')
	assert !pattern.matches_text('./a')
	assert !pattern.matches_text('/a/../secret')
	assert !root.matches_text('/a/../secret')
	assert root.matches_text('')
	assert root.matches_text('/')
	assert root.matches_text('/./')
	assert !root.matches_text('.')
	assert !root.matches_text('..')
	backslash := p('/a\\b')
	assert backslash.matches_text('/a\\b/c')
}

fn test_glob_backtracking_and_descendants() {
	for source in ['/**/a/*b/**/tail', '/**/a/**/b*/tail', '/**/tail'] {
		pattern := p(source.clone())
		for path in ['/a/ab/c/tail', '/a/b/tail', '/x/a/b/tail/child', '/tail', '/wrong'] {
			assert pattern.matches(&path) == pattern.state_after(&path).matched
		}
	}
	assert p('/a/*/tail').matches_text('/a/anything/tail/child')
	assert !p('/a/*/tail').matches_text('/a/tail')
	assert p('/a/**/tail').matches_text('/a/tail')
	assert p('/**').matches_text('/')
	assert !p('/a/?').matches_text('/a/ab')
}

fn test_deep_and_non_utf8_paths() {
	for depth in [31, 32, 33, 63, 64, 65, 128, 256] {
		prefix := '/a'.repeat(depth)
		pattern := p('${prefix}/**/b?*/**/tail')
		for suffix in ['/b0/tail', '/c/b12/c/tail/child', '/b/tail', '/wrong'] {
			path := '${prefix}${suffix}'
			assert pattern.matches(&path) == pattern.state_after(&path).matched
		}
		path := '${prefix}/b0/tail'
		assert pattern.matches(&path)
	}
	raw := [u8(`/`), `a`, `/`, 255, `/`, `t`, `a`, `i`, `l`].bytestr()
	assert p('/a/?/tail').matches(&raw)
	assert p('/**/tail').matches(&raw)
	assert !p('/a/a*/tail').matches(&raw)
	assert !p('/a/?/tail').matches_text('/a/é/tail')
	assert p('/a/??/tail').matches_text('/a/é/tail')
}

fn reference_glob(pattern &string, pi int, text &string, ti int) bool {
	if pi == pattern.len { return ti == text.len }
	byte := (*pattern)[pi]
	if byte == `*` {
		for skip := ti; skip <= text.len; skip++ { if reference_glob(pattern, pi + 1, text, skip) { return true } }
		return false
	}
	return ti < text.len && (byte == `?` || byte == (*text)[ti]) && reference_glob(pattern, pi + 1, text, ti + 1)
}
fn test_wildcard_against_recursive_oracle() {
	// Exhaustive independent recursive oracle over all 4-byte glob patterns and
	// all binary texts through length 4, plus the source's long nonrecursive case.
	alphabet := 'ab*?'
	for encoded in 0 .. 256 {
		mut value := encoded
		mut pattern_bytes := []u8{}
		for _ in 0 .. 4 { pattern_bytes << alphabet[value % 4]; value /= 4 }
		pattern := pattern_bytes.bytestr()
		for length in 0 .. 5 {
			for bits in 0 .. (1 << length) {
				mut bytes := []u8{}
				for index in 0 .. length { bytes << u8(if ((bits >> index) & 1) == 0 { `a` } else { `b` }) }
				text := bytes.bytestr()
				view := ByteView{source: &text, start: 0, end: text.len}
				assert wildcard_matches(&pattern, &view) == reference_glob(&pattern, 0, &text, 0)
			}
		}
	}
	pattern := '*a'.repeat(1024) + 'b'
	text := 'a'.repeat(2048)
	view := ByteView{source: &text, start: 0, end: text.len}
	assert !wildcard_matches(&pattern, &view)
}

fn combinations(parts &[]string, depth int) []string {
	mut all := ['']
	mut level := ['']
	for _ in 0 .. depth {
		mut next := []string{}
		for prefix in level { for part in *parts { next << '${prefix}/${part}' } }
		for value in next { all << value.clone() }
		level = next.clone()
	}
	return all
}
fn test_path_matcher_against_state_automaton() {
	pattern_parts := ['a', 'b', '*a', '?', '**']
	patterns := combinations(&pattern_parts, 3)
	path_parts := ['a', 'b', 'aa', 'ab']
	mut paths := combinations(&path_parts, 3)
	paths << ['a', './a', '/a/../b', '/a/./b', '//a//b/', '/', '']
	for source in patterns {
		pattern := p('/${source}')
		for path in paths { assert pattern.matches(&path) == pattern.state_after(&path).matched }
	}
}

fn test_filesystem_last_opinion_and_widening() {
	policy := WirePolicy{fs: [
		fs_wire('/', .read, wire_allow()),
		fs_wire('/private/**', .read, wire_deny()),
		fs_wire('/private/public', .read, wire_allow()),
		fs_wire('/private/public', .write, wire_ask(9)),
		fs_wire('/**/socket?', .connect, wire_allow()),
	]}
	assert policy.fs_access_text('/private/x', .read) == wire_deny()
	assert policy.fs_access_text('/private/public/child', .read) == wire_allow()
	assert policy.fs_access_text('/private/public/child', .write) == wire_ask(9)
	assert policy.fs_access_text('/some/socket1', .connect) == wire_allow()
	assert policy.fs_access_text('/some/socket1/../secret', .connect) == wire_deny()
	assert policy.fs_access_text('/some/file', .write) == wire_deny()
	assert policy.widens_text('/private/a', '/private/public/a', .read)
	assert !policy.widens_text('/a', '/private/public/a', .read)
	assert !policy.widens_text('/private/a', '/private/public/a', .write)
	assert policy.same_beneath_text('/private/a', '/private/b', .read)
	assert !policy.same_beneath_text('/private', '/elsewhere', .read)
	request := RequestedAccess(FilesystemAccess{permission: .read, path: '/private/public'})
	assert policy.access(&request) == wire_allow()
}

fn test_domain_normalization_and_subdomain_rules() {
	pattern := new_domain_pattern('*.ExAmPlE.Com...') or { panic(err) }
	assert *pattern.as_str() == '*.example.com'
	assert pattern.matches_text('a.example.com')
	assert pattern.matches_text('a.b.example.com')
	assert !pattern.matches_text('example.com')
	assert !pattern.matches_text('.example.com')
	assert !pattern.matches_text('aexample.com')
	assert !pattern.matches_text('A.EXAMPLE.COM')
	for text in ['', '*', 'a..b', '*.*.example', 'a b', 'é.example', '.a'] {
		if _ := new_domain_pattern(text.clone()) { assert false, text }
	}
	for text in ['a_b.-host', '-.-', 'LOCALHOST', 'a...'] {
		value := domain_pattern_try_from(text.clone()) or { panic(err) }
		assert domain_pattern_into_string(value) == normalize_domain(&text)
	}
	assert normalize_domain_text('Ä.EXAMPLE.') == 'Ä.example'
}

fn test_ip_parse_canonicalization_masks_and_formatting() {
	assert ipnet('192.168.1.7/24').str() == '192.168.1.0/24'
	assert ipnet('2001:db8:abcd::1/32').str() == '2001:db8::/32'
	assert ipnet('::ffff:192.168.1.7/24').str() == '192.168.1.0/24'
	assert ipnet('::ffff:192.168.1.7').prefix == 32
	assert ipnet('::/0').contains(ip('2001:db8::1'))
	assert !ipnet('::/0').contains(ip('10.0.0.1'))
	assert ipnet('0.0.0.0/0').contains(ip('::ffff:10.0.0.1'))
	assert ipnet('10.1.2.3/+32').contains(ip('10.1.2.3'))
	assert !ipnet('10.1.2.3/32').contains(ip('10.1.2.4'))
	assert ip('2001:0:0:1:0:0:1:1').str() == '2001::1:0:0:1:1'
	assert ip('::').str() == '::'
	assert ip('::1').str() == '::1'
	assert ip('::ffff:127.0.0.1').str() == '::ffff:127.0.0.1'
	assert ip_net_into_string(ip_net_try_from('10.1.2.3/8') or { panic(err) }) == '10.0.0.0/8'
	for text in ['1.2.3', '01.2.3.4', '1.2.3.256', '::1%lo', '1.2.3.4/', '1.2.3.4/33', '::1/129', '::1/256', '::ffff:1.2.3.4/128', '1.2.3.4/ 24'] {
		if _ := parse_ip_net(&text) { assert false, text }
	}
	embedded_nul := [u8(`1`), `.`, `2`, `.`, `3`, `.`, `4`, 0, `x`].bytestr()
	if _ := parse_ip_address(&embedded_nul) { assert false }
}

fn test_address_class_boundaries() {
	for text in ['127.0.0.1', '127.255.255.255', '0.0.0.0', '::', '::1', '::ffff:127.0.0.1'] { assert address_class(ip(text.clone())) == .loopback }
	for text in ['10.0.0.1', '172.16.0.0', '172.31.255.255', '192.168.0.1', '169.254.1.1', '100.64.0.0', '100.127.255.255', '224.0.0.0', '239.255.255.255', '255.255.255.255', 'fc00::', 'fdff::1', 'fe80::', 'febf::1', 'ff00::1'] { assert address_class(ip(text.clone())) == .local_network }
	for text in ['0.0.0.1', '172.15.255.255', '172.32.0.0', '100.63.255.255', '100.128.0.0', '240.0.0.1', '192.0.2.1', '::2', '2001:db8::1', 'fe7f::1', 'fec0::1'] { assert address_class(ip(text.clone())) == .public_address }
}

fn test_network_destination_parser() {
	rule := net_rule('\u2003tcp/[2001:db8::/32]:80, +443, 8000 - 8999\u3000')
	assert rule.tcp && !rule.udp
	assert rule.target.kind == .ip
	assert rule.target.network.str() == '2001:db8::/32'
	assert rule.ports.contains(80) && rule.ports.contains(443) && rule.ports.contains(8999)
	assert !rule.ports.contains(444)
	assert net_rule('udp/*.EXAMPLE.com.:*').target.domain.source == '*.example.com'
	assert !net_rule('udp/local:53').tcp
	assert net_rule('::1').target.network.prefix == 128
	assert net_rule('[::1]').ports.kind == .all
	assert net_rule('*:65535').ports.contains(65535)
	assert net_rule('*:0').ports.contains(0)
	assert !net_rule('*:10-1').ports.contains(5)
	for text in ['[::1', '[::1]x', '*:', '*:65536', '*:-1', '*:1-2-3', '*:1,,2', '*: * ', 'TCP/example.com:443'] {
		if _ := parse_net_rule(&text, access_allow()) { assert false, text }
	}
}

fn test_network_precedence_protocols_and_host_kinds() {
	policy := WirePolicy{net: [
		parsed_wire('*.example.com:443', access_allow()),
		parsed_wire('tcp/10.0.0.0/8', access_allow()),
		parsed_wire('10.1.2.3', access_deny()),
		parsed_wire('loopback:5000-5999', access_allow()),
	]}
	for case in [
		NetworkAccess{host: domain_host('a.example.com'), port: 443, protocol: .tcp},
		NetworkAccess{host: ip_host(ip('10.2.3.4')), port: 80, protocol: .tcp},
		NetworkAccess{host: ip_host(ip('::1')), port: 5555, protocol: .udp},
	] { request := RequestedAccess(case); assert policy.access(&request) == wire_allow() }
	for case in [
		NetworkAccess{host: domain_host('example.com'), port: 443, protocol: .tcp},
		NetworkAccess{host: domain_host('a.example.com'), port: 80, protocol: .tcp},
		NetworkAccess{host: ip_host(ip('10.2.3.4')), port: 80, protocol: .udp},
		NetworkAccess{host: ip_host(ip('10.1.2.3')), port: 80, protocol: .tcp},
		NetworkAccess{host: domain_host('10.2.3.4'), port: 80, protocol: .tcp},
	] { request := RequestedAccess(case); assert policy.access(&request) == wire_deny() }
}

fn test_name_verdict_shadowing_and_local_network_flag() {
	mut registry := TestRegistry{}
	allowed := net_rule('example.com').reaching_local_network()
	mut policy := WirePolicy{net: [allowed.to_wire(mut registry)]}
	assert policy.name_reaches_local_network_text('example.com', 80, .tcp)
	policy.net << parsed_wire('tcp/example.com:80', access_deny())
	assert !policy.name_reaches_local_network_text('example.com', 80, .tcp)
	assert policy.name_reaches_local_network_text('example.com', 443, .tcp)
	assert policy.name_verdict_text('example.com') == .allow
	policy.net << parsed_wire('example.com', access_deny())
	assert policy.name_verdict_text('example.com') == .deny
	policy.net << WireNetRule{target: domain_target(new_domain_pattern('example.com') or { panic(err) }), ports: single_port(443), connect: wire_ask(7)}
	assert policy.name_verdict_text('example.com') == .ask
	assert !policy.name_reaches_local_network_text('example.com', 443, .tcp)
	assert policy.name_verdict_text('other.com') == .deny
}

fn test_udp_preallocation_sort_dedup_and_cap() {
	mut policy := WirePolicy{net: [
		parsed_wire('*', access_allow()),
		parsed_wire('tcp/*:9', access_allow()),
		parsed_wire('udp/*:8', access_deny()),
		parsed_wire('udp/*:53,1-3,2-4,10-1,65535', access_allow()),
	]}
	assert policy.udp_ports() == [u16(1), 2, 3, 4, 53, 65535]
	assert policy.udp_may_allow(8)
	policy.net << parsed_wire('udp/*:1000-2000', access_allow())
	ports := policy.udp_ports()
	assert ports.len == max_udp_ports
	assert ports[0] == 1 && ports[4] == 53 && ports[254] == 1249 && ports[255] == 65535
}

fn owned_handler_lifecycle() arc.Weak[NativeHandler] {
	handler := make_handler()
	weak := handler.owner.downgrade()
	copy := handler.clone()
	assert arc.ptr_eq(&handler.owner, &copy.owner)
	assert handler.owner.strong_count() == 2
	assert handler.debug() == 'Handler'
	handler.call(AccessRequest{items: [RequestedAccess(FilesystemAccess{permission: .read, path: '/a'})], pid: 42}, new_responder(8, send_response, abandon_response))
	rule := new_fs_rule('/a') or { panic(err) }
	configured := rule.with_read(access_ask(handler)).with_write(access_ask(copy)).with_connect(access_deny())
	mut registry := TestRegistry{}
	wire := configured.to_wire(mut registry)
	assert registry.ids == [u64(17), 17]
	assert wire.sets(.read) or { panic('missing read') } == wire_ask(0)
	assert wire.sets(.write) or { panic('missing write') } == wire_ask(1)
	assert wire.sets(.connect) or { panic('missing connect') } == wire_deny()
	return weak
}
fn abandon_one_response() { responder := new_responder(9, send_response, abandon_response); assert responder.id == 9 }
fn test_arc_callbacks_wire_registration_and_exact_drop() {
	handlers_released = 0
	responses_sent = 0
	responses_abandoned = 0
	callback_requests = 0
	weak := owned_handler_lifecycle()
	assert handlers_released == 1
	assert responses_sent == 1 && responses_abandoned == 0 && callback_requests == 1
	if mut owner := weak.upgrade() { owner.drop(); assert false }
	abandon_one_response()
	assert responses_abandoned == 1
}

fn test_unrestricted_defaults_builders_rule_sum_and_decisions() {
	policy := unrestricted()
	assert policy.fs.len == 1 && policy.net.len == 1
	mut registry := TestRegistry{}
	mut wire := WirePolicy{}
	for item in policy.fs { rule := Rule(item.clone()); wire.add(rule.to_wire(mut registry)) }
	for item in policy.net { rule := Rule(item.clone()); wire.add(rule.to_wire(mut registry)) }
	for permission in all_permissions { assert wire.fs_access_text('/a/b', permission) == wire_allow() }
	assert wire.name_verdict_text('anywhere.example') == .allow
	assert !wire.name_reaches_local_network_text('anywhere.example', 80, .tcp)
	assert allow_decision().allow && !deny_decision().allow
	assert deny_decision().remember.len == 0
	assert !net_rule('*').tcp_only().udp_only().tcp
	assert !net_rule('*').tcp_only().udp_only().udp
	assert domain_host('example.com').str() == 'example.com'
	assert ip_host(ip('::1')).str() == '::1'
	assert WirePolicy{}.fs_access_text('/a', .read) == wire_deny()
	assert WirePolicy{}.name_verdict_text('a') == .deny
}

fn (pattern &PathPattern) matches_text(text string) bool { return pattern.matches(&text) }
fn (pattern &DomainPattern) matches_text(text string) bool { return pattern.matches(&text) }
fn literal_path_text(text string) !PathPattern { return literal_path(&text) }
fn normalize_domain_text(text string) string { return normalize_domain(&text) }
fn (policy &WirePolicy) fs_access_text(text string, permission Permission) WireAccess { return policy.fs_access(&text, permission) }
fn (policy &WirePolicy) name_verdict_text(text string) NameVerdict { return policy.name_verdict(&text) }
fn (policy &WirePolicy) name_reaches_local_network_text(text string, port u16, protocol Protocol) bool { return policy.name_reaches_local_network(&text, port, protocol) }
fn (policy &WirePolicy) same_beneath_text(a string, b string, permission Permission) bool { return policy.same_beneath(&a, &b, permission) }
fn (policy &WirePolicy) widens_text(a string, b string, permission Permission) bool { return policy.widens(&a, &b, permission) }

fn test_path_policy_queries_do_not_allocate() {
	prefix := '/a'.repeat(256)
	policy := WirePolicy{fs: [
		fs_wire('/', .read, wire_allow()),
		fs_wire('/**/*.env', .read, wire_deny()),
		fs_wire('/proj/**/socket?', .connect, wire_allow()),
		fs_wire('${prefix}/**/b?*/**/tail', .write, wire_allow()),
	]}
	paths := ['/proj/.env', '/proj/sub/socket1', '/other/file', '${prefix}/b0/tail']
	mut allowed := 0
	C.policy_allocation_begin()
	for path_index in 0 .. paths.len {
		path := &paths[path_index]
		for index in 0 .. policy.fs.len { if policy.fs[index].path.matches(path) { allowed++ } }
		for permission in all_permissions { if policy.fs_access(path, permission).kind == .allow { allowed++ } }
	}
	allocations := C.policy_allocation_end()
	assert allowed > 0
	assert allocations == 0
}
