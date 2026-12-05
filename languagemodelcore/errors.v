// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelcore

import json2
import strconv

pub enum ProviderErrorKind {
	prompt_too_large
	invalid_encrypted_content
	authentication
	permission
	content_policy
	endpoint_not_found
	payment_required
	rate_limit
	overloaded
	invalid_request
	conflict
	timeout
	internal_server
	other
}

pub struct ProviderErrorCategory implements Copy {
pub:
	kind   ProviderErrorKind
	tokens ?u64
}

pub enum CompletionErrorKind {
	data_retention_consent_required
	no_api_key
	provider_rejection
	api_read_response_error
	serialize_request
	build_request_body
	http_send
	deserialize_response
	stream_ended_unexpectedly
	model_unavailable
	other
}

pub struct LanguageModelCompletionError implements IClone {
pub:
	kind        CompletionErrorKind
	provider    string
	status      ?int
	raw_code    ?string
	message     string
	retry_after ?f64
	category    ProviderErrorCategory
	model_name  string
	host        string
	cause       string
}

pub fn (failure &LanguageModelCompletionError) msg() string {
	return match failure.kind {
		.data_retention_consent_required {
			'${failure.model_name} cannot be offered with Zero Data Retention. Anthropic will retain inference logs.'
		}
		.no_api_key { 'missing ${failure.provider} API key' }
		.provider_rejection, .other { failure.message.clone() }
		.api_read_response_error { "I/O error reading response from ${failure.provider}'s API" }
		.serialize_request { 'error serializing request to ${failure.provider} API' }
		.build_request_body { 'error building request body to ${failure.provider} API' }
		.http_send { 'error sending HTTP request to ${failure.host} for ${failure.provider}' }
		.deserialize_response { 'error deserializing ${failure.provider} API response' }
		.stream_ended_unexpectedly { 'stream from ${failure.provider} ended unexpectedly' }
		.model_unavailable {
			'${failure.provider} no longer offers the model ${failure.model_name}'
		}
	}
}

pub fn (failure &LanguageModelCompletionError) code() int { return failure.status or { 0 } }

// Typed counterparts of the two imported util helpers. Their exact upstream
// matching rules are retained here so error classification works standalone.
fn parse_prompt_too_long(message &string) ?u64 {
	prefix := 'prompt is too long: '
	if !message.starts_with(prefix) { return none }
	rest := (*message)[prefix.len..]
	end := rest.index(' tokens') or { return none }
	parsed := rest[..end]
	number := if parsed.starts_with('+') { parsed[1..] } else { parsed.clone() }
	if number.len == 0 || number.bytes().any(!it.is_digit()) { return none }
	return strconv.parse_uint(number, 10, 64) or { return none }
}

fn context_window_exceeded(message &string) bool {
	return message.contains('context_length_exceeded') || message.contains('exceeds the context window')
}

pub fn category_from_http_status(status int, message &string) ProviderErrorCategory {
	if status == 400 {
		if is_invalid_encrypted_content_message(message) {
			return ProviderErrorCategory{ kind: .invalid_encrypted_content }
		}
		if tokens := parse_prompt_too_long(message) {
			return ProviderErrorCategory{ kind: .prompt_too_large, tokens: tokens }
		}
		if context_window_exceeded(message) {
			return ProviderErrorCategory{ kind: .prompt_too_large }
		}
		return ProviderErrorCategory{ kind: .invalid_request }
	}
	if status == 413 {
		return ProviderErrorCategory{ kind: .prompt_too_large, tokens: parse_prompt_too_long(message) }
	}
	kind := match status {
		401 { ProviderErrorKind.authentication }
		403 { ProviderErrorKind.permission }
		404 { ProviderErrorKind.endpoint_not_found }
		402 { ProviderErrorKind.payment_required }
		409 { ProviderErrorKind.conflict }
		408, 504 { ProviderErrorKind.timeout }
		429 { ProviderErrorKind.rate_limit }
		503, 529 { ProviderErrorKind.overloaded }
		else {
			if status >= 500 && status < 600 {
				ProviderErrorKind.internal_server
			} else {
				ProviderErrorKind.other
			}
		}
	}
	return ProviderErrorCategory{ kind: kind }
}

pub fn parse_upstream_error_json(message &string) ?(int, string) {
	fields := json_object_fields(message) or { return none }
	raw_status := object_field(&fields, 'upstream_status') or { return none }
	status := strconv.parse_uint(raw_status, 10, 16) or { return none }
	if status < 100 || status > 999 { return none }
	if raw := object_field(&fields, 'message') {
		if inner := json2.decode[string](raw, strict: true) { return int(status), inner }
	}
	return int(status), message.clone()
}

fn status_suffix(code &string, prefix string) ?int {
	if !code.starts_with(prefix) { return none }
	raw := (*code)[prefix.len..]
	if raw.len != 3 || raw.bytes().any(!it.is_digit()) { return none }
	value := raw.int()
	if value < 100 || value > 999 { return none }
	return value
}

