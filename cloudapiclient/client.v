// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/cloud_api_client/src/cloud_api_client.rs.
module cloudapiclient

import encoding.utf8
import json2
import net.urllib
import sync
import sync.arc

pub const system_id_header = 'x-zed-system-id'
pub enum ErrorKind { unauthorized not_signed_in connection_failed server_error invalid_response request_build_failed }

pub struct ClientApiError implements IError {
pub:
	kind ErrorKind
	host string
	status u16
	status_text string
	body string
	cause string
}
pub fn (err &ClientApiError) msg() string {
	return match err.kind {
		.unauthorized { 'Unauthorized' }
		.not_signed_in { 'not signed in' }
		.connection_failed { 'connection to ${err.host} failed' }
		.server_error { '${err.host} returned ${status_display(err.status, &err.status_text)}' }
		.invalid_response { 'invalid response' }
		.request_build_failed { 'failed to build request' }
	}
}
pub fn (err &ClientApiError) code() int { return int(err.status) }
pub fn (err &'a ClientApiError) source['a]() ?&'a string {
	if err.kind in [.connection_failed, .invalid_response, .request_build_failed] { return &err.cause }
	return none
}

pub struct Header implements IClone { pub: name string value string }
pub struct RequestBuilder {
pub:
	method string = 'GET'
	url string
	build_error ?string
pub mut:
	headers []Header
}
pub struct Request {
pub:
	method string
	url string
	headers []Header
	body string
}
pub struct Response {
pub:
	status u16
	status_text string
	body []u8
	read_error ?string
mut:
	consumed bool
}

// Arc retains both the native transport and the URL-building service. Native
// callbacks borrow this owner; the request and response bodies are transferred.
pub struct HttpClientWithUrl implements Drop {
pub:
	id u64
	cloud_url string = 'https://cloud.zed.dev'
	build_url fn (&HttpClientWithUrl, &string) !string = default_build_url
	send fn (&HttpClientWithUrl, Request) !Response = missing_send
	release fn (u64) = noop_release
}
fn noop_release(_ u64) {}
fn (mut client HttpClientWithUrl) drop() {
	client.release(client.id)
	unsafe { client.cloud_url.free() }
}
fn default_build_url(client &HttpClientWithUrl, path &string) !string {
	base := urllib.parse(client.cloud_url.clone())!
	if base.scheme.len == 0 || base.host.len == 0 { return error('invalid cloud base URL') }
	resolved := base.parse(path.clone())!
	return resolved.str()
}
fn missing_send(_ &HttpClientWithUrl, _ Request) !Response { return error('HTTP transport adapter is not installed') }

struct Credentials implements Drop {
	user_id u32
	access_token string
mut:
	active bool = true
}
fn (mut credentials Credentials) drop() {
	if !credentials.active { return }
	credentials.active = false
	unsafe { credentials.access_token.free() }
}
struct CredentialCell implements Drop {
mut:
	lock sync.RwMutex
	values []Credentials
}
fn clear_values(mut values []Credentials) {
	for values.len > 0 { mut value := values.pop(); value.drop() }
}
fn (mut cell CredentialCell) drop() {
	clear_values(mut cell.values)
	unsafe { cell.values.free() }
	cell.lock.destroy()
}
enum Authentication { credentials session }
pub struct CloudApiClient implements Owned {
	credentials arc.Arc[CredentialCell]
	http_client arc.Arc[HttpClientWithUrl]
	authentication Authentication
}

