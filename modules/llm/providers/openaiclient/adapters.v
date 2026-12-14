// SPDX-License-Identifier: GPL-3.0-or-later
module openaiclient

// Required imported HTTP primitives. A future and a response body own their
// native context, so returned streams never borrow the client or API-key input.
pub interface ResponseBody {
mut:
	read_to_string() !string
	next_line() !Line
	drop()
}

pub struct Line {
pub:
	eof  bool
	text string
}

pub interface ResponseFuture {
mut:
	wait() !HttpResponse
	drop()
}

pub struct Header implements IClone {
pub:
	name  string
	value []u8
}

pub fn header(name string, value string) Header {
	return Header{ name: name, value: value.bytes() }
}

pub struct HttpRequest {
pub:
	method  string = 'POST'
	uri     string
	headers []Header
	body    string
	// Filled by the native builder using http::Uri::host. None selects api_url.
	host ?string
}

pub struct HttpResponse {
pub:
	status_code    u16
	status_display string
	headers        []Header
mut:
	body []ResponseBody
}

pub fn http_response(status u16, status_display string, headers []Header, body ResponseBody) HttpResponse {
	return HttpResponse{ status_code: status, status_display: status_display, headers: headers, body: [body] }
}

pub interface HttpClient {
mut:
	build_request(request HttpRequest) !HttpRequest
	start_send(request HttpRequest) ResponseFuture
}

pub interface RequestBody {
	encode_json() !string
}

// These structs are the re-exported language_model_core wire contracts.
pub struct FunctionChunk implements IClone {
pub:
	name              ?string
	arguments         ?string
	thought_signature ?string
}

pub struct ToolCallChunk implements IClone {
pub:
	index    ?u64
	id       ?string
	function ?FunctionChunk
}

pub enum ResponseContentKind {
	text
	parts
}

pub enum ResponsePartKind {
	text
	thinking
}

pub struct ResponseContentPart implements IClone {
pub:
	kind     ResponsePartKind
	text     string
	thinking []string
}

pub struct ResponseContent implements IClone {
pub:
	kind  ResponseContentKind
	text  string
	parts []ResponseContentPart
}

pub struct ResponseMessageDelta implements IClone {
pub:
	content           ?ResponseContent
	refusal           ?string
	reasoning         ?string
	reasoning_content ?string
	tool_calls        ?[]ToolCallChunk
	reasoning_details ?JsonValue
}

pub struct ChoiceDelta implements IClone {
pub:
	index         u32
	delta         ?ResponseMessageDelta
	finish_reason ?string
}

pub struct ResponseStreamEvent implements IClone {
pub:
	choices []ChoiceDelta
	usage   ?Usage
}

pub struct ResponseStreamError implements IClone {
pub:
	code       ?string
	error_type ?string
	message    string
}

pub enum ResponseResultKind {
	event
	error
}

pub struct ResponseStreamResult {
pub:
	kind        ResponseResultKind
	event       ResponseStreamEvent
	error_value ResponseStreamError
}

pub enum ErrorCategory {
	other
	prompt_too_large
	invalid_encrypted_content
	invalid_request
	authentication
	payment_required
	permission
	content_policy
	endpoint_not_found
	conflict
	rate_limit
	timeout
	internal_server
	overloaded
}

pub struct ErrorClassification implements Copy {
pub:
	kind          ErrorCategory
	prompt_tokens ?u64
}

pub enum CompletionErrorKind {
	provider_rejection
	serialize_request
	build_request_body
	http_send
	api_read_response_error
	deserialize_response
	other
}

pub struct CompletionError implements IClone {
pub:
	kind                CompletionErrorKind
	provider            string
	host                string
	status              ?u16
	code_value          ?string
	message             string
	cause               string
	retry_after_seconds ?u64
	category            ErrorClassification
}

// Source imports these operations from completion, responses and
// language_model_core. They are mandatory typed adapters, never silent stubs.
pub interface CompletionCore {
mut:
	decode_stream_result(raw &string) !ResponseStreamResult
	decode_error_envelope(raw &string) !ResponseStreamError
	response_error_category(code ?string, error_type ?string, status ?u16, message &string) ErrorClassification
	from_provider_response(provider string, status ?u16, code ?string, message string, retry_after ?u64, category ErrorClassification) CompletionError
	from_http_status(provider string, status u16, body string, retry_after ?u64) CompletionError
	log_error(message &string)
}
