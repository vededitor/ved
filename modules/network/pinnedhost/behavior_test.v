// vtest vflags: -ownership
module pinnedhost

struct Grant { unrestricted bool }
fn (grant &Grant) allows_any() bool { return grant.unrestricted }
struct Answers { values []SocketAddr; fail bool }
fn (answers &Answers) resolve(_ &string, _ u16) ![]SocketAddr {
	if answers.fail { return error('dns unavailable') }
	return answers.values.clone()
}

fn test_v4_policy_boundaries() {
	for text in ['127.0.0.1', '127.255.255.255', '10.1.2.3', '172.16.0.0', '172.31.255.255', '192.168.1.1', '169.254.169.254', '0.0.0.0', '255.255.255.255', '100.64.0.0', '100.127.255.255'] {
		assert is_forbidden_ip(parse_address(&text, 443) or { panic(err) })
	}
	for text in ['8.8.8.8', '172.15.255.255', '172.32.0.0', '100.63.255.255', '100.128.0.0', '169.253.1.1', '224.0.0.1'] {
		assert !is_forbidden_ip(parse_address(&text, 443) or { panic(err) })
	}
}

fn test_v6_policy_and_mapped_ipv4() {
	for text in ['::', '::1', 'fe80::1', 'febf::1', 'fc00::1', 'fdff::1', '::ffff:127.0.0.1', '::ffff:100.64.0.1'] {
		assert is_forbidden_ip(parse_address(&text, 80) or { panic(err) })
	}
	for text in ['2001:4860:4860::8888', 'fe7f::1', 'fec0::1', '::ffff:8.8.8.8', '::2'] {
		assert !is_forbidden_ip(parse_address(&text, 80) or { panic(err) })
	}
}

fn test_resolution_filters_deduplicates_and_borrows() {
	public_ip := ipv4([u8(93), 184, 215, 14]!, 443)
	private_ip := ipv4([u8(127), 0, 0, 1]!, 443)
	dns := Answers{values: [public_ip, private_ip, public_ip]}
	grant := Grant{}
	host := 'example.invalid'.to_owned()
	pinned := resolve_with(&host, 443, &grant, &dns) or { panic(err) }
	view := pinned.socket_addrs()
	assert view.len() == 1
	assert view.at(0) == public_ip
	assert *pinned.untrusted_host_display() == host
	copy := pinned.clone()
	assert copy.socket_addrs().at(0) == public_ip
	assert host == 'example.invalid'
}

fn test_distinct_resolution_errors_and_allow_any() {
	host := 'example.invalid'
	grant := Grant{}
	empty := Answers{}
	resolve_with(&host, 80, &grant, &empty) or { assert err.code() == int(FailureKind.no_addresses) + 1 }
	failed := Answers{fail: true}
	resolve_with(&host, 80, &grant, &failed) or { assert err.msg() == 'resolving example.invalid:80: dns unavailable' }
	private := Answers{values: [ipv4([u8(10), 0, 0, 1]!, 80)]}
	resolve_with(&host, 80, &grant, &private) or { assert err.code() == int(FailureKind.all_addresses_forbidden) + 1 }
	all := Grant{unrestricted: true}
	pinned := resolve_with(&host, 80, &all, &private) or { panic(err) }
	assert pinned.socket_addrs().len() == 1
}

fn test_native_ip_literals_pin_without_hostname_lookup() {
	text := '93.184.215.14'
	pinned := resolve(&text, 443) or { panic(err) }
	assert pinned.socket_addrs().at(0).str() == '93.184.215.14:443'
	local := '127.0.0.1'
	pin_local := resolve_allowing_any(&local, 8080) or { panic(err) }
	assert pin_local.socket_addrs().at(0).port == 8080
}
