// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterclient

import json2
import modules.llm.providers.openaiclient
import strconv
import time

pub struct ModelArchitecture implements IClone {
pub:
	input_modalities []string
}
pub struct ModelReasoning implements IClone {
pub:
	default_effort ?ReasoningEffort
	default_enabled ?bool
	mandatory ?bool
	supported_efforts []ReasoningEffort
	supports_max_tokens ?bool
}
pub struct ModelEntry implements IClone {
pub:
	id string
	name string
	created u64
	description string
	context_length ?u64
	supported_parameters []string
	architecture ?ModelArchitecture
	reasoning ?ModelReasoning
}
pub struct ListModelsResponse {
pub:
	data []ModelEntry
}
pub struct ApiError implements IClone {
pub:
	status ?u16
	code_value u16
	message string
	retry_after_ms ?u64
}
pub fn (problem &ApiError) code() int { return int(problem.code_value) }
pub fn (problem &ApiError) msg() string { return 'OpenRouter API Error: ${problem.code_value}: ${problem.message}' }
pub enum ErrorKind { build_request_body http_send deserialize_response read_response api_error chat_completion }
pub struct OpenRouterError implements IClone {
pub:
	kind ErrorKind
	host string
	cause string
	api ApiError
	chat openaiclient.RequestError
}
pub fn (problem &OpenRouterError) code() int { return if problem.kind == .api_error { int(problem.api.code_value) } else { 0 } }
pub fn (problem &OpenRouterError) msg() string {
	return match problem.kind { .api_error { problem.api.msg() } .chat_completion { problem.chat.msg() } else { problem.cause.clone() } }
}
pub struct OpenRouterErrorBody {
pub:
	code u16
	message string
	metadata ?map[string]json2.Any
}
pub struct OpenRouterErrorResponse {
pub:
	error OpenRouterErrorBody
}
pub fn extract_retry_after(headers &[]openaiclient.Header, now_ms u64) ?u64 {
	for header in headers {
		if header.name.to_lower() == 'x-ratelimit-reset' {
			value := header.value.bytestr()
			reset := strconv.parse_uint(value, 10, 64) or { return none }
			if reset > now_ms { return reset - now_ms }
			return none
		}
	}
	return none
}
pub fn retry_after_with_rate_limit_default(status u16, headers &[]openaiclient.Header, now_ms u64) ?u64 {
	if reset := extract_retry_after(headers, now_ms) { return reset }
	if status == 429 { return 60000 }
	return none
}
pub fn completion_headers(extra_headers &[]openaiclient.Header) []openaiclient.Header {
	mut headers := [openaiclient.header('http-referer', 'https://zed.dev'), openaiclient.header('x-title', open_router_app_title)]
	for header in extra_headers { headers << header.clone() }
	return headers
}
pub fn parse_api_error(body &string, status ?u16, retry ?u64) ApiError {
	if response := json2.decode[OpenRouterErrorResponse](*body, strict: true) {
		return ApiError{ status: status, code_value: response.error.code, message: response.error.message.clone(), retry_after_ms: retry }
	}
	return ApiError{ status: status, code_value: status or { u16(0) }, message: body.clone(), retry_after_ms: retry }
}
pub fn from_chat_completion_request_error(problem openaiclient.RequestError, now_ms u64) OpenRouterError {
	if problem.kind != .http_response { return OpenRouterError{ kind: .chat_completion, chat: problem } }
	return OpenRouterError{ kind: .api_error, api: parse_api_error(&problem.body, problem.status_code, retry_after_with_rate_limit_default(problem.status_code, &problem.headers, now_ms)) }
}
pub fn model_from_entry(entry &ModelEntry) Model {
	parts := entry.name.split(':')
	label := if parts.len > 0 { parts.last().trim_space() } else { entry.name.clone() }
	mut efforts := []ReasoningEffort{}
	mut default_effort := ?ReasoningEffort(none)
	mut max_tokens := false
	mut mandatory := false
	if reasoning := entry.reasoning {
		for index := reasoning.supported_efforts.len - 1; index >= 0; index-- { efforts << reasoning.supported_efforts[index] }
		default_effort = reasoning.default_effort
		max_tokens = reasoning.supports_max_tokens or { false }
		mandatory = reasoning.mandatory or { false }
	}
	images := if arch := entry.architecture { 'image' in arch.input_modalities } else { false }
	return Model{ name: entry.id.clone(), display_name_value: label, max_tokens: entry.context_length or { u64(2000000) }, supports_tools: 'tools' in entry.supported_parameters, supports_images: images, mode: if 'reasoning' in entry.supported_parameters { .adaptive } else { .default_ }, supported_efforts: efforts, default_effort: default_effort, supports_max_tokens: max_tokens, mandatory_reasoning: mandatory }
}
pub fn list_models(mut client openaiclient.HttpClient, api_url &string, api_key &string, extra_headers &[]openaiclient.Header) ![]Model {
	mut headers := [openaiclient.header('Accept', 'application/json'), openaiclient.header('Authorization', 'Bearer ${*api_key}'), openaiclient.header('HTTP-Referer', 'https://zed.dev'), openaiclient.header('X-Title', open_router_app_title)]
	for header in extra_headers { headers << header.clone() }
	request := client.build_request(openaiclient.HttpRequest{ method: 'GET', uri: '${*api_url}/models/user', headers: headers }) or { return OpenRouterError{ kind: .build_request_body, cause: err.msg() } }
	host := if value := request.host { value.clone() } else { api_url.clone() }
	mut pending := client.start_send(request)
	defer { drop_owned(pending) }
	mut response := pending.wait() or { return OpenRouterError{ kind: .http_send, host: host, cause: err.msg() } }
	body := openaiclient.read_response_body(mut response) or { return OpenRouterError{ kind: .read_response, cause: err.msg() } }
	if response.status_code < 200 || response.status_code >= 300 {
		return OpenRouterError{ kind: .api_error, api: parse_api_error(&body, response.status_code, retry_after_with_rate_limit_default(response.status_code, &response.headers, u64(time.now().unix_milli()))) }
	}
	decoded := json2.decode[ListModelsResponse](body, strict: true) or { return OpenRouterError{ kind: .deserialize_response, cause: err.msg() } }
	mut models := []Model{}
	for entry in decoded.data { models << model_from_entry(&entry) }
	return models
}
pub struct CompletionStream implements Owned {
mut:
	source openaiclient.ChatCompletionStream
}
pub fn stream_completion(mut client openaiclient.HttpClient, api_url &string, api_key &string, request Request, extra_headers &[]openaiclient.Header) !CompletionStream {
	headers := completion_headers(extra_headers)
	provider := 'OpenRouter'
	stream := openaiclient.stream_chat_completion(mut client, &provider, api_url, api_key, &headers, &request) or {
		if err is openaiclient.RequestError { return from_chat_completion_request_error(copy_request_error(&err), u64(time.now().unix_milli())) }
		return OpenRouterError{ kind: .chat_completion, cause: err.msg() }
	}
	return CompletionStream{ source: stream }
}
pub enum PollKind { eof event error }
pub struct CompletionPoll {
pub:
	kind PollKind
	event openaiclient.ResponseStreamEvent
	error_value OpenRouterError
}
// The common event decoder is imported from language_model_core in Rust. This
// typed boundary permits the native decoder without duplicating its schema.
pub interface EventDecoder {
mut:
	decode_event(raw &string) !openaiclient.ResponseStreamEvent
}
pub fn (mut stream CompletionStream) next(mut decoder EventDecoder) CompletionPoll {
	for {
		framed := stream.source.next() or {
			if err is openaiclient.RequestError { return CompletionPoll{ kind: .error, error_value: OpenRouterError{ kind: .chat_completion, chat: copy_request_error(&err) } } }
			return CompletionPoll{ kind: .error, error_value: OpenRouterError{ kind: .chat_completion, cause: err.msg() } }
		}
		if framed.kind == .eof { return CompletionPoll{} }
		if framed.kind == .done { continue }
		root := json2.decode[map[string]json2.Any](framed.data, strict: true) or { return CompletionPoll{ kind: .error, error_value: OpenRouterError{ kind: .deserialize_response, cause: err.msg() } } }
		if 'error' in root {
			response := json2.decode[OpenRouterErrorResponse](framed.data, strict: true) or { return CompletionPoll{ kind: .error, error_value: OpenRouterError{ kind: .deserialize_response, cause: err.msg() } } }
			return CompletionPoll{ kind: .error, error_value: OpenRouterError{ kind: .api_error, api: ApiError{ code_value: response.error.code, message: response.error.message.clone() } } }
		}
		response := decoder.decode_event(&framed.data) or { return CompletionPoll{ kind: .error, error_value: OpenRouterError{ kind: .deserialize_response, cause: err.msg() } } }
		return CompletionPoll{ kind: .event, event: response }
	}
	return CompletionPoll{}
}
pub fn api_error_to_completion(problem ApiError, mut core openaiclient.CompletionCore) openaiclient.CompletionError {
	status := if value := problem.status { if value >= 100 && value <= 999 { ?u16(value) } else { ?u16(none) } } else { ?u16(none) }
	mut category := openaiclient.ErrorClassification{}
	if problem.code_value >= 100 && problem.code_value <= 999 { category = core.response_error_category(none, none, problem.code_value, &problem.message) }
	if category.kind == .other { if value := status { category = core.response_error_category(none, none, value, &problem.message) } }
	// The shared completion contract measures delay in seconds. Preserve the
	// original millisecond duration on ApiError; round upwards at that boundary.
	retry := if value := problem.retry_after_ms { ?u64((value + 999) / 1000) } else { ?u64(none) }
	return core.from_provider_response('OpenRouter', status, problem.code_value.str(), problem.message.clone(), retry, category)
}
pub fn error_to_completion(problem OpenRouterError, mut core openaiclient.CompletionCore) openaiclient.CompletionError {
	if problem.kind == .api_error { return api_error_to_completion(problem.api.clone(), mut core) }
	if problem.kind == .chat_completion { return openaiclient.request_error_to_completion(problem.chat.clone(), mut core) }
	kind := match problem.kind { .build_request_body { openaiclient.CompletionErrorKind.build_request_body } .http_send { .http_send } .deserialize_response { .deserialize_response } .read_response { .api_read_response_error } else { .other } }
	return openaiclient.CompletionError{ kind: kind, provider: 'OpenRouter', host: problem.host.clone(), cause: problem.cause.clone() }
}

fn copy_request_error(problem &openaiclient.RequestError) openaiclient.RequestError {
	return openaiclient.RequestError{ kind: problem.kind, provider: problem.provider.clone(), status_code: problem.status_code, status_display: problem.status_display.clone(), body: problem.body.clone(), headers: problem.headers.clone(), host: problem.host.clone(), cause: problem.cause.clone() }
}
