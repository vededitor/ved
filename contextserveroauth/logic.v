// SPDX-License-Identifier: GPL-3.0-or-later
module contextserveroauth

import crypto.rand
import crypto.sha256
import encoding.base64
import strings

// Plain HTTP is permitted only for the RFC 8252 loopback cases. HTTPS is
// checked before host classification, matching the original function.
pub fn require_https_or_loopback(url &Url) ! {
	if url.scheme == 'https' { return }
	if url.scheme == 'http' {
		match url.host_kind {
			.ipv4 { if url.ipv4 >> 24 == 127 { return } }
			.ipv6 { if ipv6_loopback(url.ipv6) { return } }
			.domain { if url.host.to_lower() == 'localhost' { return } }
			.absent {}
		}
	}
	host := if url.host_kind == .absent { '?' } else { url.host.clone() }
	return error('OAuth endpoint must use HTTPS (got ${url.scheme}://${host})')
}

fn ipv6_loopback(segments [8]u16) bool {
	for i in 0 .. 7 { if segments[i] != 0 { return false } }
	return segments[7] == 1
}

fn blocked_ipv4(ip u32) bool {
	return (ip >> 24) == 10 || (ip & u32(0xfff00000)) == u32(0xac100000)
		|| (ip & u32(0xffff0000)) == u32(0xc0a80000)
		|| (ip & u32(0xffff0000)) == u32(0xa9fe0000)
		|| ip == u32(0xffffffff) || ip == 0
}

fn ipv4_text(ip u32) string {
	return '${ip >> 24}.${(ip >> 16) & 255}.${(ip >> 8) & 255}.${ip & 255}'
}

// Domain names intentionally retain the source's documented DNS-rebinding
// limitation: resolver-level address validation belongs to the HTTP adapter.
pub fn validate_oauth_url(url &Url) ! {
	require_https_or_loopback(url)!
	match url.host_kind {
		.ipv4 {
			if blocked_ipv4(url.ipv4) {
				return error('OAuth endpoint must not point to private/reserved IP: ${ipv4_text(url.ipv4)}')
			}
		}
		.ipv6 {
			mut mapped := url.ipv6[5] == 0xffff
			for i in 0 .. 5 { if url.ipv6[i] != 0 { mapped = false } }
			if mapped {
				ip := (u32(url.ipv6[6]) << 16) | u32(url.ipv6[7])
				if blocked_ipv4(ip) {
					return error('OAuth endpoint must not point to private/reserved IP: ::ffff:${ipv4_text(ip)}')
				}
			}
			mut unspecified := true
			for segment in url.ipv6 { if segment != 0 { unspecified = false } }
			if unspecified || (url.ipv6[0] & 0xff00) == 0xff00 {
				return error('OAuth endpoint must not point to reserved IPv6 address: ${url.host.trim("[]")}')
			}
			// Rust's stable API did not expose is_unique_local, so retain the
			// explicit fc00::/7 prefix test. Link-local IPv6 is not added here.
			if (url.ipv6[0] & 0xfe00) == 0xfc00 {
				return error('OAuth endpoint must not point to IPv6 unique-local address: ${url.host.trim("[]")}')
			}
		}
		else {}
	}
}

pub fn parse_bearer_error(value &string) BearerError {
	return match *value {
		'invalid_request' { .invalid_request }
		'invalid_token' { .invalid_token }
		'insufficient_scope' { .insufficient_scope }
		else { .other }
	}
}

fn rust_whitespace(c rune) bool {
	return c in [rune(9), 10, 11, 12, 13, 32, 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]
		|| (c >= 0x2000 && c <= 0x200a)
}

