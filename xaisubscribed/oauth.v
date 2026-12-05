// SPDX-License-Identifier: GPL-3.0-or-later
module xaisubscribed

import crypto.sha256
import encoding.base64
import encoding.utf8
import json2
import sync.arc

pub fn now_ms(mut host Host) u64 {
	reading := host.now()
	if reading.valid { return reading.milliseconds }
	host.log(.error, 'System clock is before UNIX epoch: ${reading.error_value.msg()}')
	return 0
}

pub fn pkce_challenge(verifier &string) string {
	return base64.url_encode(sha256.sum(verifier.bytes()))
}

fn form_component(value &string) string {
	mut result := []u8{cap: value.len}
	alphabet := '0123456789ABCDEF'
	for byte in value.bytes() {
		if byte.is_alnum() || byte in [u8(`*`), `-`, `.`, `_`] {
			result << byte
		} else if byte == u8(` `) {
			result << u8(`+`)
		} else {
			result << u8(`%`)
			result << alphabet[int(byte >> 4)]
			result << alphabet[int(byte & 15)]
		}
	}
	return result.bytestr()
}

fn form_body(keys &[]string, values &[]string) string {
	mut pairs := []string{}
	for index in 0 .. keys.len { pairs << '${(*keys)[index]}=${form_component(&(*values)[index])}' }
	return pairs.join('&')
}

pub fn build_authorize_request(redirect_uri &string, verifier &string, oauth_state &string) !string {
	challenge := pkce_challenge(verifier)
	keys := ['client_id', 'redirect_uri', 'scope', 'response_type', 'code_challenge',
		'code_challenge_method', 'state', 'nonce']
	values := [client_id.to_owned(), redirect_uri.clone(), oauth_scope.to_owned(), 'code'.to_owned(),
		challenge, 'S256'.to_owned(), oauth_state.clone(), oauth_state.clone()]
	return '${authorize_url}?${form_body(&keys, &values)}'
}

pub fn new_pkce_authorize_request(redirect_uri string, mut host Host) !PkceAuthorizeRequest {
	verifier_bytes := host.random_bytes(32)
	assert verifier_bytes.len == 32
	verifier := base64.url_encode(verifier_bytes)
	state_bytes := host.random_bytes(16)
	assert state_bytes.len == 16
	oauth_state := state_bytes.hex()
	url := build_authorize_request(&redirect_uri, &verifier, &oauth_state)!
	return PkceAuthorizeRequest{ authorize_url: url, verifier: verifier, state: oauth_state, redirect_uri: redirect_uri }
}

struct TokenFields {
	access_token  string
	refresh_token ?string
	id_token      ?string
	expires_in    u64
	email         ?string
}

struct CredentialFields {
	access_token  string
	refresh_token string
	expires_at_ms u64
	email         ?string
}

fn validate_fields(raw &string, keys &[]string) ! {
	if !utf8.validate_str(*raw) { return failure('invalid UTF-8') }
	object := json2.decode[map[string]json2.Any](*raw, strict: true)!
	for index in 0 .. keys.len {
		key := (*keys)[index]
		if key !in object { return failure('missing field `${key}`') }
	}
}

fn token_fields_to_response(fields &TokenFields) TokenResponse {
	return TokenResponse{ access_token: fields.access_token.clone(), refresh_token: if value := fields.refresh_token {
		some_text(value.clone())
	} else {
		Text{}
	}, id_token: if value := fields.id_token { some_text(value.clone()) } else { Text{} }, expires_in: fields.expires_in, email: if value := fields.email {
		some_text(value.clone())
	} else {
		Text{}
	} }
}

pub fn parse_token_response(raw &string) !TokenResponse {
	validate_fields(raw, &['access_token', 'expires_in'])!
	fields := json2.decode[TokenFields](*raw, strict: true)!
	return token_fields_to_response(&fields)
}

pub fn credentials_from_bytes(bytes &[]u8) !Credentials {
	raw := bytes.bytestr()
	validate_fields(&raw, &['access_token', 'refresh_token', 'expires_at_ms'])!
	fields := json2.decode[CredentialFields](raw, strict: true)!
	return Credentials{ access_token: fields.access_token.clone(), refresh_token: fields.refresh_token.clone(), expires_at_ms: fields.expires_at_ms, email: if value := fields.email {
		some_text(value.clone())
	} else {
		Text{}
	} }
}

