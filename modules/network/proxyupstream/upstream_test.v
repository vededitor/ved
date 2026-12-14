// vtest vflags: -ownership
module proxyupstream

fn parsed_proxy(text &string) UpstreamProxy {
	mut result := parse(text, none) or { panic(err) }
	return result.take() or { panic('missing proxy') }
}

fn test_url_auth_ports_and_redaction() {
	for url in ['http://corp.proxy:3128', 'corp.proxy:3128', 'http://corp.proxy:3128/ignored'] {
		mut proxy := parsed_proxy(&url)
		defer { proxy.drop() }
		assert proxy.host == 'corp.proxy' && proxy.port == 3128
	}
	for url in ['http://corp.proxy', 'http://corp.proxy:80'] {
		mut proxy := parsed_proxy(&url); defer { proxy.drop() }; assert proxy.port == 80
	}
	url := 'http://alice%40example:p%40ss@corp.proxy:3128'
	mut proxy := parsed_proxy(&url); defer { proxy.drop() }
	auth := proxy.auth or { panic('auth') }
	assert auth.user == 'alice@example' && auth.password == 'p@ss'
	assert proxy.str() == 'http://corp.proxy:3128'
	assert !proxy.debug().contains('alice') && !proxy.debug().contains('p@ss')
	assert !auth.debug().contains('alice') && !auth.debug().contains('p@ss')
}

fn test_ipv6_and_validation() {
	text := 'http://[::1]:3128'
	mut proxy := parsed_proxy(&text); defer { proxy.drop() }
	assert proxy.host == '::1' && proxy.str() == 'http://[::1]:3128'
	for invalid in ['https://corp.proxy:3128', 'http://', 'http://corp.proxy:65536'] {
		if _ := parse(&invalid, none) { assert false }
	}
	mut result := parse(none, none) or { panic(err) }; assert !result.has_proxy()
	input := '%FF%41%ZZ'
	assert percent_decode(&input) == '�A%ZZ'
}

fn test_matcher_rules_cidr_ports_and_loopback() {
	url := 'http://corp.proxy:3128'
	rules := 'internal.example,.children.example,exact.example:443,10.0.0.0/8,2001:db8::/32'
	mut result := parse(&url, &rules) or { panic(err) }
	mut proxy := result.take() or { panic('proxy') }; defer { proxy.drop() }
	for host in ['internal.example', 'api.internal.example', 'a.children.example', 'exact.example', '10.5.4.3', '2001:db8::123', '127.0.0.2', '::1', '[::1]', 'localhost'] {
		assert proxy.bypasses(&host, 443), host
	}
	for host in ['evilinternal.example', 'children.example', '11.0.0.1', '2001:db9::1', 'github.com'] {
		assert !proxy.bypasses(&host, 443), host
	}
	host := 'exact.example'; assert !proxy.bypasses(&host, 80)
}

fn test_shared_matcher_and_independent_credentials() {
	url := 'http://alice:secret@corp.proxy'
	mut first := parsed_proxy(&url); defer { first.drop() }
	mut second := first.clone()
	assert first.shares_matcher(&second)
	assert first.matcher_owner_count() == 2
	second.drop()
	assert first.matcher_owner_count() == 1
	assert first.host == 'corp.proxy'
}
