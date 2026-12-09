// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/http_proxy/src/proxy/upstream.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 881).
module proxyupstream

import net.urllib
import os
import sync.arc

// Upstream HTTP proxy configuration: URL parsing, auth, and NO_PROXY rules.
// Parent HTTPS_PROXY/HTTP_PROXY/ALL_PROXY settings chain outbound connections
// through the configured HTTP proxy, except for destinations matching NO_PROXY.
// HTTPS upstream proxies would require a TLS handshake and remain unsupported.

/// Upstream HTTP proxy used for chaining outbound connections.
/// Clones share the parsed NO_PROXY matcher through Arc instead of reparsing it.
pub struct UpstreamProxy implements IClone, Drop {
pub:
	// The user's trusted upstream may be a hostname or an IP literal.
	host string
	port u16
	// Basic credentials are decoded for the wire, and never formatted in logs.
	auth ?UpstreamAuth
mut:
	no_proxy arc.Arc[NoProxy] @[required]
}

pub fn (proxy &UpstreamProxy) clone() UpstreamProxy {
	return UpstreamProxy{host: proxy.host.clone(), port: proxy.port,
		auth: if auth := proxy.auth { auth.clone() } else { none }, no_proxy: proxy.no_proxy.clone()}
}

pub fn (mut proxy UpstreamProxy) drop() { proxy.no_proxy.drop() }

pub fn (proxy &UpstreamProxy) debug() string {
	// Include host/port but not credentials or the matcher's opaque rule variants.
	auth := if proxy.auth != none { 'Some("<redacted>")' } else { 'None' }
	return 'UpstreamProxy { host: "${proxy.host}", port: ${proxy.port}, auth: ${auth}, .. }'
}

/// Basic credentials for the upstream proxy.
pub struct UpstreamAuth implements IClone { pub: user string; password string }
pub fn (_ &UpstreamAuth) debug() string {
	// Don't print credentials, even in Debug output.
	return 'UpstreamAuth { user: "<redacted>", password: "<redacted>" }'.to_owned()
}

// V represents Result<Option<T>> with an owning result record.
pub struct ProxyResult { mut: owners []UpstreamProxy }
pub fn (result &ProxyResult) has_proxy() bool { return result.owners.len > 0 }
// Taking the array element transfers its ownership and empties the result.
// This avoids returning a copied owning payload from an optional field.
pub fn (mut result ProxyResult) take() !UpstreamProxy {
	if result.owners.len == 0 { return error('no upstream proxy configured') }
	return result.owners.pop()
}

/// Read uppercase/lowercase HTTPS_PROXY, ALL_PROXY, HTTP_PROXY and NO_PROXY.
/// No upstream configured is a successful empty result; the pure constructor
/// below remains the testable surface.
pub fn from_env() !ProxyResult {
	url := first_nonempty_env(['HTTPS_PROXY', 'https_proxy', 'ALL_PROXY', 'all_proxy', 'HTTP_PROXY', 'http_proxy'])
	no_proxy := first_nonempty_env(['NO_PROXY', 'no_proxy'])
	if value := url {
		if rules := no_proxy { return parse(&value, &rules) }
		return parse(&value, none)
	}
	if rules := no_proxy { return parse(none, &rules) }
	return parse(none, none)
}

/// Parse an (HTTPS_PROXY, NO_PROXY) pair. Inputs are borrowed; the proxy owns
/// its parsed host/credentials and shares only its immutable parsed matcher.
/// Accept http://[user[:pass]@]host[:port][/path], or bare host:port. Ignore paths.
pub fn parse(https_proxy ?&string, no_proxy ?&string) !ProxyResult {
	rules := if value := no_proxy { (*value).clone() } else { '' }
	matcher := arc.new(parse_no_proxy(&rules))
	if url := https_proxy { return ProxyResult{owners: [parse_url(url, matcher)!]} }
	mut unused := matcher
	unused.drop()
	return ProxyResult{}
}

