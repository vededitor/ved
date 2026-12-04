// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

pub fn decode_response_error(value &JsonValue) !ResponseError {
	fields := value.object()!
	mut code := optional_string(&fields, 'code')!
	mut error_type := optional_string(&fields, 'type')!
	return ResponseError{ code: code.take(), error_type: error_type.take(), message: required_string(&fields, 'message')!, param: optional_json(&fields, 'param') }
}

fn decode_partial_error(fields &map[string]JsonValue) !PartialResponseError {
	mut code := optional_string(fields, 'code')!
	mut error_type := optional_string(fields, 'type')!
	mut message := optional_string(fields, 'message')!
	return PartialResponseError{ code: code.take(), error_type: error_type.take(), message: message.take(), param: optional_json(fields, 'param') }
}

pub fn decode_generic_error_payload(value &JsonValue) !GenericStreamErrorPayload {
	fields := value.object()!
	mut nested := ?PartialResponseError(none)
	if raw := optional_json(&fields, 'error') {
		inner := raw.object()!
		nested = decode_partial_error(&inner)!
	}
	return GenericStreamErrorPayload{ top_level: decode_partial_error(&fields)!, error_value: nested }
}

fn prefer_string(first ?string, second ?string) ?string {
	if value := first { return value }
	return second
}

fn prefer_json(first ?JsonValue, second ?JsonValue) ?JsonValue {
	if value := first { return value }
	return second
}

pub fn (payload GenericStreamErrorPayload) into_response_error() ResponseError {
	nested := payload.error_value or { PartialResponseError{} }
	return ResponseError{
		code:       prefer_string(payload.top_level.code, nested.code)
		error_type: prefer_string(payload.top_level.error_type, nested.error_type)
		message:    prefer_string(payload.top_level.message, nested.message) or { '' }
		param:      prefer_json(payload.top_level.param, nested.param)
	}
}

pub fn decode_usage(value &JsonValue) !ResponseUsage {
	fields := value.object()!
	input_tokens := optional_number(&fields, 'input_tokens')!
	output_tokens := optional_number(&fields, 'output_tokens')!
	total_tokens := optional_number(&fields, 'total_tokens')!
	mut cached := u64(0)
	mut reasoning := u64(0)
	if raw := field(&fields, 'input_tokens_details') {
		details := raw.object()!
		cached = default_number(&details, 'cached_tokens')!
	}
	if raw := field(&fields, 'output_tokens_details') {
		details := raw.object()!
		reasoning = default_number(&details, 'reasoning_tokens')!
	}
	return ResponseUsage{ input_tokens: input_tokens.value, input_tokens_details: ResponseInputTokensDetails{ cached_tokens: cached }, output_tokens: output_tokens.value, output_tokens_details: ResponseOutputTokensDetails{ reasoning_tokens: reasoning }, total_tokens: total_tokens.value }
}

pub fn decode_output_item(value &JsonValue) !ResponseOutputItem {
	fields := value.object()!
	kind := required_string(&fields, 'type')!
	match kind {
		'message' {
			mut id := optional_string(&fields, 'id')!
			mut role := optional_string(&fields, 'role')!
			mut status := optional_string(&fields, 'status')!
			mut phase := optional_string(&fields, 'phase')!
			return ResponseOutputItem{ kind: .message, message: ResponseOutputMessage{ id: id.take(), content: default_array(&fields, 'content')!, role: role.take(), status: status.take(), phase: phase.take() } }
		}
		'function_call' {
			mut id := optional_string(&fields, 'id')!
			mut call_id := optional_string(&fields, 'call_id')!
			mut name := optional_string(&fields, 'name')!
			mut status := optional_string(&fields, 'status')!
			return ResponseOutputItem{ kind: .function_call, function_call: ResponseFunctionToolCall{ id: id.take(), arguments: default_string(&fields, 'arguments')!, call_id: call_id.take(), name: name.take(), status: status.take() } }
		}
		'custom_tool_call' {
			mut id := optional_string(&fields, 'id')!
			mut call_id := optional_string(&fields, 'call_id')!
			mut name := optional_string(&fields, 'name')!
			mut status := optional_string(&fields, 'status')!
			return ResponseOutputItem{ kind: .custom_tool_call, custom_tool_call: ResponseCustomToolCall{ id: id.take(), input: default_string(&fields, 'input')!, call_id: call_id.take(), name: name.take(), status: status.take() } }
		}
		'reasoning' {
			mut id := optional_string(&fields, 'id')!
			mut encrypted := optional_string(&fields, 'encrypted_content')!
			mut status := optional_string(&fields, 'status')!
			raw_summary := default_array(&fields, 'summary')!
			mut summary := []ReasoningSummaryPart{cap: raw_summary.len}
			for i in 0 .. raw_summary.len {
				entry := raw_summary[i].object()!
				entry_kind := required_string(&entry, 'type')!
				if entry_kind == 'summary_text' {
					summary << ReasoningSummaryPart{ text: required_string(&entry, 'text')! }
				} else {
					summary << ReasoningSummaryPart{ kind: .unknown }
				}
			}
			content := default_array(&fields, 'content')!
			return ResponseOutputItem{ kind: .reasoning, reasoning: ResponseReasoningItem{ id: id.take(), summary: summary, content: decode_reasoning_content(&content)!, encrypted_content: encrypted.take(), status: status.take() } }
		}
		'compaction' {
			return ResponseOutputItem{ kind: .compaction, compaction: decode_compaction_item(value)! }
		}
		else { return ResponseOutputItem{ kind: .unknown } }
	}
}

pub fn decode_response_summary(value &JsonValue) !ResponseSummary {
	fields := value.object()!
	mut id := optional_string(&fields, 'id')!
	mut status := optional_string(&fields, 'status')!
	mut incomplete := ?ResponseIncompleteDetails(none)
	if raw := optional_json(&fields, 'incomplete_details') {
		details := raw.object()!
		mut reason := optional_string(&details, 'reason')!
		incomplete = ResponseIncompleteDetails{ reason: reason.take() }
	}
	mut failure := ?ResponseError(none)
	if raw := optional_json(&fields, 'error') { failure = decode_response_error(&raw)! }
	mut usage := ?ResponseUsage(none)
	if raw := optional_json(&fields, 'usage') { usage = decode_usage(&raw)! }
	raw_output := default_array(&fields, 'output')!
	mut output := []ResponseOutputItem{cap: raw_output.len}
	for i in 0 .. raw_output.len { output << decode_output_item(&raw_output[i])! }
	mut tier := ?ServiceTier(none)
	if raw := optional_json(&fields, 'service_tier') {
		text := raw.as_string() or { return error('expected service_tier string') }
		tier = parse_tier(&text)!
	}
	return ResponseSummary{ id: id.take(), status: status.take(), incomplete_details: incomplete, error_value: failure, usage: usage, output: output, service_tier: tier }
}

pub fn decode_compacted_response(value &JsonValue) !CompactedResponse {
	fields := value.object()!
	mut usage := ResponseUsage{}
	if raw := field(&fields, 'usage') { usage = decode_usage(&raw)! }
	return CompactedResponse{ id: default_string(&fields, 'id')!, created_at: default_number(&fields, 'created_at')!, object: default_string(&fields, 'object')!, output: required_array(&fields, 'output')!, usage: usage }
}