pub fn from_cloud_failure(provider string, code string, message string, retry_after ?f64) LanguageModelCompletionError {
	if code == 'upstream_http_error' {
		if status, inner := parse_upstream_error_json(&message) {
			category := category_from_http_status(status, &inner)
			return from_provider_response(provider, status, code, inner, retry_after, category)
		}
	} else {
		if status := status_suffix(&code, 'upstream_http_') {
			category := category_from_http_status(status, &message)
			return from_provider_response(provider, status, code, message, retry_after, category)
		}
		if status := status_suffix(&code, 'http_') {
			category := category_from_http_status(status, &message)
			return from_provider_response('Zed', status, code, message, retry_after, category)
		}
	}
	category := category_from_cloud_failure(&code, &message)
	return from_provider_response(provider, none, code, message, retry_after, category)
}

pub fn from_http_status(provider string, status int, message string, retry_after ?f64) LanguageModelCompletionError {
	category := category_from_http_status(status, &message)
	return from_provider_response(provider, status, none, message, retry_after, category)
}

pub fn from_provider_response(provider string, status ?int, code ?string, message string, retry_after ?f64, category ProviderErrorCategory) LanguageModelCompletionError {
	return LanguageModelCompletionError{ kind: .provider_rejection, provider: provider, status: status, raw_code: code, message: message, retry_after: retry_after, category: category }
}

pub fn (failure &LanguageModelCompletionError) is_transient() bool {
	if failure.kind in [.api_read_response_error, .http_send] { return true }
	if failure.kind != .provider_rejection || failure.category.kind == .payment_required {
		return false
	}
	if status := failure.status {
		if is_retryable_provider_status(&failure.provider, status) { return true }
	}
	return failure.category.kind in [.rate_limit, .overloaded, .timeout, .internal_server] || failure.retry_after != none
}

pub fn (failure &LanguageModelCompletionError) retry_delay(attempt u64) ?f64 {
	if attempt == 0 || !failure.is_transient() { return none }
	if failure.kind == .provider_rejection {
		if delay := failure.retry_after { return delay }
	}
	return exponential_backoff(attempt)
}

pub fn category_from_cloud_failure(code &string, message &string) ProviderErrorCategory {
	if tokens := parse_prompt_too_long(message) {
		return ProviderErrorCategory{ kind: .prompt_too_large, tokens: tokens }
	}
	if context_window_exceeded(message) { return ProviderErrorCategory{ kind: .prompt_too_large } }
	if *code == 'invalid_encrypted_content' || is_invalid_encrypted_content_message(message) {
		return ProviderErrorCategory{ kind: .invalid_encrypted_content }
	}
	kind := match *code {
		'context_length_exceeded', 'request_too_large' { ProviderErrorKind.prompt_too_large }
		'invalid_request_error' { ProviderErrorKind.invalid_request }
		'authentication_error' { ProviderErrorKind.authentication }
		'billing_error', 'payment_required_error' { ProviderErrorKind.payment_required }
		'permission_error' { ProviderErrorKind.permission }
		'cyber_policy', 'invalid_prompt' { ProviderErrorKind.content_policy }
		'not_found_error' { ProviderErrorKind.endpoint_not_found }
		'conflict_error' { ProviderErrorKind.conflict }
		'rate_limit_error', 'rate_limit_exceeded' { ProviderErrorKind.rate_limit }
		'timeout_error', 'request_timed_out' { ProviderErrorKind.timeout }
		'api_error', 'internal_server_error' { ProviderErrorKind.internal_server }
		'overloaded_error' { ProviderErrorKind.overloaded }
		else { ProviderErrorKind.other }
	}
	return ProviderErrorCategory{ kind: kind }
}

pub fn is_retryable_provider_status(provider &string, status int) bool {
	return (status >= 500 && status < 600) || status in [408, 425, 429] || (*provider == 'OpenAI' && status == 404)
}

pub fn exponential_backoff(attempt u64) ?f64 {
	if attempt == 0 { return none }
	if attempt >= 4 { return 40.0 }
	return f64(u64(5) << (attempt - 1))
}

pub fn is_invalid_encrypted_content_message(message &string) bool {
	fields := json_object_fields(message) or { return false }
	if nested := object_field(&fields, 'error') {
		if nested_fields := json_object_fields(&nested) {
			if raw := object_field(&nested_fields, 'code') {
				return (json2.decode[string](raw, strict: true) or { return false }) == 'invalid_encrypted_content'
			}
		}
	}
	if raw := object_field(&fields, 'code') {
		return (json2.decode[string](raw, strict: true) or { return false }) == 'invalid_encrypted_content'
	}
	return false
}

pub enum CompletionStatusKind {
	queued
	started
	keep_alive
	unknown
	stream_ended
	failed
}

pub struct CompletionRequestStatus implements IClone {
pub:
	kind        CompletionStatusKind
	position    u64
	code        string
	message     string
	request_id  string
	retry_after ?f64
}

pub fn from_completion_request_status(status CompletionRequestStatus, provider string) !CompletionEventOption {
	match status.kind {
		.queued {
			return CompletionEventOption{ event: LanguageModelCompletionEvent{ kind: .queued, position: status.position } }
		}
		.started {
			return CompletionEventOption{ event: LanguageModelCompletionEvent{ kind: .started } }
		}
		.keep_alive, .unknown, .stream_ended { return CompletionEventOption{} }
		.failed {
			return from_cloud_failure(provider, status.code.clone(), status.message.clone(), status.retry_after)
		}
	}
}
