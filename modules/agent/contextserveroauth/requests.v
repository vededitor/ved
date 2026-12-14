// SPDX-License-Identifier: GPL-3.0-or-later
module contextserveroauth

fn same_origin(left &Url, right &Url) bool {
	// Opaque URL origins are not reusable HTTP origins.
	if left.opaque_origin || right.opaque_origin { return false }
	return left.origin == right.origin
}

pub fn protected_resource_candidates(host &Host, server_url &Url, challenge &WwwAuthenticate) []Url {
	mut candidates := []Url{}
	if challenge.resource_metadata.present {
		url := challenge.resource_metadata.value.clone()
		if same_origin(&url, server_url) {
			// The header URL comes first. Deduplicate fallback URLs, preserving
			// the source priority when a buggy server repeats a path component.
			candidates << url.clone()
		} else {
			log_message(host, true, 'Ignoring cross-origin resource_metadata URL ${url.serialized} (server origin: ${server_url.origin})')
		}
	}
	fallbacks := protected_resource_metadata_urls(host, server_url)
	for fallback in fallbacks {
		mut found := false
		for candidate in candidates { if candidate.serialized == fallback.serialized { found = true; break } }
		if !found { candidates << fallback.clone() }
	}
	return candidates
}

pub fn fetch_json(host &Host, url &Url, kind DecodeKind) !Decoded {
	validate_oauth_url(url)!
	response := send(host, HttpRequest{method: 'GET', url: url.serialized.clone(),
		headers: [Pair{key: 'Accept', value: 'application/json'}]})!
	if response.status < 200 || response.status >= 300 {
		return error('HTTP ${status_text(&response)} fetching ${url.serialized}')
	}
	body := read_body(&response)!
	return decode(host, kind, &body) or { return error('failed to parse JSON from ${url.serialized}: ${err.msg()}') }
}

pub fn fetch_protected_resource_metadata(host &Host, server_url &Url,
	challenge &WwwAuthenticate) !ProtectedResourceMetadata {
	candidates := protected_resource_candidates(host, server_url, challenge)
	for url in candidates {
		decoded := fetch_json(host, &url, .protected_resource) or {
			log_message(host, false, 'Failed to fetch Protected Resource Metadata from ${url.serialized}: ${err.msg()}')
			continue
		}
		response := decoded.protected_resource.clone()
		// A valid document without authorization servers is a terminal error,
		// unlike a fetch/decode failure; do not continue to later candidates.
		if response.authorization_servers.len == 0 {
			return error('Protected Resource Metadata at ${url.serialized} has no authorization_servers')
		}
		resource := if response.resource.present { response.resource.value.clone() } else { server_url.clone() }
		return ProtectedResourceMetadata{resource: resource, authorization_servers: response.authorization_servers.clone(),
			scopes_supported: response.scopes_supported.clone()}
	}
	return error('Could not fetch Protected Resource Metadata for ${server_url.serialized}')
}

pub fn fetch_auth_server_metadata(host &Host, issuer &Url) !AuthServerMetadata {
	candidates := auth_server_metadata_urls(host, issuer)
	for url in candidates {
		decoded := fetch_json(host, &url, .auth_server) or {
			log_message(host, false, 'Failed to fetch Auth Server Metadata from ${url.serialized}: ${err.msg()}')
			continue
		}
		response := decoded.auth_server.clone()
		reported_issuer := if response.issuer.present { response.issuer.value.clone() } else { issuer.clone() }
		if reported_issuer.serialized != issuer.serialized {
			return error('Auth server metadata issuer mismatch: expected ${issuer.serialized}, got ${reported_issuer.serialized}')
		}
		if !response.authorization_endpoint.present { return error('missing authorization_endpoint') }
		if !response.token_endpoint.present { return error('missing token_endpoint') }
		return AuthServerMetadata{issuer: reported_issuer,
			authorization_endpoint: response.authorization_endpoint.value.clone(),
			token_endpoint: response.token_endpoint.value.clone(),
			registration_endpoint: response.registration_endpoint.clone(),
			scopes_supported: response.scopes_supported.clone(), grant_types_supported: response.grant_types_supported.clone(),
			code_challenge_methods_supported: response.code_challenge_methods_supported.clone(),
			client_id_metadata_document_supported: response.client_id_metadata_document_supported}
	}
	return error('Could not fetch Authorization Server Metadata for ${issuer.serialized}')
}

