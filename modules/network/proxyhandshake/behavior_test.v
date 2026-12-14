// vtest vflags: -ownership
module proxyhandshake

fn test_default_ports_dns_and_tls() {
	for scheme in ['http', 'https', 'socks4', 'socks4a', 'socks5', 'socks5h'] {
		url := Url{ scheme: scheme.clone(), host: 'proxy.example' }
		spec := parse(&url) or { panic(err) }
		assert spec.port == if scheme == 'http' {
			80
		} else if scheme == 'https' {
			443
		} else {
			1080
		}
		assert spec.remote_dns() == (scheme in ['http', 'https', 'socks4a', 'socks5h'])
		assert spec.tls() == (scheme == 'https')
	}
}

fn test_credentials_and_redaction() {
	url := Url{ scheme: 'http', host: '::1', port: u16(8080), username: 'us%65r', password: 'p%40ss' }
	spec := parse(&url) or { panic(err) }
	assert !spec.str().contains('p@ss')
	assert !spec.str().contains("username: 'user'")
	credentials := spec.credentials or { panic('credentials') }
	assert credentials.username == 'user' && credentials.password == 'p@ss'
	assert !credentials.str().contains('p@ss')
	assert spec.host == '::1' && spec.port == 8080
	raw := '%FF'
	if _ := decode_userinfo(&raw) {
		assert false
	} else {
		assert err.msg().contains('UTF-8')
	}
	literal := 'a%GG+b'
	assert decode_userinfo(&literal) or { panic(err) } == literal
}

fn test_no_proxy_preserves_rust_unicode_and_port_rules() {
	host := 'example.com'
	for entry in ['\u2003example.com\u00a0', 'example.com:+443', 'example.com:00080'] {
		assert no_proxy_matches(&entry, &host)
	}
	for entry in ['example.com:65536', 'example.com:4_43', 'example.com:++443'] {
		assert !no_proxy_matches(&entry, &host)
	}
	uppercase := 'Ä.example'
	lowercase := 'ä.example'
	assert !no_proxy_matches(&uppercase, &lowercase)
}

fn test_driver_error_variants_preserve_messages() {
	protocol := EstablishError(ProxyError{ kind: .http_connect_refused, value: 403 })
	transport := EstablishError(TransportError{ message: 'connection closed', os_code: 32 })
	assert protocol.msg() == 'proxy refused CONNECT with HTTP status 403'
	assert transport.msg() == 'connection closed'
	assert transport.code() == 32
}

fn test_missing_host_and_unknown_scheme() {
	bad := Url{ scheme: 'ftp', host: 'p' }
	if _ := parse(&bad) {
		assert false
	} else {
		assert err.msg().contains('unsupported')
	}
	empty := Url{ scheme: 'http' }
	if _ := parse(&empty) {
		assert false
	} else {
		assert err.msg().contains('missing a host')
	}
}

fn test_no_proxy() {
	host := 'sub.Example.com'
	for text in ['example.com', '.example.com', '*.example.com', 'other.org, example.com',
		'example.com:443', '*'] {
		assert no_proxy_matches(&text, &host)
	}
	ip := '::1'
	assert no_proxy_matches(&ip, &ip)
	false_host := 'notexample.com'
	pattern := 'example.com'
	assert !no_proxy_matches(&pattern, &false_host)
	empty := ''
	assert !no_proxy_matches(&empty, &host)
}

fn test_refusal_messages_and_missing_sibling() {
	assert socks5_refusal_message(5) == 'connection refused'
	assert socks5_refusal_message(255) == 'unknown error code 0xff'
	url := Url{ scheme: 'http', host: 'proxy' }
	spec := parse(&url) or { panic(err) }
	if _ := new_handshake(&spec, Target{ kind: .domain, host: 'example.com', port: 443 }) {
		assert false
	}
}
