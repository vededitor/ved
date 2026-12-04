// SPDX-License-Identifier: GPL-3.0-or-later
module openaisubscribed

import crypto.rand
import crypto.sha256
import encoding.base64
import time

pub struct CatalogJob implements Owned {
pub mut:
	operation Operation
}

pub struct CatalogPoll implements IClone {
pub:
	pending bool
	failed  bool
	error   string
	models  []ChatGptModel
}

pub fn list_models(client &Client, credentials &CodexCredentials, client_version &string) !CatalogJob {
	mut headers := [Header{ name: 'Accept', value: 'application/json' },
		Header{ name: 'Authorization', value: 'Bearer ${credentials.access_token}' }]
	headers << codex_extra_headers(credentials, none)
	query := form_pairs([Header{ name: 'client_version', value: client_version.clone() }])
	request := client.build(HttpRequest{ method: 'GET', uri: '${codex_base_url}/models?${query}', headers: headers }) or { return error('failed to build ChatGPT models request: ${err.msg()}') }
	operation := client.begin(client.resource.get(), OperationRequest{ kind: .http, http: request }) or { return error('failed to request ChatGPT models: ${err.msg()}') }
	return CatalogJob{ operation: operation }
}

pub fn (mut job CatalogJob) poll(codec &Codec) CatalogPoll {
	result := job.operation.poll()
	input := &result
	if input.status == .pending { return CatalogPoll{ pending: true } }
	if failure := copy_option(input.failure) {
		return CatalogPoll{ failed: true, error: 'failed to request ChatGPT models: ${failure}' }
	}
	if failure := copy_option(input.http.read_error) {
		return CatalogPoll{ failed: true, error: 'failed to read ChatGPT models response: ${failure}' }
	}
	if !http_success(input.http.status) {
		return CatalogPoll{ failed: true, error: 'ChatGPT models request failed (HTTP ${http_status(input.http.status)}): ${input.http.body}' }
	}
	rows := codec.parse_models(&input.http.body) or { return CatalogPoll{ failed: true, error: 'failed to parse ChatGPT models response: ${err.msg()}' } }
	mut sorted := []CatalogModel{}
	// Stable insertion preserves equal-priority source order, like sort_by_key.
	for row in rows {
		if row.visibility != .list { continue }
		mut index := 0
		for index < sorted.len && sorted[index].priority <= row.priority { index++ }
		sorted.insert(index, row.clone())
	}
	if sorted.len == 0 {
		return CatalogPoll{ failed: true, error: 'ChatGPT models response did not contain any picker-visible models' }
	}
	mut models := []ChatGptModel{}
	for row in sorted { models << model_from_catalog(row.clone()) }
	return CatalogPoll{ models: models }
}

pub struct TokenJob implements Owned {
pub:
	refresh bool
pub mut:
	operation Operation
}

pub struct TokenPoll implements IClone {
pub:
	pending bool
	failed  bool
	fatal   bool
	error   string
	tokens  TokenResponse
}

pub fn exchange_code(client &Client, code &string, verifier &string, redirect_uri &string) !TokenJob {
	body := form_pairs([Header{ name: 'grant_type', value: 'authorization_code' },
		Header{ name: 'client_id', value: client_id }, Header{ name: 'code', value: code.clone() },
		Header{ name: 'redirect_uri', value: redirect_uri.clone() },
		Header{ name: 'code_verifier', value: verifier.clone() }])
	request := client.build(HttpRequest{ method: 'POST', uri: openai_token_url, headers: [Header{ name: 'Content-Type', value: 'application/x-www-form-urlencoded' }], body: body })!
	operation := client.begin(client.resource.get(), OperationRequest{ kind: .http, http: request })!
	return TokenJob{ operation: operation }
}

pub fn refresh_token(client &Client, token &string) !TokenJob {
	body := form_pairs([Header{ name: 'grant_type', value: 'refresh_token' },
		Header{ name: 'client_id', value: client_id },
		Header{ name: 'refresh_token', value: token.clone() }])
	request := client.build(HttpRequest{ method: 'POST', uri: openai_token_url, headers: [Header{ name: 'Content-Type', value: 'application/x-www-form-urlencoded' }], body: body }) or { return RefreshError{ kind: .transient, message: err.msg() } }
	operation := client.begin(client.resource.get(), OperationRequest{ kind: .http, http: request }) or { return RefreshError{ kind: .transient, message: err.msg() } }
	return TokenJob{ refresh: true, operation: operation }
}