pub fn credentials_to_bytes(credentials &Credentials) []u8 {
	email := if credentials.email.present { json2.encode(credentials.email.value) } else { 'null' }
	return ('{"access_token":' + json2.encode(credentials.access_token) + ',"refresh_token":' + json2.encode(credentials.refresh_token) + ',"expires_at_ms":' + credentials.expires_at_ms.str() + ',"email":' + email + '}').bytes()
}

pub fn extract_email_claim(jwt &string) ?string {
	segments := jwt.split('.')
	if segments.len < 2 { return none }
	encoded := segments[1]
	if encoded.len % 4 == 1 || encoded.bytes().any(!(it.is_alnum() || it in [u8(`-`), `_`])) {
		return none
	}
	decoded := base64.url_decode(encoded)
	if base64.url_encode(decoded) != encoded { return none }
	payload := decoded.bytestr()
	if !utf8.validate_str(payload) { return none }
	object := json2.decode[map[string]json2.Any](payload, strict: true) or { return none }
	if claim := object['email'] {
		if claim is string { return claim.clone() }
	}
	return none
}

pub fn redact_token_body(body &string) string {
	if body.len <= 240 { return body.clone() }
	// Rust's byte slice also rejects a cut inside a UTF-8 scalar.
	if u8((*body)[240]) & 0xc0 == 0x80 {
		panic('token response truncation is not on a UTF-8 boundary')
	}
	return (*body)[..240] + '…'
}

fn as_failure(err IError) Failure {
	if err is Failure {
		return Failure{ message: err.message.clone(), alternate: err.alternate.clone(), debug_text: err.debug_text.clone() }
	}
	return failure(err.msg())
}

pub struct TokenPoll {
pub:
	state       PollState
	error_kind  RefreshErrorKind
	error_value Failure
pub mut:
	tokens []TokenResponse
}

pub struct TokenExchange implements Drop {
mut:
	operations []arc.Arc[Resource]
	errors     []Failure
	refresh    bool
	done       bool
	released   bool
}

fn start_token_exchange(client &arc.Arc[Resource], body string, refresh bool, mut host Host) TokenExchange {
	operation := host.start_http(client, HttpRequest{ url: token_url.to_owned(), headers: {
		'Content-Type': 'application/x-www-form-urlencoded'
	}, body: body }) or { return TokenExchange{ refresh: refresh, errors: [as_failure(err)] } }
	return TokenExchange{ refresh: refresh, operations: [operation] }
}

pub fn exchange_code(client &arc.Arc[Resource], code &string, verifier &string, redirect_uri &string, mut host Host) TokenExchange {
	keys := ['grant_type', 'client_id', 'code', 'redirect_uri', 'code_verifier']
	values := ['authorization_code'.to_owned(), client_id.to_owned(), code.clone(),
		redirect_uri.clone(), verifier.clone()]
	return start_token_exchange(client, form_body(&keys, &values), false, mut host)
}

pub fn refresh_token(client &arc.Arc[Resource], token &string, mut host Host) TokenExchange {
	keys := ['grant_type', 'client_id', 'refresh_token']
	values := ['refresh_token'.to_owned(), client_id.to_owned(), token.clone()]
	return start_token_exchange(client, form_body(&keys, &values), true, mut host)
}

pub fn (mut exchange TokenExchange) poll(mut host Host) TokenPoll {
	if exchange.done { return TokenPoll{} }
	if exchange.errors.len > 0 {
		exchange.done = true
		return TokenPoll{ state: .failed, error_kind: .transient, error_value: exchange.errors[0].clone() }
	}
	mut response := host.poll_http(&exchange.operations[0])
	if response.state == .pending { return TokenPoll{} }
	exchange.done = true
	release_resources(mut exchange.operations)
	if response.state == .failed {
		return TokenPoll{ state: .failed, error_kind: .transient, error_value: response.error_value.clone() }
	}
	value := response.values.pop()
	if value.status < 200 || value.status >= 300 {
		operation := if exchange.refresh { 'refresh' } else { 'exchange' }
		problem := failure('Token ${operation} failed (HTTP ${value.status_display}): ${redact_token_body(&value.body)}')
		return TokenPoll{ state: .failed, error_kind: if exchange.refresh && value.status in [
			u16(400),
			401,
			403,
		] {
			.fatal
		} else {
			.transient
		}, error_value: problem }
	}
	tokens := parse_token_response(&value.body) or {
		problem := as_failure(err)
		return TokenPoll{ state: .failed, error_kind: .transient, error_value: if exchange.refresh {
			problem.clone()
		} else {
			contextual('Failed to parse token response', &problem)
		} }
	}
	return TokenPoll{ state: .ready, tokens: [tokens] }
}

