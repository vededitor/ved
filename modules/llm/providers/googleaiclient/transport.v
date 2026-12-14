// SPDX-License-Identifier: GPL-3.0-or-later
module googleaiclient

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import strconv

fn request_error(kind core.CompletionErrorKind, cause string) core.LanguageModelCompletionError {
	return core.LanguageModelCompletionError{ kind: kind, provider: provider_name, cause: cause }
}

fn http_error(host string, cause string) core.LanguageModelCompletionError {
	return core.LanguageModelCompletionError{ kind: .http_send, provider: provider_name, host: host, cause: cause }
}

/// Fetches the models available to the API key, following every catalog page.
///
/// Entries that aren't general-purpose text models are skipped; see [`Model::from_listed`].
///
/// See <https://ai.google.dev/api/models#method:-models.list>.
///
/// # Errors
/// Returns a completion error if a request fails or a response cannot be decoded.
pub fn list_models(client &ClientHandle, api_base &string, api_key &string, extra_headers &[]wire.Header, mut urls Urls, mut codecs Codecs) ![]Model {
	mut models := []Model{}
	mut page_token := Text{}
	for {
		// `v1` omits preview models such as `gemini-3.1-pro-preview`, which completions
		// reach through `v1beta`, so list them from the same API version.
		raw_url := api_base.trim_right('/') + '/v1beta/models'
		mut url := urls.parse(&raw_url) or {
			return core.LanguageModelCompletionError{ kind: .other, message: err.msg() }
		}
		defer { drop_owned(url) }
		page_size_key := 'pageSize'
		page_size_value := '1000'
		url.append_query_pair(&page_size_key, &page_size_value)
		if page_token.present {
			key := 'pageToken'
			url.append_query_pair(&key, &page_token.value)
		}
		uri := url.to_string()
		host := url.host()
		mut headers := [wire.header('x-goog-api-key', rust_trim(api_key)), wire.header('Accept', 'application/json')]
		for extra in extra_headers { headers << wire.Header{ name: extra.name.clone(), value: extra.value.clone() } }
		request := client.build_request(HttpRequest{ method: 'GET', uri: uri, headers: headers }) or {
			return request_error(.build_request_body, err.msg())
		}
		mut pending := client.start_send(request)
		defer { drop_owned(pending) }
		mut response := pending.wait() or {
			return http_error(if host.present { host.value.clone() } else { api_base.clone() }, err.msg())
		}
		defer { response.drop() }
		body := response.read_to_string() or { return request_error(.api_read_response_error, err.msg()) }
		if !success(response.status) {
			return completion_error_from_response(response.status, &response.headers, &body, mut codecs)
		}
		page := codecs.decode_models(&body) or { return request_error(.deserialize_response, err.msg()) }
		for entry in page.models {
			if model := model_from_listed(entry) { models << model }
		}
		page_token = if page.next_page_token.present && page.next_page_token.value.len > 0 {
			page.next_page_token.clone()
		} else { Text{} }
		if !page_token.present { return models }
	}
	return models
}

pub struct StreamItem implements Owned {
pub:
	eof bool
pub mut:
	values []GenerateContentResponse
}

pub struct ResponseStream implements Drop {
mut:
	short_hops []StreamHop
	long       []LongDecodeRequest
	done       bool
	released   bool
}

pub struct StreamHop implements Drop {
mut:
	bodies   []ResponseBody
	eof      bool
	released bool
}

@[markused]
pub fn (mut hop StreamHop) drop() {
	if hop.released { return }
	hop.released = true
	for hop.bodies.len > 0 { drop_owned(hop.bodies.pop()) }
	unsafe { hop.bodies.free() }
}

@[markused]
pub fn (mut stream ResponseStream) drop() {
	if stream.released { return }
	stream.released = true
	for stream.short_hops.len > 0 { drop_owned(stream.short_hops.pop()) }
	for stream.long.len > 0 { drop_owned(stream.long.pop()) }
	unsafe { stream.short_hops.free(); stream.long.free() }
}