fn trim_unicode(value &string) string {
	runes := value.runes()
	mut first := 0
	mut last := runes.len
	for first < last && rust_whitespace(runes[first]) { first++ }
	for last > first && rust_whitespace(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

fn split_whitespace(value &string) []string {
	mut result := []string{}
	mut word := []rune{}
	for c in value.runes() {
		if rust_whitespace(c) {
			if word.len > 0 { result << word.clone().string(); word.clear() }
		} else { word << c }
	}
	if word.len > 0 { result << word.string() }
	return result
}

// Parse Unicode characters rather than bytes so escaped quoted characters and
// Rust char::is_whitespace have the same boundaries as in the source.
pub fn parse_auth_params(input &string) map[string]string {
	trimmed_input := trim_unicode(input)
	chars := trimmed_input.runes()
	mut cursor := 0
	mut params := map[string]string{}
	for cursor < chars.len {
		// Skip leading whitespace and commas.
		for cursor < chars.len && (chars[cursor] == `,` || rust_whitespace(chars[cursor])) { cursor++ }
		if cursor >= chars.len { break }
		mut eq := cursor
		for eq < chars.len && chars[eq] != `=` { eq++ }
		if eq == chars.len { break }
		raw_key := chars[cursor..eq].string()
		trimmed := trim_unicode(&raw_key)
		key := unicode_lowercase(&trimmed)
		cursor = eq + 1
		for cursor < chars.len && rust_whitespace(chars[cursor]) { cursor++ }
		mut value := []rune{}
		if cursor < chars.len && chars[cursor] == `"` {
			cursor++
			for cursor < chars.len {
				c := chars[cursor]
				cursor++
				if c == `\\` {
					// An escaped character is taken literally, including a quote.
					if cursor < chars.len { value << chars[cursor]; cursor++ }
				} else if c == `"` { break } else { value << c }
			}
		} else {
			for cursor < chars.len && chars[cursor] != `,` && !rust_whitespace(chars[cursor]) {
				value << chars[cursor]
				cursor++
			}
		}
		if key.len > 0 { params[key] = value.string() }
	}
	return params
}

pub fn parse_www_authenticate(host &Host, header &string) !WwwAuthenticate {
	value := trim_unicode(header)
	if value.len < 6 || value[..6].to_lower() != 'bearer' {
		return error('WWW-Authenticate header does not use Bearer scheme')
	}
	suffix := value[6..]
	params_str := trim_unicode(&suffix)
	if params_str.len == 0 { return WwwAuthenticate{} }
	params := parse_auth_params(&params_str)
	mut metadata := UrlOption{}
	if raw := params['resource_metadata'] {
		url := parse_url(host, &raw) or { return error('invalid resource_metadata URL: ${err.msg()}') }
		metadata = UrlOption{present: true, value: url}
	}
	mut scopes := StringList{}
	if raw := params['scope'] { scopes = StringList{present: true, values: split_whitespace(&raw)} }
	mut code := BearerErrorOption{}
	if raw := params['error'] { code = BearerErrorOption{present: true, value: parse_bearer_error(&raw)} }
	mut description := Text{}
	if raw := params['error_description'] { description = some_text(raw.clone()) }
	return WwwAuthenticate{resource_metadata: metadata, scope: scopes, error: code, error_description: description}
}

pub fn protected_resource_metadata_urls(host &Host, server_url &Url) []Url {
	mut urls := []Url{}
	base := '${server_url.scheme}://${server_url.authority}'
	path := server_url.path.trim_left('/')
	if path.len > 0 {
		text := '${base}/.well-known/oauth-protected-resource/${path}'
		if url := parse_url(host, &text) { urls << url }
	}
	text := '${base}/.well-known/oauth-protected-resource'
	if url := parse_url(host, &text) { urls << url }
	return urls
}

pub fn auth_server_metadata_urls(host &Host, issuer &Url) []Url {
	mut urls := []Url{}
	base := '${issuer.scheme}://${issuer.authority}'
	path := issuer.path.trim('/')
	mut candidates := []string{}
	if path.len > 0 {
		// Issuers with paths try the path-inserted variants first, then OIDC's
		// path-appended location. A root fallback is not added by this source.
		candidates << '${base}/.well-known/oauth-authorization-server/${path}'
		candidates << '${base}/.well-known/openid-configuration/${path}'
		candidates << '${base}/${path}/.well-known/openid-configuration'
	} else {
		candidates << '${base}/.well-known/oauth-authorization-server'
		candidates << '${base}/.well-known/openid-configuration'
	}
	for text in candidates { if url := parse_url(host, &text) { urls << url } }
	return urls
}

pub fn canonical_server_uri(server_url &Url) string {
	mut uri := '${server_url.scheme.to_lower()}://${server_url.host.to_lower()}'
	if server_url.port >= 0 { uri += ':${server_url.port}' }
	if server_url.path != '/' { uri += server_url.path.trim_right('/') }
	return uri
}

pub fn select_scopes(challenge &WwwAuthenticate, metadata &ProtectedResourceMetadata) []string {
	if challenge.scope.present && challenge.scope.values.len > 0 { return challenge.scope.values.clone() }
	if metadata.scopes_supported.present { return metadata.scopes_supported.values.clone() }
	return []string{}
}

pub fn determine_registration_strategy(metadata &AuthServerMetadata) ClientRegistrationStrategy {
	if metadata.client_id_metadata_document_supported {
		return ClientRegistrationStrategy{kind: .cimd, client_id: cimd_url.to_owned()}
	}
	if metadata.registration_endpoint.present {
		return ClientRegistrationStrategy{kind: .dcr, registration_endpoint: metadata.registration_endpoint.value.clone()}
	}
	return ClientRegistrationStrategy{kind: .unavailable}
}

pub fn pkce_from_random(random_bytes &[]u8) PkceChallenge {
	if random_bytes.len != 32 { panic('PKCE requires exactly 32 random bytes') }
	verifier := base64.url_encode(random_bytes)
	digest := sha256.sum(verifier.bytes())
	challenge := base64.url_encode(digest)
	return PkceChallenge{verifier: verifier, challenge: challenge}
}

pub fn generate_pkce_challenge() PkceChallenge {
	// The source RNG is infallible at this API boundary; entropy failures must
	// abort rather than silently generate a predictable verifier.
	bytes := rand.bytes(32) or { panic(err.msg()) }
	return pkce_from_random(&bytes)
}

// WHATWG form_urlencoded leaves only alphanumeric, '*', '-', '.', '_' intact.
// In particular '~' is encoded and a space becomes '+'.
pub fn form_encode(value &string) string {
	hex := '0123456789ABCDEF'
	mut out := strings.new_builder(value.len)
	for b in value.bytes() {
		if (b >= `a` && b <= `z`) || (b >= `A` && b <= `Z`)
			|| (b >= `0` && b <= `9`) || b in [u8(`*`), `-`, `.`, `_`] {
			out.write_u8(b)
		} else if b == ` ` { out.write_u8(`+`) } else {
			out.write_u8(`%`)
			out.write_u8(hex[b >> 4])
			out.write_u8(hex[b & 15])
		}
	}
	return out.str()
}

pub fn form_body(params &[]Pair) string {
	mut parts := []string{}
	for item in params { parts << '${form_encode(&item.key)}=${form_encode(&item.value)}' }
	return parts.join('&')
}

pub fn build_authorization_url(metadata &AuthServerMetadata, client_id &string,
	redirect_uri &string, scopes &[]string, resource &string, pkce &PkceChallenge, state &string) Url {
	mut pairs := [Pair{key: 'response_type', value: 'code'}, Pair{key: 'client_id', value: client_id.clone()},
		Pair{key: 'redirect_uri', value: redirect_uri.clone()}]
	if scopes.len > 0 { pairs << Pair{key: 'scope', value: scopes.join(' ')} }
	pairs << Pair{key: 'resource', value: resource.clone()}
	pairs << Pair{key: 'code_challenge', value: pkce.challenge.clone()}
	pairs << Pair{key: 'code_challenge_method', value: 'S256'}
	pairs << Pair{key: 'state', value: state.clone()}
	mut url := metadata.authorization_endpoint.clone()
	mut prefix := url.serialized.clone()
	if at := prefix.index('#') { prefix = prefix[..at] }
	if at := prefix.index('?') { prefix = prefix[..at] }
	encoded := form_body(&pairs)
	url.query = if url.query.len > 0 { '${url.query}&${encoded}' } else { encoded.clone() }
	url.query_present = true
	url.serialized = '${prefix}?${url.query}'
	if url.fragment_present { url.serialized += '#${url.fragment}' }
	return url
}

pub fn token_exchange_params(code &string, client_id &string, redirect_uri &string,
	code_verifier &string, resource &string, client_secret &Text) []Pair {
	mut params := [Pair{key: 'grant_type', value: 'authorization_code'},
		Pair{key: 'code', value: code.clone()}, Pair{key: 'redirect_uri', value: redirect_uri.clone()},
		Pair{key: 'client_id', value: client_id.clone()}, Pair{key: 'code_verifier', value: code_verifier.clone()},
		Pair{key: 'resource', value: resource.clone()}]
	if client_secret.present { params << Pair{key: 'client_secret', value: client_secret.value.clone()} }
	return params
}

pub fn token_refresh_params(refresh_token &string, client_id &string, resource &string, client_secret &Text) []Pair {
	mut params := [Pair{key: 'grant_type', value: 'refresh_token'},
		Pair{key: 'refresh_token', value: refresh_token.clone()}, Pair{key: 'client_id', value: client_id.clone()},
		Pair{key: 'resource', value: resource.clone()}]
	if client_secret.present { params << Pair{key: 'client_secret', value: client_secret.value.clone()} }
	return params
}

pub fn dcr_registration_body(redirect_uri &string, server_grant_types &StringList, scopes &[]string) DcrBody {
	// Keep our order in the intersection. An absent advertisement means all
	// supported grants; a present empty advertisement means no grants.
	mut grants := []string{}
	for grant in ['authorization_code', 'refresh_token'] {
		if !server_grant_types.present || grant in server_grant_types.values { grants << grant.clone() }
	}
	mut scope := Text{}
	if scopes.len > 0 { scope = some_text(scopes.join(' ')) }
	return DcrBody{redirect_uris: [redirect_uri.clone()], grant_types: grants, scope: scope}
}

fn json_quote(value &string) string {
	hex := '0123456789abcdef'
	mut out := strings.new_builder(value.len + 2)
	out.write_u8(`"`)
	for b in value.bytes() {
		if b == `"` || b == `\\` { out.write_u8(`\\`); out.write_u8(b) }
		else if b < 32 {
			out.write_string('\\u00'); out.write_u8(hex[b >> 4]); out.write_u8(hex[b & 15])
		} else { out.write_u8(b) }
	}
	out.write_u8(`"`)
	return out.str()
}

fn json_strings(values &[]string) string {
	mut quoted := []string{}
	for value in values { quoted << json_quote(value) }
	return '[' + quoted.join(',') + ']'
}

pub fn encode_dcr_body(body &DcrBody) string {
	mut fields := ['"client_name":' + json_quote(&body.client_name),
		'"redirect_uris":' + json_strings(&body.redirect_uris),
		'"grant_types":' + json_strings(&body.grant_types),
		'"response_types":' + json_strings(&body.response_types),
		'"token_endpoint_auth_method":' + json_quote(&body.token_endpoint_auth_method)]
	if body.scope.present { fields << '"scope":' + json_quote(&body.scope.value) }
	return '{' + fields.join(',') + '}'
}