pub fn new(http_client arc.Arc[HttpClientWithUrl]) CloudApiClient {
	return CloudApiClient{credentials: arc.new(CredentialCell{}), http_client: http_client}
}
pub fn new_with_session_authentication(http_client arc.Arc[HttpClientWithUrl]) CloudApiClient {
	return CloudApiClient{credentials: arc.new(CredentialCell{}), http_client: http_client, authentication: .session}
}
pub fn (client &CloudApiClient) has_credentials() bool {
	mut cell := unsafe { client.credentials.get() }
	cell.lock.rlock()
	defer { cell.lock.runlock() }
	return cell.values.len > 0
}
pub fn (client &CloudApiClient) set_credentials(user_id u32, access_token string) {
	mut cell := unsafe { client.credentials.get() }
	cell.lock.lock()
	defer { cell.lock.unlock() }
	clear_values(mut cell.values)
	cell.values << Credentials{user_id: user_id, access_token: access_token}
}
pub fn (client &CloudApiClient) clear_credentials() {
	mut cell := unsafe { client.credentials.get() }
	cell.lock.lock()
	defer { cell.lock.unlock() }
	clear_values(mut cell.values)
}
pub fn (client &CloudApiClient) cloud_host() string {
	path := '/'
	url := client.http_client.get().build_url(client.http_client.get(), &path) or { return 'cloud.zed.dev' }
	parsed := urllib.parse(url) or { return 'cloud.zed.dev' }
	if parsed.host.len == 0 { return 'cloud.zed.dev' }
	return parsed.hostname()
}

// Typed sibling-schema adapters retain the complete decoded JSON value. Native
// cloud_api_types bindings can replace these without altering request logic.
pub struct GetAuthenticatedUserResponse { pub: value json2.Any }
pub struct CreateLlmTokenResponse { pub: value json2.Any }
pub struct SystemSettings { pub: value json2.Any }
pub struct OrganizationId { pub: value string }
pub struct UpdateSystemSettingsBody { pub: json string serialization_error ?string }
pub struct SubmitAgentThreadFeedbackBody { pub: json string serialization_error ?string }
pub struct SubmitAgentThreadFeedbackCommentsBody { pub: json string serialization_error ?string }
pub struct SubmitEditPredictionFeedbackBody { pub: json string serialization_error ?string }
struct CreateLlmTokenBody { organization_id string }

fn serialized_body(encoded &string, failure ?string) !string {
	if message := failure { return error(message) }
	// An adapter-supplied serialized object must still be valid JSON.
	_ := json2.decode[json2.Any](encoded.clone())!
	return encoded.clone()
}
fn (client &CloudApiClient) request_url(path string) !string {
	return client.http_client.get().build_url(client.http_client.get(), &path)
}
fn build_failure(cause string) ClientApiError { return ClientApiError{kind: .request_build_failed, cause: cause} }

pub fn (client &CloudApiClient) get_authenticated_user(system_id ?string) !GetAuthenticatedUserResponse {
	url := client.request_url('/client/users/me') or { return build_failure(err.msg()) }
	mut builder := RequestBuilder{url: url}
	if value := system_id { builder.headers << Header{name: system_id_header, value: value.clone()} }
	value := client.send_authenticated_json_request[json2.Any](builder, '')!
	return GetAuthenticatedUserResponse{value: value}
}
pub fn (client &CloudApiClient) create_llm_token(system_id ?string, organization_id OrganizationId) !CreateLlmTokenResponse {
	url := client.request_url('/client/llm_tokens') or { return build_failure(err.msg()) }
	mut builder := RequestBuilder{method: 'POST', url: url}
	if value := system_id { builder.headers << Header{name: system_id_header, value: value.clone()} }
	body := json2.encode(CreateLlmTokenBody{organization_id: organization_id.value.clone()})
	value := client.send_authenticated_json_request[json2.Any](builder, body)!
	return CreateLlmTokenResponse{value: value}
}
pub fn (client &CloudApiClient) update_system_settings(system_id string, body UpdateSystemSettingsBody) !SystemSettings {
	url := client.request_url('/client/system_settings') or { return build_failure(err.msg()) }
	builder := RequestBuilder{method: 'PATCH', url: url, headers: [Header{name: system_id_header, value: system_id}]}
	encoded := serialized_body(&body.json, body.serialization_error) or { return build_failure(err.msg()) }
	value := client.send_authenticated_json_request[json2.Any](builder, encoded)!
	return SystemSettings{value: value}
}

pub fn (client &CloudApiClient) send_authenticated_json_request[T](request_builder RequestBuilder, body string) !T {
	mut response := client.send_authenticated_request(request_builder, body)!
	return read_response_json[T](mut response)
}

