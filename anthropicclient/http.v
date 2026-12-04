// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicclient

import sync.arc

pub struct Header implements IClone {
pub:
	name  string
	value string
}

pub struct Headers implements IClone, Drop {
pub mut:
	entries []Header
}

@[markused]
pub fn (mut headers Headers) drop() { headers.entries = []Header{} }

pub fn get_header['a](key &string, headers &'a Headers) !&'a string {
	for index in 0 .. headers.entries.len {
		if headers.entries[index].name.to_lower() != key.to_lower() { continue }
		for byte in headers.entries[index].value.bytes() {
			if byte != 9 && (byte < 32 || byte >= 127) {
				return error('header value is not visible ASCII')
			}
		}
		return &headers.entries[index].value
	}
	return error('missing header `${*key}`')
}

pub struct Timestamp {
pub:
	unix_seconds i64
	nanoseconds  u32
}

pub struct RateLimit {
pub:
	limit     u64
	remaining u64
	reset     Timestamp
}

pub struct RateLimitInfo {
pub:
	retry_after   ?u64
	requests      ?RateLimit
	tokens        ?RateLimit
	input_tokens  ?RateLimit
	output_tokens ?RateLimit
}

pub fn rate_limit_from_headers(resource &string, headers &Headers, parse_datetime fn (&string) !Timestamp) !RateLimit {
	limit_key := 'anthropic-ratelimit-${*resource}-limit'
	remaining_key := 'anthropic-ratelimit-${*resource}-remaining'
	reset_key := 'anthropic-ratelimit-${*resource}-reset'
	limit := rust_unsigned(get_header(&limit_key, headers)!)!
	remaining := rust_unsigned(get_header(&remaining_key, headers)!)!
	reset := parse_datetime(get_header(&reset_key, headers)!)!
	return RateLimit{ limit: limit, remaining: remaining, reset: reset }
}

pub fn rate_limit_info_from_headers(headers &Headers, parse_datetime fn (&string) !Timestamp) RateLimitInfo {
	mut present := false
	for header in headers.entries {
		name := header.name.to_lower()
		if name == 'retry-after' || name.starts_with('anthropic-ratelimit-') {
			present = true
			break
		}
	}
	if !present { return RateLimitInfo{} }
	requests_key := 'requests'
	tokens_key := 'tokens'
	input_key := 'input-tokens'
	output_key := 'output-tokens'
	return RateLimitInfo{ retry_after: parse_retry_after(headers), requests: optional_rate_limit(&requests_key, headers, parse_datetime), tokens: optional_rate_limit(&tokens_key, headers, parse_datetime), input_tokens: optional_rate_limit(&input_key, headers, parse_datetime), output_tokens: optional_rate_limit(&output_key, headers, parse_datetime) }
}

fn optional_rate_limit(resource &string, headers &Headers, parser fn (&string) !Timestamp) ?RateLimit {
	return rate_limit_from_headers(resource, headers, parser) or { return none }
}

pub fn parse_retry_after(headers &Headers) ?u64 {
	key := 'retry-after'
	value := get_header(&key, headers) or { return none }
	return rust_unsigned(value) or { return none }
}

pub struct HttpRequest implements Owned, IClone {
pub:
	method string
	uri    string
	// Populated by the external HTTP builder's URI parser.
	host    ?string
	headers Headers
	body    string
}

pub struct TransportResource implements Drop {
pub:
	state   string
	handle  uint
	release fn (&TransportResource) = no_transport_release
}

fn no_transport_release(_ &TransportResource) {}

@[markused]
pub fn (mut resource TransportResource) drop() {
	resource.release(&resource)
	unsafe { resource.state.free() }
}

pub struct BodyResource implements Drop {
pub:
	state   string
	handle  uint
	read    fn (&BodyResource) !string        = missing_body_read
	poll    fn (&BodyResource, int) !LinePoll = missing_body_poll
	release fn (&BodyResource)                = no_body_release
}

fn no_body_release(_ &BodyResource) {}

@[markused]
pub fn (mut resource BodyResource) drop() {
	resource.release(&resource)
	unsafe { resource.state.free() }
}

pub struct BodyLine implements IClone {
pub:
	text    string
	failure ?string
}

pub struct LinePoll implements IClone {
pub:
	done bool
	line string
}

pub enum BodyKind {
	text
	lines
	native
}

pub struct ResponseBody implements Owned, IClone, Drop {
pub mut:
	kind         BodyKind
	text         string
	lines        []BodyLine
	read_failure ?string
	resources    []arc.Arc[BodyResource]
mut:
	index int
}

