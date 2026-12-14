// SPDX-License-Identifier: GPL-3.0-or-later
module openaiclient

import json2
import encoding.utf8

pub enum RequestErrorKind {
	http_response
	serialize_request
	build_request_body
	http_send
	read_response
	deserialize_response
	other
}

pub struct RequestError implements IClone {
pub:
	kind           RequestErrorKind
	provider       string
	status_code    u16
	status_display string
	body           string
	headers        []Header
	host           string
	cause          string
}

pub fn (problem &RequestError) code() int { return int(problem.status_code) }

pub fn (problem &RequestError) msg() string {
	return match problem.kind {
		.http_response {
			"HTTP response error from ${problem.provider}'s API: status ${problem.status_display} - ${quoted(&problem.body)}"
		}
		.serialize_request { "error serializing request to ${problem.provider}'s API" }
		.build_request_body { "error building request body for ${problem.provider}'s API" }
		.http_send { 'error sending HTTP request to ${problem.host} for ${problem.provider}' }
		.read_response { "I/O error reading response from ${problem.provider}'s API" }
		.deserialize_response { "error deserializing ${problem.provider}'s API response" }
		.other { problem.cause.clone() }
	}
}

fn request_host(request &HttpRequest, api_url &string) string {
	if value := request.host { return value.clone() }
	return api_url.clone()
}

fn success(status u16) bool { return status >= 200 && status < 300 }

fn rust_trim(text &string) string {
	return text.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}

pub fn chat_completion_request(provider_name &string, api_url &string, api_key &string, extra_headers &[]Header, request &RequestBody, mut client HttpClient) !HttpRequest {
	body := request.encode_json() or { return RequestError{ kind: .serialize_request, provider: provider_name.clone(), cause: err.msg() } }
	mut headers := [header('Content-Type', 'application/json'),
		header('Authorization', 'Bearer ' + rust_trim(api_key))]
	for extra in extra_headers { headers << extra.clone() }
	return client.build_request(HttpRequest{ uri: *api_url + '/chat/completions', headers: headers, body: body }) or {
		return RequestError{ kind: .build_request_body, provider: provider_name.clone(), cause: err.msg() }
	}
}

pub fn read_response_body(mut response HttpResponse) !string {
	if response.body.len != 1 { return error('response body has already been consumed') }
	return response.body[0].read_to_string()!
}

pub fn http_response_error(provider_name &string, mut response HttpResponse) RequestError {
	body := read_response_body(mut response) or { return RequestError{ kind: .read_response, provider: provider_name.clone(), cause: err.msg() } }
	return RequestError{ kind: .http_response, provider: provider_name.clone(), status_code: response.status_code, status_display: response.status_display.clone(), body: body, headers: response.headers.clone() }
}

pub fn non_streaming_chat_completion(mut client HttpClient, provider_name &string, api_url &string, api_key &string, extra_headers &[]Header, request &RequestBody) !JsonValue {
	http_request := chat_completion_request(provider_name, api_url, api_key, extra_headers, request, mut client)!
	host := request_host(&http_request, api_url)
	mut pending := client.start_send(http_request)
	defer { drop_owned(pending) }
	mut response := pending.wait() or { return RequestError{ kind: .http_send, provider: provider_name.clone(), host: host, cause: err.msg() } }
	if !success(response.status_code) { return http_response_error(provider_name, mut response) }
	body := read_response_body(mut response) or { return RequestError{ kind: .read_response, provider: provider_name.clone(), cause: err.msg() } }
	return json_value(&body) or { return RequestError{ kind: .deserialize_response, provider: provider_name.clone(), cause: err.msg() } }
}

pub fn non_streaming_completion(mut client HttpClient, api_url &string, api_key &string, request Request) !Response {
	provider := 'openai'
	response := non_streaming_chat_completion(mut client, &provider, api_url, api_key, &[]Header{}, &request)!
	return parse_response(&response) or { return RequestError{ kind: .other, cause: err.msg() } }
}