pub fn (mut job TokenJob) poll(codec &Codec) TokenPoll {
	result := job.operation.poll()
	input := &result
	if input.status == .pending { return TokenPoll{ pending: true } }
	if failure := copy_option(input.failure) {
		return TokenPoll{ failed: true, error: failure.clone() }
	}
	if failure := copy_option(input.http.read_error) {
		return TokenPoll{ failed: true, error: failure.clone() }
	}
	if !http_success(input.http.status) {
		label := if job.refresh { 'refresh' } else { 'exchange' }
		return TokenPoll{
			failed: true
			fatal:  job.refresh && input.http.status in [
				400,
				401,
				403,
			]
			error:  'Token ${label} failed (HTTP ${http_status(input.http.status)}): ${input.http.body}'
		}
	}
	tokens := codec.parse_token(&input.http.body) or {
		return TokenPoll{
			failed: true
			error:  if job.refresh {
				err.msg()
			} else {
				'Failed to parse token response: ${err.msg()}'
			}
		}
	}
	return TokenPoll{ tokens: tokens }
}

fn http_success(status int) bool { return status >= 200 && status < 300 }

// HTTP's display formatting is supplied here for standard registered status
// codes; unregistered values have http::StatusCode's unknown reason phrase.
fn http_status(status int) string {
	phrase := match status {
		100 { 'Continue' }
		101 { 'Switching Protocols' }
		102 { 'Processing' }
		103 { 'Early Hints' }
		200 { 'OK' }
		201 { 'Created' }
		202 { 'Accepted' }
		203 { 'Non Authoritative Information' }
		204 { 'No Content' }
		205 { 'Reset Content' }
		206 { 'Partial Content' }
		207 { 'Multi-Status' }
		208 { 'Already Reported' }
		226 { 'IM Used' }
		300 { 'Multiple Choices' }
		301 { 'Moved Permanently' }
		302 { 'Found' }
		303 { 'See Other' }
		304 { 'Not Modified' }
		305 { 'Use Proxy' }
		307 { 'Temporary Redirect' }
		308 { 'Permanent Redirect' }
		400 { 'Bad Request' }
		401 { 'Unauthorized' }
		402 { 'Payment Required' }
		403 { 'Forbidden' }
		404 { 'Not Found' }
		405 { 'Method Not Allowed' }
		406 { 'Not Acceptable' }
		407 { 'Proxy Authentication Required' }
		408 { 'Request Timeout' }
		409 { 'Conflict' }
		410 { 'Gone' }
		411 { 'Length Required' }
		412 { 'Precondition Failed' }
		413 { 'Payload Too Large' }
		414 { 'URI Too Long' }
		415 { 'Unsupported Media Type' }
		416 { 'Range Not Satisfiable' }
		417 { 'Expectation Failed' }
		418 { "I'm a teapot" }
		421 { 'Misdirected Request' }
		422 { 'Unprocessable Entity' }
		423 { 'Locked' }
		424 { 'Failed Dependency' }
		425 { 'Too Early' }
		426 { 'Upgrade Required' }
		428 { 'Precondition Required' }
		429 { 'Too Many Requests' }
		431 { 'Request Header Fields Too Large' }
		451 { 'Unavailable For Legal Reasons' }
		500 { 'Internal Server Error' }
		501 { 'Not Implemented' }
		502 { 'Bad Gateway' }
		503 { 'Service Unavailable' }
		504 { 'Gateway Timeout' }
		505 { 'HTTP Version Not Supported' }
		506 { 'Variant Also Negotiates' }
		507 { 'Insufficient Storage' }
		508 { 'Loop Detected' }
		510 { 'Not Extended' }
		511 { 'Network Authentication Required' }
		else { '<unknown status code>' }
	}
	return '${status} ${phrase}'
}

pub fn form_pairs(pairs []Header) string {
	mut encoded := []string{}
	for pair in pairs { encoded << '${form_component(&pair.name)}=${form_component(&pair.value)}' }
	return encoded.join('&')
}