pub fn (body &ResponseBody) clone() ResponseBody {
	mut resources := []arc.Arc[BodyResource]{}
	for index in 0 .. body.resources.len { resources << body.resources[index].clone() }
	return ResponseBody{ kind: body.kind, text: body.text.clone(), lines: body.lines.clone(), read_failure: owned_option(body.read_failure), resources: resources, index: body.index }
}

pub fn native_body(resource BodyResource) ResponseBody {
	return ResponseBody{ kind: .native, resources: [arc.new(resource)] }
}

fn (mut body ResponseBody) read_to_string() !string {
	if failure := owned_option(body.read_failure) { return error(failure) }
	if body.kind == .native {
		if body.resources.len == 0 {
			return error('anthropicclient: native response body is not connected')
		}
		owner := body.resources[0].get()
		return owner.read(owner)!
	}
	if body.kind == .lines {
		mut lines := []string{}
		for line in body.lines {
			if failure := line.failure { return error(failure) }
			lines << line.text.clone()
		}
		return lines.join('\n')
	}
	return body.text.clone()
}

fn (mut body ResponseBody) next_line() !LinePoll {
	if body.kind == .native {
		if body.resources.len == 0 {
			return error('anthropicclient: native response stream is not connected')
		}
		owner := body.resources[0].get()
		index := body.index
		body.index++
		return owner.poll(owner, index)!
	}
	if body.kind == .lines {
		if body.index >= body.lines.len { return LinePoll{ done: true } }
		index := body.index
		body.index++
		line := &body.lines[index]
		if failure := line.failure { return error(failure) }
		return LinePoll{ line: line.text.clone() }
	}
	if body.index >= body.text.len { return LinePoll{ done: true } }
	start := body.index
	mut end := start
	for end < body.text.len && body.text[end] != `\n` { end++ }
	body.index = if end < body.text.len { end + 1 } else { end }
	if end < body.text.len && end > start && body.text[end - 1] == `\r` { end-- }
	return LinePoll{ line: body.text[start..end].clone() }
}

pub struct HttpResponse implements Owned, Drop {
pub mut:
	status  int
	headers Headers
	body    ResponseBody
}

pub struct HttpApi {
pub:
	build fn (HttpRequest) !HttpRequest                      = missing_build
	send  fn (&TransportResource, HttpRequest) !HttpResponse = missing_send
}

pub struct Codec {
pub:
	serialize_request fn (&Request, bool) !string      = missing_serialize_request
	serialize_count   fn (&CountTokensRequest) !string = missing_serialize_count
	parse_response    fn (&string) !Response           = missing_parse_response
	parse_models      fn (&string) !ListModelsResponse = missing_parse_models
	parse_event       fn (&string) !Event              = missing_parse_event
	parse_count       fn (&string) !u64                = missing_parse_count
	parse_datetime    fn (&string) !Timestamp          = missing_parse_datetime
}

pub struct HttpClient implements IClone {
pub:
	resource arc.Arc[TransportResource]
	api      HttpApi
	codec    Codec
}

pub fn http_client(resource TransportResource, api HttpApi, codec Codec) HttpClient {
	return HttpClient{ resource: arc.new(resource), api: api, codec: codec }
}

pub enum PayloadKind {
	request
	count_tokens
	streaming
}

pub struct RequestPayload implements Owned {
pub:
	kind    PayloadKind
	request Request
	count   CountTokensRequest
}

pub fn send_request(client &HttpClient, api_url &string, api_key &string, payload RequestPayload, beta_headers ?string, extra_headers &Headers) !(HttpResponse, RateLimitInfo) {
	route := '/v1/messages'
	return send_request_to_route(client, api_url, &route, api_key, payload, beta_headers, extra_headers)!
}

