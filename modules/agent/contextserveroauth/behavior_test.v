// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module contextserveroauth

import net.urllib

struct OAuthFixture {
mut:
	requests []string
	notifications int
	stops int
	polls int
	releases int
	closed_senders int
	clock_reads int
}

__global oauth_fixture OAuthFixture

// Fixture-only normalization for the fixed ASCII HTTPS URLs used below. The
// production adapter must implement url::Url; this is not its replacement.
fn fixture_url(_ u64, text &string) !Url {
	parsed := urllib.parse(text.clone())!
	if !parsed.is_abs() || parsed.host.len == 0 { return error('relative URL') }
	port := parsed.port()
	hostname := parsed.hostname()
	path := parsed.escaped_path()
	return Url{serialized: text.clone(), scheme: parsed.scheme.clone(), authority: parsed.host.clone(),
		host: hostname, host_kind: .domain, port: if port.len > 0 { port.int() } else { -1 },
		path: if path.len == 0 { '/' } else { path.clone() }, query: parsed.raw_query.clone(),
		query_present: text.contains('?'), fragment: parsed.fragment.clone(), fragment_present: text.contains('#'),
		origin: '${parsed.scheme}://${parsed.host}'}
}

fn fixture_send(id u64, request &HttpRequest) !HttpResponse {
	oauth_fixture.requests << '${request.method} ${request.url} ${request.body}'
	if request.url.ends_with('/wrong') { return HttpResponse{status: 404, status_text: '404 Not Found'} }
	if request.url.contains('oauth-protected-resource') { return HttpResponse{status: 200, body: 'resource'} }
	if request.url.contains('oauth-authorization-server') { return HttpResponse{status: 200, body: 'auth'} }
	if request.url.ends_with('/token') {
		if id == 6 { return HttpResponse{status: 400, status_text: '400 Bad Request', body: 'structured-error'} }
		if id == 7 { return HttpResponse{status: 503, body: 'unparsed-error'} }
		if id == 8 { return HttpResponse{status: 200, body_error: some_text('read failed')} }
		return HttpResponse{status: 200, body: 'token'}
	}
	if request.url.ends_with('/register') { return HttpResponse{status: 201, body: 'registration'} }
	return error('unexpected fixture request')
}

fn fixture_decode(id u64, kind DecodeKind, body &string) !Decoded {
	literal_0 := 'https://issuer.example/tenant'
	literal_1 := 'https://issuer.example/authorize'
	literal_2 := 'https://issuer.example/token'
	match kind {
		.protected_resource {
			mut servers := []Url{}
			if id != 2 { servers << fixture_url(0, &literal_0)! }
			return Decoded{kind: kind, protected_resource: ProtectedResourceMetadataResponse{
				authorization_servers: servers, scopes_supported: StringList{present: true, values: ['default']}}}
		}
		.auth_server {
			issuer_text := if id == 3 { 'https://other.example/' } else { 'https://issuer.example/tenant' }
			issuer := fixture_url(0, &issuer_text)!
			return Decoded{kind: kind, auth_server: AuthServerMetadataResponse{
				issuer: UrlOption{present: true, value: issuer},
				authorization_endpoint: UrlOption{present: true, value: fixture_url(0, &literal_1)!},
				token_endpoint: UrlOption{present: true, value: fixture_url(0, &literal_2)!},
				code_challenge_methods_supported: StringList{present: true, values: if id == 4 { ['plain'] } else { ['S256'] }},
				client_id_metadata_document_supported: true}}
		}
		.token { return Decoded{kind: kind, token: TokenResponse{access_token: 'new-access', expires_in: Seconds{present: id != 9, value: 3600}}} }
		.token_error {
			if *body != 'structured-error' { return error('not JSON') }
			return Decoded{kind: kind, token_error: OAuthTokenError{error: 'invalid_grant', error_description: some_text('revoked')}}
		}
		.dcr { return Decoded{kind: kind, dcr: DcrResponse{client_id: 'registered-client'}} }
		else { return error('unexpected fixture decode') }
	}
}