fn authenticated_request(client &CloudApiClient, request_builder RequestBuilder, body string) !Request {
	if client.authentication == .session {
		return build_request(request_builder, body, none) or { return build_failure(err.msg()) }
	}
	mut cell := unsafe { client.credentials.get() }
	cell.lock.rlock()
	defer { cell.lock.runlock() }
	if cell.values.len == 0 { return ClientApiError{kind: .not_signed_in} }
	return build_request(request_builder, body, &cell.values[0]) or { return build_failure(err.msg()) }
}

pub fn (client &CloudApiClient) send_authenticated_request(request_builder RequestBuilder, body string) !Response {
	request := authenticated_request(client, request_builder, body)!
	host := client.cloud_host()
	mut response := client.http_client.get().send(client.http_client.get(), request) or {
		return ClientApiError{kind: .connection_failed, host: host.clone(), cause: err.msg()}
	}
	if response.status >= 200 && response.status <= 299 { return response }
	if response.status == 401 { return ClientApiError{kind: .unauthorized} }
	body_text := read_response_body(mut response) or { 'failed to read response body: ${err.msg()}' }
	return ClientApiError{kind: .server_error, host: host.clone(), status: response.status, status_text: response.status_text.clone(), body: body_text}
}

pub fn read_response_json[T](mut response Response) !T {
	body := read_response_body(mut response)!
	return json2.decode[T](body) or { return ClientApiError{kind: .invalid_response, cause: err.msg()} }
}
pub fn read_response_body(mut response Response) !string {
	return read_body_native(mut response) or { return ClientApiError{kind: .invalid_response, cause: err.msg()} }
}
fn read_body_native(mut response Response) !string {
	if failure := response.read_error { return error(failure) }
	if response.consumed { return '' }
	text := response.body.bytestr()
	if !utf8.validate_str(text) { return error('stream did not contain valid UTF-8') }
	response.consumed = true
	return text
}

pub fn (client &CloudApiClient) validate_credentials(user_id u32, access_token &string) !bool {
	url := client.request_url('/client/users/me')!
	credentials := Credentials{user_id: user_id, access_token: access_token.clone()}
	request := build_request(RequestBuilder{url: url}, '', &credentials)!
	mut response := client.http_client.get().send(client.http_client.get(), request)!
	if response.status >= 200 && response.status <= 299 { return true }
	// Unlike authenticated send, validation reads the body even for 401.
	body := read_body_native(mut response)!
	if response.status == 401 { return false }
	return error('Failed to get authenticated user.\nStatus: ${response.status}\nBody: ${body}')
}

pub fn (client &CloudApiClient) submit_agent_feedback(body SubmitAgentThreadFeedbackBody) ! {
	url := client.request_url('/client/feedback/agent_thread')!
	encoded := serialized_body(&body.json, body.serialization_error)!
	response := client.send_authenticated_request(RequestBuilder{method: 'POST', url: url}, encoded)!
	assert response.status >= 200 && response.status <= 299
}
pub fn (client &CloudApiClient) submit_agent_feedback_comments(body SubmitAgentThreadFeedbackCommentsBody) ! {
	url := client.request_url('/client/feedback/agent_thread_comments')!
	encoded := serialized_body(&body.json, body.serialization_error)!
	response := client.send_authenticated_request(RequestBuilder{method: 'POST', url: url}, encoded)!
	assert response.status >= 200 && response.status <= 299
}
pub fn (client &CloudApiClient) submit_edit_prediction_feedback(body SubmitEditPredictionFeedbackBody) ! {
	url := client.request_url('/client/feedback/edit_prediction')!
	encoded := serialized_body(&body.json, body.serialization_error)!
	response := client.send_authenticated_request(RequestBuilder{method: 'POST', url: url}, encoded)!
	assert response.status >= 200 && response.status <= 299
}

fn build_request(req RequestBuilder, body string, credentials ?&Credentials) !Request {
	mut headers := req.headers.clone()
	headers << Header{name: 'Content-Type', value: 'application/json'}
	if value := credentials { headers << Header{name: 'Authorization', value: '${value.user_id} ${value.access_token}'} }
	if failure := req.build_error { return error(failure) }
	return Request{method: req.method.clone(), url: req.url.clone(), headers: headers, body: body}
}

fn status_display(status u16, text &string) string { return if text.len > 0 { text.clone() } else { status.str() } }