pub fn discover(host &Host, server_url &Url, challenge &WwwAuthenticate) !OAuthDiscovery {
	resource := fetch_protected_resource_metadata(host, server_url, challenge)!
	if resource.authorization_servers.len == 0 { return error('no authorization servers in resource metadata') }
	metadata := fetch_auth_server_metadata(host, &resource.authorization_servers[0])!
	// S256 is mandatory; an absent advertisement and a present unsupported
	// list have distinct errors, matching the source match arms.
	if !metadata.code_challenge_methods_supported.present {
		return error('authorization server does not advertise code_challenge_methods_supported')
	}
	if 'S256' !in metadata.code_challenge_methods_supported.values {
		return error('authorization server does not support S256 PKCE')
	}
	scopes := select_scopes(challenge, &resource)
	return OAuthDiscovery{resource_metadata: resource, auth_server_metadata: metadata, scopes: scopes}
}

pub fn resolve_client_registration(host &Host, discovery &OAuthDiscovery,
	redirect_uri &string) !OAuthClientRegistration {
	strategy := determine_registration_strategy(&discovery.auth_server_metadata)
	match strategy.kind {
		.cimd { return OAuthClientRegistration{client_id: strategy.client_id.clone()} }
		.dcr {
			// DCR repeats for each flow because the actual loopback port changes.
			return perform_dcr(host, &strategy.registration_endpoint, redirect_uri,
				&discovery.auth_server_metadata.grant_types_supported, &discovery.scopes)
		}
		.unavailable { return error('authorization server supports neither CIMD nor DCR') }
	}
}

pub fn perform_dcr(host &Host, endpoint &Url, redirect_uri &string,
	server_grant_types &StringList, scopes &[]string) !OAuthClientRegistration {
	validate_oauth_url(endpoint)!
	body := dcr_registration_body(redirect_uri, server_grant_types, scopes)
	response := send(host, HttpRequest{method: 'POST', url: endpoint.serialized.clone(),
		headers: [Pair{key: 'Content-Type', value: 'application/json'}, Pair{key: 'Accept', value: 'application/json'}],
		body: encode_dcr_body(&body)})!
	if response.status < 200 || response.status >= 300 {
		error_body := read_body(&response)!
		return error('DCR failed with status ${status_text(&response)}: ${error_body}')
	}
	response_body := read_body(&response)!
	decoded := decode(host, .dcr, &response_body) or { return error('failed to parse DCR response: ${err.msg()}') }
	return OAuthClientRegistration{client_id: decoded.dcr.client_id.clone(), client_secret: decoded.dcr.client_secret.clone()}
}

pub fn exchange_code(host &Host, metadata &AuthServerMetadata, code &string, client_id &string,
	redirect_uri &string, code_verifier &string, resource &string, client_secret &Text) !OAuthTokens {
	params := token_exchange_params(code, client_id, redirect_uri, code_verifier, resource, client_secret)
	return post_token_request(host, &metadata.token_endpoint, &params)
}

pub fn refresh_tokens(host &Host, endpoint &Url, refresh_token &string, client_id &string,
	resource &string, client_secret &Text) !OAuthTokens {
	params := token_refresh_params(refresh_token, client_id, resource, client_secret)
	return post_token_request(host, endpoint, &params)
}

pub fn post_token_request(host &Host, endpoint &Url, params &[]Pair) !OAuthTokens {
	validate_oauth_url(endpoint)!
	response := send(host, HttpRequest{method: 'POST', url: endpoint.serialized.clone(),
		headers: [Pair{key: 'Content-Type', value: 'application/x-www-form-urlencoded'}, Pair{key: 'Accept', value: 'application/json'}],
		body: form_body(params)})!
	if response.status < 200 || response.status >= 300 {
		error_body := read_body(&response)!
		// RFC 6749 structured errors retain a distinct IError type. If decoding
		// fails, report the original HTTP status and unparsed response body.
		if decoded := decode(host, .token_error, &error_body) { return decoded.token_error.clone() }
		return error('token request failed with status ${status_text(&response)}: ${error_body}')
	}
	body := read_body(&response)!
	decoded := decode(host, .token, &body) or { return error('failed to parse token response: ${err.msg()}') }
	// The Rust Option::map does not read the clock when expires_in is absent.
	current := if decoded.token.expires_in.present { now(host) } else { Instant{} }
	return into_tokens(decoded.token.clone(), current)
}

pub fn into_tokens(response TokenResponse, current Instant) OAuthTokens {
	mut expiry := Expiry{}
	if response.expires_in.present {
		secs := response.expires_in.value
		if secs > u64(9223372036854775807) || current.seconds > i64(9223372036854775807) - i64(secs) {
			panic('overflow when adding duration to SystemTime')
		}
		expiry = Expiry{present: true, value: Instant{seconds: current.seconds + i64(secs), nanoseconds: current.nanoseconds}}
	}
	return OAuthTokens{access_token: response.access_token.clone(), refresh_token: response.refresh_token.clone(), expires_at: expiry}
}