fn form_component(value &string) string {
	mut out := []u8{}
	hex := '0123456789ABCDEF'
	for ch in value.bytes() {
		if (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`) || (ch >= `0` && ch <= `9`) || ch in [
			`*`,
			`-`,
			`.`,
			`_`,
		] {
			out << ch
		} else if ch == ` ` {
			out << `+`
		} else {
			out << `%`
			out << hex[int(ch >> 4)]
			out << hex[int(ch & 15)]
		}
	}
	return out.bytestr()
}

fn secure_random(count int) ![]u8 { return rand.bytes(count)! }

fn system_clock_ms() i64 { return time.now().unix_milli() }

pub fn now_ms(host &Host) u64 {
	value := host.clock_ms()
	if value < 0 {
		message := 'System clock is before UNIX epoch: ${value} milliseconds'
		host.log(&message)
		return 0
	}
	return u64(value)
}

fn encode_url_unpadded(bytes []u8) string {
	return base64.url_encode(bytes).trim_right('=').clone()
}

fn decode_url_unpadded(input &string) ![]u8 {
	if input.len % 4 == 1 { return error('invalid base64url length') }
	mut values := []u8{}
	for ch in input.bytes() {
		value := if ch >= `A` && ch <= `Z` {
			int(ch - `A`)
		} else if ch >= `a` && ch <= `z` {
			int(ch - `a`) + 26
		} else if ch >= `0` && ch <= `9` {
			int(ch - `0`) + 52
		} else if ch == `-` {
			62
		} else if ch == `_` {
			63
		} else {
			-1
		}
		if value < 0 { return error('invalid base64url character') }
		values << u8(value)
	}
	if values.len % 4 == 2 && values.last() & 15 != 0 {
		return error('invalid base64url trailing bits')
	}
	if values.len % 4 == 3 && values.last() & 3 != 0 {
		return error('invalid base64url trailing bits')
	}
	mut result := []u8{}
	mut accumulator := u32(0)
	mut bits := 0
	for value in values {
		accumulator = (accumulator << 6) | value
		bits += 6
		if bits >= 8 {
			bits -= 8
			result << u8(accumulator >> bits)
		}
	}
	return result
}

fn member(document &JsonDocument, node int, key &string) ?int {
	if node < 0 || node >= document.nodes.len || document.nodes[node].kind != .object {
		return none
	}
	// serde_json maps use the last occurrence of a duplicate object key.
	for entry in document.nodes[node].members.reverse() {
		if entry.name == *key { return entry.node }
	}
	return none
}

fn json_string(document &JsonDocument, node ?int) ?string {
	if index := node {
		if index >= 0 && index < document.nodes.len && document.nodes[index].kind == .string_value {
			return document.nodes[index].text.clone()
		}
	}
	return none
}

pub fn extract_jwt_claims(jwt &string, codec &Codec) JwtClaims {
	parts := jwt.split('.')
	if parts.len < 2 { return JwtClaims{} }
	payload := decode_url_unpadded(&parts[1]) or { return JwtClaims{} }
	document := codec.parse_json(&payload) or { return JwtClaims{} }
	account_key := 'chatgpt_account_id'
	mut account := json_string(&document, member(&document, document.root, &account_key))
	if account == none {
		nested_key := 'https://api.openai.com/auth'
		if nested := member(&document, document.root, &nested_key) {
			account = json_string(&document, member(&document, nested, &account_key))
		}
	}
	if account == none {
		organizations_key := 'organizations'
		if organizations := member(&document, document.root, &organizations_key) {
			if organizations >= 0 && organizations < document.nodes.len && document.nodes[organizations].kind == .array && document.nodes[organizations].children.len > 0 {
				id_key := 'id'
				account = json_string(&document, member(&document, document.nodes[organizations].children[0], &id_key))
			}
		}
	}
	email_key := 'email'
	return JwtClaims{ account_id: account, email: json_string(&document, member(&document, document.root, &email_key)) }
}

fn credentials_from_tokens(tokens &TokenResponse, host &Host) CodexCredentials {
	jwt := copy_option(tokens.id_token) or { tokens.access_token.clone() }
	claims := extract_jwt_claims(&jwt, &host.codec)
	claim := &claims
	mut email := copy_option(claim.email)
	if email == none { email = copy_option(tokens.email) }
	return CodexCredentials{ access_token: tokens.access_token.clone(), refresh_token: tokens.refresh_token.clone(), expires_at_ms: now_ms(host) + tokens.expires_in * 1000, account_id: copy_option(claim.account_id), email_values: optional_text(email) }
}

pub enum OAuthPhase {
	callback
	exchange
	finished
}

pub struct OAuthJob implements Owned {
pub:
	client       Client
	verifier     string
	csrf_state   string
	redirect_uri string
pub mut:
	phase    OAuthPhase
	listener []Operation
	exchange []TokenJob
}

pub struct CredentialsPoll implements IClone {
pub:
	pending     bool
	failed      bool
	error       string
	credentials []CodexCredentials
}

pub fn do_oauth_flow(client Client, host &Host) !OAuthJob {
	listener := host.callback_server(CallbackConfig{ host: codex_callback_host, preferred_port: codex_callback_port, fallback_port: codex_callback_fallback_port, path: codex_callback_path }) or { return error('Failed to start OAuth callback server: ${err.msg()}') }
	verifier := encode_url_unpadded(host.random_bytes(32)!)
	challenge := encode_url_unpadded(sha256.sum256(verifier.bytes()))
	csrf := host.random_bytes(16)!.hex()
	query := form_pairs([Header{ name: 'client_id', value: client_id },
		Header{ name: 'redirect_uri', value: listener.redirect_uri.clone() },
		Header{ name: 'scope', value: 'openid profile email offline_access' },
		Header{ name: 'response_type', value: 'code' },
		Header{ name: 'code_challenge', value: challenge },
		Header{ name: 'code_challenge_method', value: 'S256' },
		Header{ name: 'id_token_add_organizations', value: 'true' },
		Header{ name: 'state', value: csrf.clone() },
		Header{ name: 'codex_cli_simplified_flow', value: 'true' },
		Header{ name: 'originator', value: 'zed' }])
	url := '${openai_authorize_url}?${query}'
	host.open_url(&url)!
	return OAuthJob{ client: client, verifier: verifier, csrf_state: csrf, redirect_uri: listener.redirect_uri.clone(), listener: [Operation{ resource: listener.operation.resource.clone(), poll_index: listener.operation.poll_index }] }
}

pub fn (mut job OAuthJob) poll(host &Host) CredentialsPoll {
	if job.phase == .finished {
		return CredentialsPoll{ failed: true, error: 'OAuth flow was already consumed' }
	}
	if job.phase == .callback {
		result := job.listener[0].poll()
		input := &result
		if input.status == .pending { return CredentialsPoll{ pending: true } }
		if input.cancelled {
			job.phase = .finished
			return CredentialsPoll{ failed: true, error: 'OAuth callback was cancelled' }
		}
		if failure := copy_option(input.failure) {
			job.phase = .finished
			return CredentialsPoll{ failed: true, error: 'OAuth callback failed: ${failure}' }
		}
		if input.callback.state != job.csrf_state {
			job.phase = .finished
			return CredentialsPoll{ failed: true, error: 'OAuth state mismatch' }
		}
		exchange := exchange_code(&job.client, &input.callback.code, &job.verifier, &job.redirect_uri) or {
			job.phase = .finished
			return CredentialsPoll{ failed: true, error: 'Token exchange failed: ${err.msg()}' }
		}
		job.exchange = [exchange]
		job.listener = []Operation{}
		job.phase = .exchange
	}
	result := job.exchange[0].poll(&host.codec)
	input := &result
	if input.pending { return CredentialsPoll{ pending: true } }
	job.phase = .finished
	if input.failed {
		return CredentialsPoll{ failed: true, error: 'Token exchange failed: ${input.error}' }
	}
	return CredentialsPoll{ credentials: [credentials_from_tokens(&input.tokens, host)] }
}

fn optional_text(value ?string) []string {
	if text := value { return [text.clone()] }
	return []string{}
}

fn monotonic_clock_ms() u64 { return time.sys_mono_now() / 1000000 }