fn request_at(requests &'a []GenerateContentRequest) &'a GenerateContentRequest {
	// The owner container is not mutated during this lifetime-bound projection.
	return unsafe { &requests[0] }
}

pub fn stream_generate_content(client ClientHandle, api_base &string, api_key &string, request GenerateContentRequest, extra_headers &[]wire.Header, mut codecs Codecs) !ResponseStream {
	mut client_owner := client
	defer { client_owner.drop() }
	mut requests := [request]
	defer { for requests.len > 0 { drop_owned(requests.pop()) } }
	validate_generate_content_request(request_at(&requests)) or {
		return core.LanguageModelCompletionError{ kind: .other, message: err.msg() }
	}
	// The `model` field is emptied as it is provided as a path parameter.
	model_id := requests[0].model.model_id.clone()
	requests[0].model.model_id = ''
	key := rust_trim(api_key)
	uri := '${*api_base}/v1beta/models/${model_id}:streamGenerateContent?alt=sse&key=${key}'
	first_hop := stream_hop(&client_owner, &uri, api_base, request_at(&requests), extra_headers, mut codecs)!
	if !supports_long_decode(&model_id) {
		return ResponseStream{ short_hops: [first_hop] }
	}
	state := LongDecodeRequest{
		client: client_owner.clone()
		uri: uri.clone()
		api_base: api_base.clone()
		extra_headers: extra_headers.clone()
		request: requests.pop()
		hops: [first_hop]
	}
	return state.into_stream()
}

pub fn stream_hop(client &ClientHandle, uri &string, api_base &string, request &GenerateContentRequest, extra_headers &[]wire.Header, mut codecs Codecs) !StreamHop {
	body := codecs.encode_request(request) or { return request_error(.serialize_request, err.msg()) }
	mut headers := [wire.header('Content-Type', 'application/json')]
	for extra in extra_headers { headers << wire.Header{ name: extra.name.clone(), value: extra.value.clone() } }
	http_request := client.build_request(HttpRequest{ method: 'POST', uri: uri.clone(), headers: headers, body: body }) or {
		return request_error(.build_request_body, err.msg())
	}
	mut pending := client.start_send(http_request)
	defer { drop_owned(pending) }
	mut response := pending.wait() or { return http_error(api_base.clone(), err.msg()) }
	defer { response.drop() }
	if success(response.status) {
		return StreamHop{ bodies: [response.bodies.pop()] }
	}
	response_body := response.read_to_string() or { return request_error(.api_read_response_error, err.msg()) }
	return completion_error_from_response(response.status, &response.headers, &response_body, mut codecs)
}

pub fn (mut hop StreamHop) next(mut codecs Codecs) !StreamItem {
	if hop.eof || hop.released { return StreamItem{ eof: true } }
	for {
		line := hop.bodies[0].next_line() or { return request_error(.api_read_response_error, err.msg()) }
		if line.eof {
			hop.eof = true
			return StreamItem{ eof: true }
		}
		if !line.text.starts_with('data: ') { continue }
		data := line.text[6..]
		// Some proxies and gateways append `data: [DONE]` as a
		// stream-termination sentinel (an OpenAI convention).
		// Google's streaming spec does not include this sentinel,
		// but we tolerate it here for the same reason as the
		// anthropic crate: proxies that inject it would otherwise
		// cause a spurious JSON deserialization error.
		if rust_trim(&data) == '[DONE]' { continue }
		decoded := codecs.decode_response(&data) or { return request_error(.deserialize_response, err.msg()) }
		return StreamItem{ values: [decoded] }
	}
	return StreamItem{ eof: true }
}

/// Joins the hops of a long decode into one stream that ends when the last hop does.
pub struct LongDecodeRequest implements Owned {
mut:
	client             ClientHandle
	uri                string
	api_base           string
	extra_headers      []wire.Header
	request            GenerateContentRequest
	hops               []StreamHop
	continuation_token Text
	continues          bool
}

pub fn (state LongDecodeRequest) into_stream() ResponseStream { return ResponseStream{ long: [state] } }

pub fn (mut stream ResponseStream) next(mut codecs Codecs) !StreamItem {
	if stream.done || stream.released { return StreamItem{ eof: true } }
	if stream.short_hops.len == 1 { return stream.short_hops[0].next(mut codecs)! }
	if stream.long.len != 1 { stream.done = true; return StreamItem{ eof: true } }
	item := stream.long[0].next_response(mut codecs) or {
		stream.done = true
		drop_owned(stream.long.pop())
		return err
	}
	if item.eof {
		stream.done = true
		drop_owned(stream.long.pop())
	}
	return item
}

pub fn (mut state LongDecodeRequest) next_response(mut codecs Codecs) !StreamItem {
	for {
		mut item := state.hops[0].next(mut codecs)!
		if !item.eof {
			if item.values[0].has_candidates {
				for mut candidate in item.values[0].candidates {
					// Streams also carry checkpoint tokens before the hop's last chunk.
					if candidate.continuation_token.present {
						state.continuation_token = candidate.continuation_token.clone()
						candidate.continuation_token = Text{}
					}
					if candidate.finish_reason.present && candidate.finish_reason.value == 'CONTINUATION' {
						state.continues = true
					}
				}
			}
			return item
		}
		continues := state.continues
		state.continues = false
		if !continues || !state.continuation_token.present { return StreamItem{ eof: true } }
		state.request.continuation_token = state.continuation_token.clone()
		state.continuation_token = Text{}
		// A failed replacement leaves the previous exhausted hop owned until the
		// outer unfold state is destroyed, matching Rust assignment evaluation.
		next := stream_hop(&state.client, &state.uri, &state.api_base, &state.request, &state.extra_headers, mut codecs)!
		drop_owned(state.hops.pop())
		state.hops << next
	}
	return StreamItem{ eof: true }
}

fn retry_after_seconds(headers &[]wire.Header) ?f64 {
	for header in headers {
		if header.name.to_lower() != 'retry-after' { continue }
		// HeaderValue::to_str accepts visible ASCII and horizontal tab only.
		if header.value.any((it < 32 && it != 9) || it > 126) { return none }
		raw := header.value.bytestr()
		digits := if raw.starts_with('+') { raw[1..] } else { raw.clone() }
		if digits.len > 0 && digits.bytes().all(it.is_digit()) {
			if seconds := strconv.parse_uint(digits, 10, 64) { return f64(seconds) }
		}
		return none
	}
	return none
}

pub fn completion_error_from_response(status u16, headers &[]wire.Header, body &string, mut codecs Codecs) core.LanguageModelCompletionError {
	retry_after := retry_after_seconds(headers)
	mut message := body.clone()
	mut code := ?string(none)
	mut invalid_detail := false
	if envelope := codecs.decode_error(body) {
		message = envelope.error.message.clone()
		if envelope.error.status.present { code = envelope.error.status.value.clone() }
		for detail in envelope.error.details {
			if detail.reason.present && detail.reason.value == 'API_KEY_INVALID' { invalid_detail = true; break }
		}
	}
	// Google uses HTTP 400 / INVALID_ARGUMENT even when the API key is invalid.
	invalid_api_key := status == 400 && (invalid_detail || message.starts_with('API key not valid.'))
	category := if invalid_api_key { core.ProviderErrorCategory{ kind: .authentication } } else {
		core.category_from_http_status(int(status), &message)
	}
	return core.from_provider_response(provider_name, int(status), code, message, retry_after, category)
}