pub fn send_request_to_route(client &HttpClient, api_url &string, route &string, api_key &string, payload RequestPayload, beta_headers ?string, extra_headers &Headers) !(HttpResponse, RateLimitInfo) {
	mut headers := [Header{ name: 'Anthropic-Version', value: '2023-06-01' },
		Header{ name: 'X-Api-Key', value: trim_unicode(api_key) },
		Header{ name: 'Content-Type', value: 'application/json' }]
	if value := beta_headers { headers << Header{ name: 'Anthropic-Beta', value: value.clone() } }
	serialized := if payload.kind == .count_tokens {
		client.codec.serialize_count(&payload.count) or { return AnthropicError{ kind: .serialize_request, message: err.msg() } }
	} else {
		client.codec.serialize_request(&payload.request, payload.kind == .streaming) or { return AnthropicError{ kind: .serialize_request, message: err.msg() } }
	}
	for header in extra_headers.entries { headers << header.clone() }
	request := client.api.build(HttpRequest{ method: 'POST', uri: '${*api_url}${*route}', headers: Headers{ entries: headers }, body: serialized }) or { return AnthropicError{ kind: .build_request_body, message: err.msg() } }
	host := request_host(&request, api_url)
	response := client.api.send(client.resource.get(), request) or { return AnthropicError{ kind: .http_send, host: host, message: err.msg() } }
	limits := rate_limit_info_from_headers(&response.headers, client.codec.parse_datetime)
	return response, limits
}

fn request_host(request &HttpRequest, fallback &string) string {
	if host := request.host { return host.clone() }
	return fallback.clone()
}

pub fn list_models(client &HttpClient, api_url &string, api_key &string, extra_headers &Headers) ![]Model {
	mut headers := [Header{ name: 'Anthropic-Version', value: '2023-06-01' },
		Header{ name: 'X-Api-Key', value: trim_unicode(api_key) },
		Header{ name: 'Accept', value: 'application/json' }]
	for header in extra_headers.entries { headers << header.clone() }
	request := client.api.build(HttpRequest{ method: 'GET', uri: '${*api_url}/v1/models?limit=1000', headers: Headers{ entries: headers } }) or { return AnthropicError{ kind: .build_request_body, message: err.msg() } }
	host := request_host(&request, api_url)
	mut response := client.api.send(client.resource.get(), request) or { return AnthropicError{ kind: .http_send, host: host, message: err.msg() } }
	if !is_success(response.status) {
		limits := rate_limit_info_from_headers(&response.headers, client.codec.parse_datetime)
		return handle_error_response(response, limits, &client.codec)
	}
	defer { response.drop() }
	body := response.body.read_to_string() or { return AnthropicError{ kind: .read_response, message: err.msg() } }
	parsed := client.codec.parse_models(&body) or { return AnthropicError{ kind: .deserialize_response, message: err.msg() } }
	mut models := []Model{}
	for item in parsed.data {
		if entry := item.clone().into_listed() { models << model_from_listed(entry) }
	}
	return models
}

pub fn non_streaming_completion(client &HttpClient, api_url &string, api_key &string, request Request, beta_headers ?string, extra_headers &Headers) !Response {
	mut response, limits := send_request(client, api_url, api_key, RequestPayload{ request: request }, beta_headers, extra_headers)!
	if !is_success(response.status) {
		return handle_error_response(response, limits, &client.codec)
	}
	defer { response.drop() }
	mut body_source := response.body.clone()
	body := body_source.read_to_string() or { return AnthropicError{ kind: .read_response, message: err.msg() } }
	return client.codec.parse_response(&body) or { return AnthropicError{ kind: .deserialize_response, message: err.msg() } }
}

pub fn count_input_tokens(client &HttpClient, api_url &string, api_key &string, request CountTokensRequest, beta_headers ?string, extra_headers &Headers) !u64 {
	route := '/v1/messages/count_tokens'
	mut response, limits := send_request_to_route(client, api_url, &route, api_key, RequestPayload{ kind: .count_tokens, count: request }, beta_headers, extra_headers)!
	if !is_success(response.status) {
		return handle_error_response(response, limits, &client.codec)
	}
	defer { response.drop() }
	mut body_source := response.body.clone()
	body := body_source.read_to_string() or { return AnthropicError{ kind: .read_response, message: err.msg() } }
	return client.codec.parse_count(&body) or { return AnthropicError{ kind: .deserialize_response, message: err.msg() } }
}

pub fn handle_error_response(response HttpResponse, limits RateLimitInfo, codec &Codec) AnthropicError {
	mut owned := response
	defer { owned.drop() }
	if owned.status == 529 {
		return AnthropicError{ kind: .server_overloaded, status: owned.status, retry_after: limits.retry_after, message: 'server overloaded' }
	}
	if retry := limits.retry_after {
		return AnthropicError{ kind: .rate_limit, status: owned.status, retry_after: retry, message: 'rate limit exceeded' }
	}
	mut body_source := owned.body.clone()
	body := body_source.read_to_string() or { return AnthropicError{ kind: .read_response, message: err.msg() } }
	if event := codec.parse_event(&body) {
		if event.kind == .error {
			return AnthropicError{ kind: .api_error, status: owned.status, api_error: event.error.clone(), message: event.error.message.clone() }
		}
	}
	return AnthropicError{ kind: .http_response_error, status: owned.status, message: body }
}

