// SPDX-License-Identifier: GPL-3.0-or-later
module chatcompletion

import strconv

// Error envelopes take precedence over events. Reject unrelated objects rather
// than silently decoding a lenient but empty event.
pub fn deserialize_response[E](text &string, decode_error fn (&JsonValue) !E) !ResponseStreamResult[E] {
	value := parse_json(text)!
	fields := value.object() or { return error('unrecognized chat completion stream chunk: ${value.text}') }
	if problem := field(&fields, 'error') {
		if !problem.is_null() {
			return ResponseStreamResult[E]{ error: decode_error(&problem)! }
		}
	}
	if 'choices' !in fields && 'usage' !in fields {
		return error('unrecognized chat completion stream chunk: ${value.text}')
	}
	return ResponseStreamResult[E]{ event: deserialize_event(&value)! }
}

pub fn decode_response(text &string) !ResponseStreamResult[ResponseStreamError] {
	return deserialize_response[ResponseStreamError](text, deserialize_error)
}

pub fn deserialize_error(value &JsonValue) !ResponseStreamError {
	fields := value.object()!
	mut code := ?string(none)
	if raw := field(&fields, 'code') { code = deserialize_error_code(&raw) }
	return ResponseStreamError{
		code:       code
		error_type: (optional_string(&fields, 'type')!).value
		message:    required_string(&fields, 'message')!
	}
}

pub fn deserialize_error_code(value &JsonValue) ?string {
	if text := value.as_string() { return text }
	if value.text.len > 0 && (value.text[0] == `-` || (value.text[0] >= `0` && value.text[0] <= `9`)) {
		return value.text.clone()
	}
	return none
}

pub fn deserialize_event(value &JsonValue) !ResponseStreamEvent {
	fields := value.object()!
	mut choices := []ChoiceDelta{}
	// Missing or explicit null uses Vec::default(), matching null_as_default.
	if raw := field(&fields, 'choices') {
		for item in null_as_default(&raw)! { choices << deserialize_choice(&item)! }
	}
	mut usage := ?Usage(none)
	if raw := field(&fields, 'usage') {
		if !raw.is_null() { usage = deserialize_usage(&raw)! }
	}
	return ResponseStreamEvent{ choices: choices, usage: usage }
}

fn null_as_default(value &JsonValue) ![]JsonValue {
	if value.is_null() { return []JsonValue{} }
	return value.array()
}

fn deserialize_choice(value &JsonValue) !ChoiceDelta {
	fields := value.object()!
	index := (optional_u64(&fields, 'index')!).value or { u64(0) }
	if index > u64(0xffffffff) { return error('choice index exceeds u32') }
	mut delta := ?ResponseMessageDelta(none)
	if raw := field(&fields, 'delta') {
		if !raw.is_null() { delta = deserialize_delta(&raw)! }
	}
	return ChoiceDelta{ index: u32(index), delta: delta, finish_reason: (optional_string(&fields, 'finish_reason')!).value }
}

fn deserialize_delta(value &JsonValue) !ResponseMessageDelta {
	fields := value.object()!
	mut content := ?ResponseContent(none)
	if raw := field(&fields, 'content') {
		if !raw.is_null() { content = deserialize_content(&raw)! }
	}
	mut calls := ?[]ToolCallChunk(none)
	if raw := field(&fields, 'tool_calls') {
		if !raw.is_null() {
			mut chunks := []ToolCallChunk{}
			for item in raw.array()! { chunks << deserialize_tool_call(&item)! }
			calls = chunks
		}
	}
	mut details := ?JsonValue(none)
	if raw := field(&fields, 'reasoning_details') {
		if !raw.is_null() { details = raw }
	}
	return ResponseMessageDelta{
		content:           content
		refusal:           (optional_string(&fields, 'refusal')!).value
		reasoning:         (optional_string(&fields, 'reasoning')!).value
		reasoning_content: (optional_string(&fields, 'reasoning_content')!).value
		tool_calls:        calls
		reasoning_details: details
	}
}

pub fn deserialize_content(value &JsonValue) !ResponseContent {
	if value.text.starts_with('[') {
		mut parts := []ResponseContentPart{}
		for item in value.array()! {
			fields := item.object()!
			kind := required_string(&fields, 'type')!
			match kind {
				'text' { parts << ResponseContentPart{ text: required_string(&fields, 'text')! } }
				'thinking' {
					raw := field(&fields, 'thinking') or { return error('missing thinking field') }
					mut thinking := []ResponseThinkingPart{}
					for fragment in raw.array()! {
						entry := fragment.object()!
						if required_string(&entry, 'type')! != 'text' {
							return error('unknown thinking fragment type')
						}
						thinking << ResponseThinkingPart{ text: required_string(&entry, 'text')! }
					}
					parts << ResponseContentPart{ kind: .thinking, thinking: thinking }
				}
				else { return error('unknown content part type ${kind}') }
			}
		}
		return ResponseContent{ is_parts: true, parts: parts }
	}
	return ResponseContent{ text: value.as_string() or { return error('expected content string or array') } }
}

pub fn lenient_index(value &JsonValue) !OptionalIndex {
	if value.is_null() { return OptionalIndex{} }
	// Rust deserializes an i64 before attempting usize::try_from.
	text := &value.text
	if text.len == 0 { return error('expected signed integer tool index') }
	for i, c in text.bytes() {
		if i == 0 && c == `-` { continue }
		if c < `0` || c > `9` { return error('expected signed integer tool index') }
	}
	negative := text.starts_with('-')
	digits := if negative { (*text)[1..] } else { text.clone() }
	limit := if negative { '9223372036854775808' } else { '9223372036854775807' }
	if digits.len > limit.len || (digits.len == limit.len && digits > limit) {
		return error('tool index exceeds i64')
	}
	index := strconv.parse_int(*text, 10, 64)!
	if index < 0 { return OptionalIndex{} }
	return OptionalIndex{ value: u64(index) }
}

fn deserialize_tool_call(value &JsonValue) !ToolCallChunk {
	fields := value.object()!
	mut index := ?u64(none)
	if raw := field(&fields, 'index') { index = (lenient_index(&raw)!).value }
	mut function := ?FunctionChunk(none)
	if raw := field(&fields, 'function') {
		if !raw.is_null() {
			f := raw.object()!
			function = FunctionChunk{
				name:              (optional_string(&f, 'name')!).value
				arguments:         (optional_string(&f, 'arguments')!).value
				thought_signature: (optional_string(&f, 'thought_signature')!).value
			}
		}
	}
	return ToolCallChunk{ index: index, id: (optional_string(&fields, 'id')!).value, function: function }
}

fn deserialize_usage(value &JsonValue) !Usage {
	fields := value.object()!
	mut details := ?PromptTokensDetails(none)
	if raw := field(&fields, 'prompt_tokens_details') {
		if !raw.is_null() {
			f := raw.object()!
			details = PromptTokensDetails{
				cached_tokens:      (optional_u64(&f, 'cached_tokens')!).value
				cache_write_tokens: (optional_u64(&f, 'cache_write_tokens')!).value
			}
		}
	}
	return Usage{
		prompt_tokens:         (optional_u64(&fields, 'prompt_tokens')!).value
		completion_tokens:     (optional_u64(&fields, 'completion_tokens')!).value
		total_tokens:          (optional_u64(&fields, 'total_tokens')!).value
		prompt_tokens_details: details
	}
}