// NumberDecoder validates syntax without interpreting the value, as RawValue
// does. For example, a syntactically valid 1e400 remains available to consumers.
struct RawNumber {}

fn (mut _ RawNumber) from_json_number(_ string) ! {}

type RawSyntax = []RawSyntax | RawNumber | bool | map[string]RawSyntax | string | json2.Null

fn validate_raw_json(raw &string) !string {
	span := json_root_span(raw)!
	parsed := json2.decode[RawSyntax](*raw, strict: true)!
	drop_owned(parsed)
	return (*raw)[span.start..span.end]
}

pub enum FramedKind {
	eof
	data
	done
}

pub struct ChatCompletionStreamEvent {
pub:
	kind FramedKind
	data string
}

pub struct ChatCompletionStream implements Owned {
	provider string
mut:
	bodies  []ResponseBody
	is_done bool
}

pub fn stream_chat_completion(mut client HttpClient, provider_name &string, api_url &string, api_key &string, extra_headers &[]Header, request &RequestBody) !ChatCompletionStream {
	http_request := chat_completion_request(provider_name, api_url, api_key, extra_headers, request, mut client)!
	host := request_host(&http_request, api_url)
	mut pending := client.start_send(http_request)
	defer { drop_owned(pending) }
	mut response := pending.wait() or { return RequestError{ kind: .http_send, provider: provider_name.clone(), host: host, cause: err.msg() } }
	if !success(response.status_code) { return http_response_error(provider_name, mut response) }
	return ChatCompletionStream{ provider: provider_name.clone(), bodies: [response.body.pop()] }
}

pub fn (mut stream ChatCompletionStream) next() !ChatCompletionStreamEvent {
	if stream.is_done { return ChatCompletionStreamEvent{} }
	for {
		line := stream.bodies[0].next_line() or {
			stream.is_done = true
			return RequestError{ kind: .read_response, provider: stream.provider.clone(), cause: err.msg() }
		}
		if line.eof {
			stream.is_done = true
			return ChatCompletionStreamEvent{}
		}
		mut offset := 0
		if line.text.starts_with('data: ') {
			offset = 6
		} else if line.text.starts_with('data:') {
			offset = 5
		} else {
			continue
		}
		data := line.text[offset..]
		if data == '[DONE]' {
			stream.is_done = true
			return ChatCompletionStreamEvent{ kind: .done }
		}
		validated := validate_raw_json(&data) or {
			stream.is_done = true
			return RequestError{ kind: .deserialize_response, provider: stream.provider.clone(), cause: err.msg() }
		}
		return ChatCompletionStreamEvent{ kind: .data, data: validated }
	}
	return ChatCompletionStreamEvent{}
}

pub enum CompletionPollKind {
	eof
	event
	error
}

pub struct CompletionPoll {
pub:
	kind        CompletionPollKind
	event       ResponseStreamEvent
	error_value CompletionError
}

pub struct CompletionStream implements Owned {
	provider string
mut:
	source ChatCompletionStream
}

pub fn stream_completion(mut client HttpClient, provider_name &string, api_url &string, api_key &string, request Request, extra_headers &[]Header) !CompletionStream {
	events := stream_chat_completion(mut client, provider_name, api_url, api_key, extra_headers, &request)!
	return CompletionStream{ provider: provider_name.clone(), source: events }
}