fn fixture_now(_ u64) Instant { oauth_fixture.clock_reads++; return Instant{seconds: 1000, nanoseconds: 500} }
fn fixture_start(_ u64) !CallbackBinding { return CallbackBinding{id: 41, redirect_uri: 'http://127.0.0.1:4141/callback'} }
fn fixture_poll(_ u64, id u64) !NativeCallback {
	assert id == 41
	oauth_fixture.polls++
	if oauth_fixture.polls % 2 == 1 { return NativeCallback{} }
	return NativeCallback{status: .received, callback: OAuthCallback{code: 'secret-code', state: 'secret-state'}}
}
fn fixture_stop(_ u64, id u64) { assert id == 41; oauth_fixture.stops++ }
fn fixture_release(_ u64) { oauth_fixture.releases++ }
fn fixture_close_sender(_ u64, id u64) { assert id == 9; oauth_fixture.closed_senders++ }
fn fixture_notify(_ u64, id u64, session &OAuthSession) ! {
	assert id == 9
	assert session.tokens.access_token == 'new-access'
	assert session.tokens.refresh_token.value == 'old-refresh'
	oauth_fixture.notifications++
}

fn fixture_host(id u64) Host {
	return new_host(id, NativeApi{parse_url: fixture_url, send: fixture_send, decode: fixture_decode,
		now: fixture_now, start_callback: fixture_start, poll_callback: fixture_poll,
		stop_callback: fixture_stop, release: fixture_release, notify_session: fixture_notify, close_sender: fixture_close_sender})
}

fn test_auth_params_preserve_quotes_tokens_case_and_unicode_space() {
	literal_0 := 'bEaReR scope="last\u00a0scope", error=invalid_token'
	literal_1 := 'İKEY=one,ΟΣ=two'
	literal_2 := 'key="value   '
	header := 'SCOPE="one two", error=invalid_token, escaped="a\\\"b\\\\c", SCOPE="last\u00a0scope"'
	params := parse_auth_params(&header)
	assert params['scope'] == 'last\u00a0scope'
	assert params['escaped'] == 'a"b\\c'
	host := fixture_host(1)
	challenge := parse_www_authenticate(&host, &literal_0) or { panic(err) }
	assert challenge.scope.present && challenge.scope.values == ['last', 'scope']
	assert challenge.error.present && challenge.error.value == .invalid_token
	assert !challenge.resource_metadata.present
	non_ascii := parse_auth_params(&literal_1)
	assert non_ascii['i\u0307key'] == 'one'
	assert non_ascii['ος'] == 'two'
	unterminated := parse_auth_params(&literal_2)
	assert unterminated['key'] == 'value'
}

fn denied(url &Url) bool { validate_oauth_url(url) or { return true }; return false }

fn test_tls_and_exact_ip_policy() {
	assert !denied(&Url{scheme: 'http', host_kind: .ipv4, ipv4: 0x7f000001, host: '127.0.0.1'})
	assert !denied(&Url{scheme: 'http', host_kind: .domain, host: 'LOCALHOST'})
	assert denied(&Url{scheme: 'http', host_kind: .domain, host: 'example.com'})
	assert denied(&Url{scheme: 'https', host_kind: .ipv4, ipv4: 0x0a000001, host: '10.0.0.1'})
	assert denied(&Url{scheme: 'https', host_kind: .ipv4, ipv4: 0xac100001, host: '172.16.0.1'})
	assert !denied(&Url{scheme: 'https', host_kind: .ipv4, ipv4: 0xac0f0001, host: '172.15.0.1'})
	assert denied(&Url{scheme: 'https', host_kind: .ipv6, ipv6: [u16(0),0,0,0,0,0xffff,0xc0a8,1]!, host: '[::ffff:192.168.0.1]'})
	assert denied(&Url{scheme: 'https', host_kind: .ipv6, ipv6: [u16(0xfc00),0,0,0,0,0,0,1]!, host: '[fc00::1]'})
	assert !denied(&Url{scheme: 'https', host_kind: .ipv6, ipv6: [u16(0xfe80),0,0,0,0,0,0,1]!, host: '[fe80::1]'})
}

fn test_metadata_priority_and_cross_origin_filter() {
	literal_0 := 'https://server.example/mcp'
	literal_1 := 'Bearer resource_metadata="https://server.example/wrong"'
	literal_2 := 'Bearer resource_metadata="https://attacker.example/metadata"'
	literal_3 := 'https://issuer.example/tenant/'
	host := fixture_host(1)
	server := fixture_url(0, &literal_0) or { panic(err) }
	header := parse_www_authenticate(&host, &literal_1) or { panic(err) }
	candidates := protected_resource_candidates(&host, &server, &header)
	assert candidates.len == 3
	assert candidates[0].serialized.ends_with('/wrong')
	assert candidates[1].serialized == 'https://server.example/.well-known/oauth-protected-resource/mcp'
	assert candidates[2].serialized == 'https://server.example/.well-known/oauth-protected-resource'
	other := parse_www_authenticate(&host, &literal_2) or { panic(err) }
	filtered := protected_resource_candidates(&host, &server, &other)
	assert filtered.len == 2
	issuer := fixture_url(0, &literal_3) or { panic(err) }
	auth_urls := auth_server_metadata_urls(&host, &issuer)
	assert auth_urls.len == 3
	assert auth_urls[0].serialized == 'https://issuer.example/.well-known/oauth-authorization-server/tenant'
	assert auth_urls[2].serialized == 'https://issuer.example/tenant/.well-known/openid-configuration'
}