fn is_success(status int) bool { return status >= 200 && status < 300 }

pub struct EventItem implements IClone {
pub:
	event  Event
	failed bool
	error  AnthropicError
}

pub struct EventStream implements Owned, Drop {
mut:
	body ResponseBody
pub:
	codec Codec
}

pub struct StreamWithRateLimit implements Owned, Drop {
pub mut:
	stream      EventStream
	rate_limits ?RateLimitInfo
}

pub fn (mut stream EventStream) next() ?EventItem {
	for {
		line := stream.body.next_line() or { return EventItem{ failed: true, error: AnthropicError{ kind: .read_response, message: err.msg() } } }
		if line.done { return none }
		start := if line.line.starts_with('data: ') {
			6
		} else if line.line.starts_with('data:') {
			5
		} else {
			continue
		}
		data := &line.line[start..]
		if trim_unicode(data) == '[DONE]' { continue }
		event := stream.codec.parse_event(data) or { return EventItem{ failed: true, error: AnthropicError{ kind: .deserialize_response, message: err.msg() } } }
		return EventItem{ event: event }
	}
	return none
}

pub fn stream_completion_with_rate_limit_info(client &HttpClient, api_url &string, api_key &string, request Request, beta_headers ?string, extra_headers &Headers) !StreamWithRateLimit {
	mut response, limits := send_request(client, api_url, api_key, RequestPayload{ kind: .streaming, request: request }, beta_headers, extra_headers)!
	if !is_success(response.status) {
		return handle_error_response(response, limits, &client.codec)
	}
	defer { response.drop() }
	return StreamWithRateLimit{ stream: EventStream{ body: response.body.clone(), codec: client.codec }, rate_limits: limits }
}

pub fn stream_completion(client &HttpClient, api_url &string, api_key &string, request Request, beta_headers ?string, extra_headers &Headers) !EventStream {
	mut result := stream_completion_with_rate_limit_info(client, api_url, api_key, request, beta_headers, extra_headers)!
	defer { result.drop() }
	return EventStream{ body: result.stream.body.clone(), codec: result.stream.codec }
}

fn missing_build(_ HttpRequest) !HttpRequest {
	return error('anthropicclient: HTTP request builder is not connected')
}

fn missing_send(_ &TransportResource, _ HttpRequest) !HttpResponse {
	return error('anthropicclient: HTTP transport is not connected')
}

fn missing_serialize_request(_ &Request, _ bool) !string {
	return error('anthropicclient: serde request encoder is not connected')
}

fn missing_serialize_count(_ &CountTokensRequest) !string {
	return error('anthropicclient: serde count-token encoder is not connected')
}

fn missing_parse_response(_ &string) !Response {
	return error('anthropicclient: serde response decoder is not connected')
}

fn missing_parse_models(_ &string) !ListModelsResponse {
	return error('anthropicclient: serde model-list decoder is not connected')
}

fn missing_parse_event(_ &string) !Event {
	return error('anthropicclient: serde event decoder is not connected')
}

fn missing_parse_count(_ &string) !u64 {
	return error('anthropicclient: serde count-token decoder is not connected')
}

fn missing_parse_datetime(_ &string) !Timestamp {
	return error('anthropicclient: chrono RFC3339 decoder is not connected')
}

fn missing_body_read(_ &BodyResource) !string {
	return error('anthropicclient: native body reader is not connected')
}

fn missing_body_poll(_ &BodyResource, _ int) !LinePoll {
	return error('anthropicclient: native line reader is not connected')
}

// Explicit owner cleanup is also used by adapters returning cloned body
// projections; each retained Arc is released once when its owner closes.
@[markused]
pub fn (mut body ResponseBody) drop() {
	// Explicit calls also register this generic Arc destructor when this is
	// the only array of the resource type in an independently linked client.
	for index in 0 .. body.resources.len { body.resources[index].drop() }
	body.resources = []arc.Arc[BodyResource]{}
	body.text = ''
	body.lines = []BodyLine{}
	body.read_failure = none
}

@[markused]
pub fn (mut response HttpResponse) drop() {
	response.body.drop()
	response.headers.drop()
}

@[markused]
pub fn (mut stream EventStream) drop() { stream.body.drop() }

@[markused]
pub fn (mut result StreamWithRateLimit) drop() { result.stream.drop() }