@[markused]
pub fn (mut exchange TokenExchange) drop() {
	if exchange.released { return }
	exchange.released = true
	release_resources(mut exchange.operations)
	unsafe {
		exchange.operations.free()
		exchange.errors.free()
	}
}

pub struct OAuthFlow implements Drop {
mut:
	clients   []arc.Arc[Resource]
	bindings  []CallbackBinding
	pkce      []PkceAuthorizeRequest
	exchanges []TokenExchange
	errors    []Failure
	phase     int
	released  bool
}

pub fn do_oauth_flow(client arc.Arc[Resource]) OAuthFlow { return OAuthFlow{ clients: [client] } }

fn token_email(tokens &TokenResponse) Text {
	if tokens.id_token.present {
		if claim := extract_email_claim(&tokens.id_token.value) { return some_text(claim) }
	}
	return tokens.email.clone()
}

pub fn (mut flow OAuthFlow) poll(mut host Host) Poll[Credentials] {
	if flow.phase == 3 { return Poll[Credentials]{} }
	if flow.phase == 0 {
		binding := host.start_callback_server(CallbackConfig{ host: '127.0.0.1', preferred_port: 56121, path: '/callback' }) or {
			flow.phase = 3
			cause := as_failure(err)
			return failed[Credentials](contextual('Failed to start OAuth callback server', &cause))
		}
		pkce := new_pkce_authorize_request(binding.redirect_uri.clone(), mut host) or {
			flow.phase = 3
			return failed[Credentials](as_failure(err))
		}
		host.open_url(&pkce.authorize_url)
		flow.bindings << binding
		flow.pkce << pkce
		flow.phase = 1
	}
	if flow.phase == 1 {
		mut callback := host.poll_callback(&flow.bindings[0].receiver)
		if callback.state == .pending { return Poll[Credentials]{} }
		if callback.state == .cancelled {
			flow.phase = 3
			return failed[Credentials](failure('OAuth callback was cancelled'))
		}
		if callback.state == .failed {
			flow.phase = 3
			return failed[Credentials](contextual('OAuth callback failed', &callback.error_value))
		}
		value := callback.values.pop()
		if value.state != flow.pkce[0].state {
			flow.phase = 3
			return failed[Credentials](failure('OAuth state mismatch'))
		}
		flow.exchanges << exchange_code(&flow.clients[0], &value.code, &flow.pkce[0].verifier, &flow.pkce[0].redirect_uri, mut host)
		flow.phase = 2
	}
	mut result := flow.exchanges[0].poll(mut host)
	if result.state == .pending { return Poll[Credentials]{} }
	flow.phase = 3
	if result.state == .failed {
		return failed[Credentials](contextual('Token exchange failed', &result.error_value))
	}
	tokens := result.tokens.pop()
	if !tokens.refresh_token.present || tokens.refresh_token.value.len == 0 {
		return failed[Credentials](failure('Token response did not include a refresh_token'))
	}
	return ready(Credentials{ access_token: tokens.access_token.clone(), refresh_token: tokens.refresh_token.value.clone(), expires_at_ms: now_ms(mut host) + tokens.expires_in * 1000, email: token_email(&tokens) })
}

@[markused]
pub fn (mut flow OAuthFlow) drop() {
	if flow.released { return }
	flow.released = true
	release_resources(mut flow.clients)
	for flow.bindings.len > 0 { drop_owned(flow.bindings.pop()) }
	for flow.pkce.len > 0 { drop_owned(flow.pkce.pop()) }
	for flow.exchanges.len > 0 {
		mut value := flow.exchanges.pop()
		value.drop()
	}
	unsafe {
		flow.clients.free()
		flow.bindings.free()
		flow.pkce.free()
		flow.exchanges.free()
		flow.errors.free()
	}
}