fn test_scope_registration_body_and_exact_form_encoding() {
	literal_0 := 'http://127.0.0.1:123/callback'
	literal_1 := 'redirect'
	literal_2 := 'A z~*+/é'
	metadata := ProtectedResourceMetadata{scopes_supported: StringList{present: true, values: ['default']}}
	assert select_scopes(&WwwAuthenticate{scope: StringList{present: true}}, &metadata) == ['default']
	assert select_scopes(&WwwAuthenticate{scope: StringList{present: true, values: ['required']}}, &metadata) == ['required']
	grants := StringList{present: true, values: ['refresh_token', 'unsupported', 'authorization_code']}
	body := dcr_registration_body(&literal_0, &grants, &['one', 'two'])
	assert body.grant_types == ['authorization_code', 'refresh_token']
	assert encode_dcr_body(&body).contains('"scope":"one two"')
	no_scope := dcr_registration_body(&literal_1, &StringList{present: true}, &[]string{})
	assert no_scope.grant_types.len == 0
	assert !encode_dcr_body(&no_scope).contains('"scope"')
	assert form_encode(&literal_2) == 'A+z%7E*%2B%2F%C3%A9'
}

fn test_pkce_known_vector_authorization_query_and_redaction() {
	literal_0 := 'https://issuer.example/authorize?old=1#finish'
	literal_1 := 'client'
	literal_2 := 'redirect'
	literal_3 := 'resource'
	literal_4 := 'state'
	bytes := []u8{len: 32, init: u8(index)}
	pkce := pkce_from_random(&bytes)
	assert pkce.verifier == 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8'
	assert pkce.challenge == '6oZqdX5MOLq_qBJ8vppAnT4fk6AP8UiP9zX8-Rev_9A'
	assert !pkce.str().contains(pkce.verifier)
	host := fixture_host(1)
	endpoint := parse_url(&host, &literal_0) or { panic(err) }
	url := build_authorization_url(&AuthServerMetadata{authorization_endpoint: endpoint}, &literal_1, &literal_2, &['a', 'b'], &literal_3, &pkce, &literal_4)
	assert url.serialized.contains('?old=1&response_type=code&client_id=client')
	assert url.serialized.ends_with('&state=state#finish')
	assert url.serialized.contains('scope=a+b')
	callback := OAuthCallback{code: 'private-code', state: 'private-state'}
	assert !callback.str().contains('private-')
	tokens := OAuthTokens{access_token: 'private-access', refresh_token: some_text('private-refresh')}
	assert !tokens.str().contains('private-')
	registration := OAuthClientRegistration{client_id: 'visible', client_secret: some_text('private-secret')}
	assert !registration.str().contains('private-')
}

fn test_discovery_fallback_and_terminal_document_errors() {
	literal_0 := 'https://server.example/mcp'
	literal_1 := 'Bearer resource_metadata="https://server.example/wrong",scope="chosen"'
	literal_2 := 'http://127.0.0.1:55/callback'
	oauth_fixture.requests.clear()
	host := fixture_host(1)
	server := fixture_url(0, &literal_0) or { panic(err) }
	challenge := parse_www_authenticate(&host, &literal_1) or { panic(err) }
	discovery := discover(&host, &server, &challenge) or { panic(err) }
	assert discovery.scopes == ['chosen']
	assert discovery.resource_metadata.resource.serialized == server.serialized
	assert oauth_fixture.requests.len == 3
	registration := resolve_client_registration(&host, &discovery, &literal_2) or { panic(err) }
	assert registration.client_id == cimd_url
	for scenario in [u64(2), 3, 4] {
		bad_host := fixture_host(scenario)
		mut rejected := false
		discover(&bad_host, &server, &WwwAuthenticate{}) or {
			rejected = true
			if scenario == 2 { assert err.msg().contains('no authorization_servers') }
			if scenario == 3 { assert err.msg().contains('issuer mismatch') }
			if scenario == 4 { assert err.msg().contains('does not support S256') }
			OAuthDiscovery{}
		}
		assert rejected
	}
}

