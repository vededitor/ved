// SPDX-License-Identifier: GPL-3.0-or-later
module cloudmodels

pub fn (value &ClientApiError) msg() string { return value.detail.clone() }

pub fn (value &ClientApiError) code() int { return value.status }

pub fn (value &LlmRequestError) msg() string {
	return match value.kind {
		.token { 'failed to acquire an LLM token' }
		.build_request { 'failed to build the LLM request' }
		.send { 'failed to send the LLM request' }
	}
}

pub fn (value &LlmRequestError) code() int { return 0 }

pub fn (value &CompletionError) msg() string { return value.detail.clone() }

pub fn (value &CompletionError) code() int { return int(value.status.value) }

pub fn (value &ResponseStreamError) msg() string { return value.detail.clone() }

pub fn (value &ResponseStreamError) code() int { return 0 }

pub fn (value &ApiError) msg() string {
	return 'cloud language model request failed with status ${value.status}: ${value.body}'
}

pub fn (value &ApiError) code() int { return value.status }

pub fn payment_required_error(status int) CompletionError {
	return CompletionError{
		kind:     .provider_response
		status:   some_number(u64(status))
		detail:   'payment required to use this language model; please upgrade your account'
		category: .payment_required
	}
}

// BEGIN translated source comments L89-L92
// Classify a failure as a completion error for the requested host.
//
// Credential and billing failures during token acquisition become provider
// rejections, keeping them distinct from connectivity failures.
// END translated source comments
pub fn (failure LlmRequestError) into_completion_error(host_name string, host &Host) CompletionError {
	if failure.kind == .token {
		match failure.token_error.kind {
			.unauthorized {
				return CompletionError{
					kind:     .provider_response
					status:   some_number(401)
					detail:   'Zed rejected the credentials for this request.'
					category: .authentication
				}
			}
			.not_signed_in {
				return CompletionError{ kind: .provider_response, detail: 'Not signed in to Zed.', category: .authentication }
			}
			.server_error {
				if failure.token_error.status == 402 { return payment_required_error(402) }
				return http_status_error(host, failure.token_error.status, &failure.token_error.body)
			}
			.connection_failed {
				return CompletionError{ kind: .http_send, host: host_name, detail: failure.token_error.detail.clone() }
			}
			.invalid_response, .request_build_failed {
				return CompletionError{ kind: .other, detail: failure.msg() + ': ' + failure.token_error.detail }
			}
		}
	}
	if failure.kind == .send {
		return CompletionError{ kind: .http_send, host: host_name, detail: failure.detail.clone() }
	}
	return CompletionError{ kind: .other, detail: failure.msg() + ': ' + failure.detail }
}

pub fn deserialize_optional_status_code(value Number) Number {
	if value.present && value.value >= 100 && value.value <= 999 { return value }
	return Number{}
}

fn http_status_error(host &Host, status int, body &string) CompletionError {
	core := host.core.get()
	category := core.api.classify_status(core.id, status, body)
	return CompletionError{
		kind:            .provider_response
		status:          some_number(u64(status))
		detail:          body.clone()
		category:        category.kind
		category_tokens: category.tokens
	}
}

pub fn (failure ApiError) into_completion_error(host &Host) CompletionError {
	core := host.core.get()
	if cloud := core.api.decode_cloud_error(core.id, &failure.body) {
		mut status := failure.status
		if cloud.code.starts_with('upstream_http_') {
			upstream := deserialize_optional_status_code(cloud.upstream_status)
			if upstream.present {
				status = int(upstream.value)
			} else if !cloud.code.ends_with('_error') {
				// A status embedded in the code is used only when no valid JSON
				// status exists and the code is not the generic *_error form.
				// BEGIN translated source comments L456-L457
				// Use the status encoded in a code such as upstream_http_429 when a valid
				// JSON upstream_status did not already take precedence.
				// END translated source comments
				suffix := cloud.code['upstream_http_'.len..]
				if numeric_status := parse_status(&suffix) { status = numeric_status }
			}
			category := core.api.classify_status(core.id, status, &cloud.message)
			return CompletionError{
				kind:            .provider_response
				status:          some_number(u64(status))
				error_code:      some_text(cloud.code.clone())
				detail:          cloud.message.clone()
				retry_after:     cloud.retry_after
				category:        category.kind
				category_tokens: category.tokens
			}
		}
		category := core.api.classify_status(core.id, status, &cloud.message)
		return CompletionError{
			kind:            .provider_response
			status:          some_number(u64(status))
			error_code:      some_text(cloud.code.clone())
			detail:          cloud.message.clone()
			category:        category.kind
			category_tokens: category.tokens
		}
	}
	return http_status_error(host, failure.status, &failure.body)
}

fn parse_status(text &string) ?int {
	if text.len == 0 { return none }
	mut start := 0
	if (*text)[0] == `+` { start = 1 }
	if start == text.len { return none }
	mut value := u64(0)
	for i in start .. text.len {
		if (*text)[i] < `0` || (*text)[i] > `9` { return none }
		value = value * 10 + u64((*text)[i] - `0`)
		if value > 65535 { return none }
	}
	valid := deserialize_optional_status_code(some_number(value))
	if !valid.present { return none }
	return int(valid.value)
}

pub fn (failure ResponseStreamError) into_completion_error(provider string) CompletionError {
	return CompletionError{
		kind:     if failure.kind == .read { .api_read_response } else { .deserialize_response }
		provider: provider
		detail:   failure.detail.clone()
	}
}

fn other_error(detail string) CompletionError {
	return CompletionError{ kind: .other, detail: detail }
}

fn stream_ended_error(provider &string) CompletionError {
	return CompletionError{ kind: .stream_ended_unexpectedly, provider: provider.clone(), detail: 'stream ended unexpectedly' }
}

fn copy_client_error(value &ClientApiError) ClientApiError {
	return ClientApiError{ kind: value.kind, status: value.status, body: value.body.clone(), detail: value.detail.clone() }
}

fn copy_request_error(value &LlmRequestError) LlmRequestError {
	return LlmRequestError{ kind: value.kind, token_error: copy_client_error(&value.token_error), detail: value.detail.clone() }
}