pub fn (mut stream CompletionStream) next(mut core CompletionCore) CompletionPoll {
	for {
		framed := stream.source.next() or {
			mut problem := RequestError{ kind: .other, cause: err.msg() }
			if err is RequestError {
				problem = RequestError{ kind: err.kind, provider: err.provider.clone(), status_code: err.status_code, status_display: err.status_display.clone(), body: err.body.clone(), headers: err.headers.clone(), host: err.host.clone(), cause: err.cause.clone() }
			}
			return CompletionPoll{ kind: .error, error_value: request_error_to_completion(problem, mut core) }
		}
		if framed.kind == .eof { return CompletionPoll{} }
		if framed.kind == .done { continue }
		decoded := core.decode_stream_result(&framed.data) or {
			message := 'Failed to parse OpenAI response into ResponseStreamResult: `${err.msg()}`\nResponse: `${framed.data}`'
			core.log_error(&message)
			return CompletionPoll{ kind: .error, error_value: CompletionError{ kind: .deserialize_response, provider: stream.provider.clone(), cause: err.msg() } }
		}
		if decoded.kind == .event { return CompletionPoll{ kind: .event, event: decoded.event } }
		problem := decoded.error_value
		category := core.response_error_category(clone_string(problem.code), clone_string(problem.error_type), none, &problem.message)
		code := if value := problem.code {
			?string(value.clone())
		} else {
			clone_string(problem.error_type)
		}
		return CompletionPoll{ kind: .error, error_value: core.from_provider_response(stream.provider.clone(), none, code, problem.message.clone(), none, category) }
	}
	return CompletionPoll{}
}

fn clone_string(value ?string) ?string {
	if present := value { return present.clone() }
	return none
}

pub struct EmbeddingTask implements Owned {
mut:
	pending     []ResponseFuture
	build_error ?string
}

pub fn embed(mut client HttpClient, api_url &string, api_key &string, model OpenAiEmbeddingModel, texts &[]string) EmbeddingTask {
	body := '{"model":' + json2.encode(model.wire_name()) + ',"input":' + json2.encode(texts.clone()) + '}'
	request := client.build_request(HttpRequest{ uri: *api_url + '/embeddings', headers: [
		header('Content-Type', 'application/json'),
		header('Authorization', 'Bearer ' + rust_trim(api_key)),
	], body: body }) or {
		return EmbeddingTask{ build_error: err.msg() }
	}
	return EmbeddingTask{ pending: [client.start_send(request)] }
}

pub fn (task EmbeddingTask) run() !OpenAiEmbeddingResponse {
	mut owned := take_embedding_task(task)
	defer { owned.pending.clear() }
	if cause := owned.build_error { return error(cause) }
	mut response := owned.pending[0].wait()!
	defer { response.body.clear() }
	body := read_response_body(mut response)!
	if !success(response.status_code) {
		return error('error during embedding, status: ${response.status_code}, body: ${quoted(&body)}')
	}
	return parse_embeddings(&body) or { return error('failed to parse OpenAI embedding response: ${err.msg()}') }
}

fn take_embedding_task(task EmbeddingTask) EmbeddingTask { return task }

pub fn request_error_to_completion(problem RequestError, mut core CompletionCore) CompletionError {
	if problem.kind == .http_response {
		mut retry_after := ?u64(none)
		for item in &problem.headers {
			if item.name.to_lower() != 'retry-after' { continue }
			if utf8.validate(item.value.data, item.value.len) {
				text := item.value.clone().bytestr()
				// Rust u64::from_str accepts a leading plus but not whitespace.
				mut digits := text.clone()
				if digits.starts_with('+') { digits = digits[1..] }
				if value := unsigned_json(&digits) { retry_after = value }
			}
			break
		}
		if decoded := core.decode_error_envelope(&problem.body) {
			category := core.response_error_category(clone_string(decoded.code), clone_string(decoded.error_type), problem.status_code, &decoded.message)
			code := if value := decoded.code {
				?string(value.clone())
			} else {
				clone_string(decoded.error_type)
			}
			return core.from_provider_response(problem.provider.clone(), problem.status_code, code, decoded.message.clone(), retry_after, category)
		}
		return core.from_http_status(problem.provider.clone(), problem.status_code, problem.body.clone(), retry_after)
	}
	kind := match problem.kind {
		.serialize_request { CompletionErrorKind.serialize_request }
		.build_request_body { CompletionErrorKind.build_request_body }
		.http_send { CompletionErrorKind.http_send }
		.read_response { CompletionErrorKind.api_read_response_error }
		.deserialize_response { CompletionErrorKind.deserialize_response }
		else { CompletionErrorKind.other }
	}
	return CompletionError{ kind: kind, provider: problem.provider.clone(), host: problem.host.clone(), cause: problem.cause.clone() }
}