fn test_expiry_boundary_and_overflow() {
	current := Instant{seconds: 1000, nanoseconds: 500}
	assert access_token_is_expired(&OAuthTokens{expires_at: Expiry{present: true, value: Instant{seconds: 1030, nanoseconds: 500}}}, current)
	assert !access_token_is_expired(&OAuthTokens{expires_at: Expiry{present: true, value: Instant{seconds: 1030, nanoseconds: 501}}}, current)
	assert !access_token_is_expired(&OAuthTokens{}, current)
	assert !access_token_is_expired(&OAuthTokens{expires_at: Expiry{present: true}}, Instant{seconds: i64(9223372036854775807)})
}

fn provider_refresh_case() {
	literal_0 := 'https://issuer.example/token'
	literal_1 := 'https://server.example/mcp/?ignored=1'
	provider_host := fixture_host(5)
	endpoint := fixture_url(0, &literal_0) or { panic(err) }
	resource := fixture_url(0, &literal_1) or { panic(err) }
	provider := new_provider(OAuthSession{token_endpoint: endpoint, resource: resource,
		client_registration: OAuthClientRegistration{client_id: 'client'},
		tokens: OAuthTokens{access_token: 'old-access', refresh_token: some_text('old-refresh'), expires_at: Expiry{present: true, value: Instant{seconds: 900}}}}, provider_host, [u64(9)])
	assert !provider.access_token().present
	assert provider.try_refresh() or { panic(err) }
	assert provider.access_token().value == 'new-access'
	snapshot := provider.session_snapshot()
	assert snapshot.tokens.refresh_token.value == 'old-refresh'
	assert snapshot.tokens.expires_at.value.seconds == 4600
	assert !provider.str().contains('new-access')
}

fn test_provider_refresh_preserves_token_and_persists_under_lock() {
	before := oauth_fixture.notifications
	closed := oauth_fixture.closed_senders
	released := oauth_fixture.releases
	provider_refresh_case()
	assert oauth_fixture.notifications == before + 1
	assert oauth_fixture.closed_senders == closed + 1
	assert oauth_fixture.releases == released + 1
}

fn callback_case(complete bool) {
	callback_host := fixture_host(1)
	mut future := start_callback_server(&callback_host) or { panic(err) }
	assert host_count(&callback_host) == 2
	if complete {
		first := future.poll() or { panic(err) }
		assert !first.ready
		second := future.poll() or { panic(err) }
		assert second.ready && second.callback.code == 'secret-code'
	}
}

fn test_callback_wait_cancel_and_release_once() {
	before := oauth_fixture.stops
	released := oauth_fixture.releases
	callback_case(true)
	assert oauth_fixture.stops == before + 1
	assert oauth_fixture.releases == released + 1
	callback_case(false)
	assert oauth_fixture.stops == before + 2
	assert oauth_fixture.releases == released + 2
}

fn test_typed_token_error_and_raw_failure() {
	literal_0 := 'https://issuer.example/token'
	endpoint := fixture_url(0, &literal_0) or { panic(err) }
	for scenario in [u64(6), 7, 8] {
		host := fixture_host(scenario)
		mut rejected := false
		post_token_request(&host, &endpoint, &[]Pair{}) or {
			rejected = true
			if scenario == 6 { assert err is OAuthTokenError; assert err.msg() == 'OAuth token error: invalid_grant (revoked)' }
			if scenario == 7 { assert err.msg().contains('503: unparsed-error') }
			if scenario == 8 { assert err.msg() == 'read failed' }
			OAuthTokens{}
		}
		assert rejected
	}
}

fn test_clock_is_only_read_for_present_expiry() {
	endpoint_text := 'https://issuer.example/token'
	endpoint := fixture_url(0, &endpoint_text) or { panic(err) }
	no_expiry_host := fixture_host(9)
	before := oauth_fixture.clock_reads
	tokens := post_token_request(&no_expiry_host, &endpoint, &[]Pair{}) or { panic(err) }
	assert !tokens.expires_at.present
	assert oauth_fixture.clock_reads == before
	no_expiry_provider := new_provider(OAuthSession{tokens: OAuthTokens{access_token: 'non-expiring'}}, no_expiry_host.clone(), []u64{})
	assert no_expiry_provider.access_token().value == 'non-expiring'
	assert oauth_fixture.clock_reads == before
	expiring_host := fixture_host(1)
	with_expiry := post_token_request(&expiring_host, &endpoint, &[]Pair{}) or { panic(err) }
	assert with_expiry.expires_at.present
	assert oauth_fixture.clock_reads == before + 1
}