fn parse_url(input &string, matcher arc.Arc[NoProxy]) !UpstreamProxy {
	mut matcher_owner := matcher
	// Explicit cleanup is idempotent and covers failed construction on the
	// current compiler; success transfers a clone into the returned proxy.
	defer { matcher_owner.drop() }
	url := input.trim_space()
	// Url requires a scheme; bare host:port is common in proxy configuration.
	normalized := if url.contains('://') { url.clone() } else { 'http://${url}' }
	scheme_end := normalized.index('://') or { return error("parsing upstream proxy url '${url}'") }
	scheme := normalized[..scheme_end].to_lower()
	if scheme != 'http' { return error("unsupported upstream proxy scheme '${scheme}://' in '${url}': only http:// is supported") }
	// Parse authority separately so percent decoding is applied exactly once,
	// including invalid UTF-8 and malformed percent escapes accepted by Url.
	remaining := normalized[scheme_end + 3..]
	mut authority_end := remaining.len
	for delimiter in ['/', '?', '#'] {
		if position := remaining.index(delimiter) { if position < authority_end { authority_end = position } }
	}
	authority := remaining[..authority_end]
	mut host_port := authority.clone()
	mut auth := ?UpstreamAuth(none)
	if at := authority.last_index('@') {
		credentials := authority[..at]
		host_port = authority[at + 1..].clone()
		colon := credentials.index(':') or { credentials.len }
		username := credentials[..colon]
		if username.len > 0 {
			password := if colon < credentials.len { credentials[colon + 1..] } else { '' }
			auth = UpstreamAuth{user: percent_decode(&username), password: percent_decode(&password)}
		}
	}
	parsed := urllib.parse('http://${host_port}') or { return error("parsing upstream proxy url '${url}': ${err}") }
	if parsed.host.len == 0 { return error("upstream proxy url '${url}' has no host") }
	// IPv6 URL brackets are syntax; socket-address consumers require bare hosts.
	host := parsed.hostname().to_lower()
	if host.len == 0 { return error("upstream proxy url '${url}' has no host") }
	port_text := parsed.port()
	// Both an omitted port and explicit scheme-default port mean port 80.
	mut port := u16(80)
	if port_text.len > 0 {
		mut value := u64(0)
		for byte in port_text.bytes() {
			if byte < `0` || byte > `9` { return error("parsing upstream proxy url '${url}': invalid port") }
			value = value * 10 + u64(byte - `0`)
			if value > 65535 { return error("parsing upstream proxy url '${url}': invalid port") }
		}
		port = u16(value)
	}
	return UpstreamProxy{host: host, port: port, auth: auth, no_proxy: matcher_owner.clone()}
}

/// Whether this destination bypasses the upstream. The matcher receives an
/// http URL with an explicit port, so its default-scheme port is irrelevant.
pub fn (proxy &UpstreamProxy) bypasses(host &string, port u16) bool {
	// Normalized IPv6 hosts need their brackets back when constructing a URL.
	url := if host.contains(':') && !host.starts_with('[') { 'http://[${*host}]:${port}' }
		else { 'http://${*host}:${port}' }
	return proxy.no_proxy.get().matches(&url)
}

fn first_nonempty_env(names []string) ?string {
	for name in names {
		if value := os.getenv_opt(name) {
			if value.trim_space().len > 0 { return value.clone() }
		}
	}
	return none
}

fn percent_decode(input &string) string {
	mut bytes := []u8{cap: input.len}
	mut i := 0
	for i < input.len {
		if (*input)[i] == `%` && i + 2 < input.len {
			high := hex_value((*input)[i + 1]); low := hex_value((*input)[i + 2])
			if high >= 0 && low >= 0 { bytes << u8(high * 16 + low); i += 3; continue }
		}
		bytes << (*input)[i]; i++
	}
	return utf8_lossy(&bytes)
}

pub fn (proxy &UpstreamProxy) str() string {
	// Don't print credentials. Restore brackets around stored IPv6 literals.
	return if proxy.host.contains(':') { 'http://[${proxy.host}]:${proxy.port}' }
		else { 'http://${proxy.host}:${proxy.port}' }
}

// Introspection for ownership tests; Arc clones preserve allocation identity.
pub fn (proxy &UpstreamProxy) matcher_owner_count() int { return int(proxy.no_proxy.strong_count()) }
pub fn (proxy &UpstreamProxy) shares_matcher(other &UpstreamProxy) bool { return arc.ptr_eq(&proxy.no_proxy, &other.no_proxy) }
