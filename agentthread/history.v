// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

import math

pub struct ByteBudget {
pub mut:
	value int
}

fn min[T](a T, b T) T { return if a < b { a } else { b } }

fn max[T](a T, b T) T { return if a > b { a } else { b } }

fn saturating_add(a u64, b u64) u64 { return if ~u64(0) - a < b { ~u64(0) } else { a + b } }

fn saturating_sub(a u64, b u64) u64 { return if a < b { 0 } else { a - b } }

pub fn total_input_tokens(usage TokenUsage) u64 {
	return saturating_add(saturating_add(usage.input_tokens, usage.cache_creation_input_tokens), usage.cache_read_input_tokens)
}

pub fn (usage TokenUsage) total_tokens() u64 {
	return usage.input_tokens + usage.output_tokens + usage.cache_read_input_tokens + usage.cache_creation_input_tokens
}

pub fn compaction_input_capacity(input_limit u64, combined_limit ?u64, output_limit ?u64) u64 {
	if combined := combined_limit {
		return min(input_limit, saturating_sub(combined, output_limit or { u64(0) }))
	}
	return input_limit
}

pub fn auto_compact_threshold_token_count(threshold AutoCompactThreshold, maximum u64) u64 {
	match threshold.kind {
		.tokens_used { return threshold.tokens }
		.tokens_remaining { return saturating_add(saturating_sub(maximum, threshold.tokens), 1) }
		.percentage {
			value := math.ceil(f64(maximum) * threshold.percentage)
			if value <= 0 || math.is_nan(value) { return 0 }
			if value >= f64(~u64(0)) { return ~u64(0) }
			return u64(value)
		}
	}
}

pub fn (threshold AutoCompactThreshold) str() string {
	return match threshold.kind {
		.tokens_used { threshold.tokens.str() }
		.tokens_remaining { '-${threshold.tokens}' }
		.percentage {
			value := (threshold.percentage * 100).str()
			'${if value.ends_with('.0') { value[..value.len - 2] } else { value }}%'
		}
	}
}

pub fn user_message_byte_len(message &RequestMessage) int {
	mut size := 0
	for part in message.content {
		if part.kind == .text {
			size += part.text.len
		} else if part.kind == .image {
			size += part.image.source.len
		}
	}
	return size
}

pub fn take_text_within_byte_budget(text string, mut remaining_bytes ByteBudget) ?string {
	if text.len == 0 || remaining_bytes.value == 0 { return none }
	if text.len <= remaining_bytes.value {
		remaining_bytes.value -= text.len
		return text.clone()
	}
	mut end := min(remaining_bytes.value, text.len)
	for end > 0 && end < text.len && (text[end] & 0xc0) == 0x80 { end-- }
	remaining_bytes.value = 0
	if end == 0 { return none }
	return text[..end].clone()
}

pub fn truncate_user_message_to_byte_budget(message &RequestMessage, budget int) ?RequestMessage {
	mut remaining := ByteBudget{ value: budget }
	mut content := []RequestContent{}
	for item in message.content {
		if item.kind == .text {
			fits := item.text.len <= remaining.value
			if text := take_text_within_byte_budget(item.text, mut remaining) {
				content << RequestContent{ kind: .text, text: text }
			}
			if !fits { break }
		} else if item.kind == .image {
			if item.image.source.len > remaining.value { break }
			remaining.value -= item.image.source.len
			content << item.clone()
		}
	}
	if content.len == 0 { return none }
	mut result := message.clone()
	result.content = content
	return result
}

pub fn latest_compaction_message_ix_before(messages &[]Message, end_ix int) ?int {
	mut ix := min(end_ix, messages.len)
	for ix > 0 {
		ix--
		if messages[ix].kind == .compaction { return ix }
	}
	return none
}

pub fn retained_user_request_messages_before(messages &[]Message, compaction_ix int) []RequestMessage {
	mut remaining := compaction_retained_user_messages_byte_budget
	mut retained := []RequestMessage{}
	mut ix := min(compaction_ix, messages.len)
	for ix > 0 {
		ix--
		message := messages[ix].clone()
		if message.kind != .user || message.user.content.len == 0 { continue }
		request := message.user.to_request()
		size := user_message_byte_len(&request)
		if size <= remaining {
			remaining -= size
			retained << request
		} else {
			if remaining > 0 {
				if truncated := truncate_user_message_to_byte_budget(&request, remaining) {
					retained << truncated
				}
			}
			break
		}
	}
	retained.reverse_in_place()
	return retained
}

pub fn extend_request_history_until(messages &[]Message, mut request_messages []RequestMessage, end_index int) {
	end_ix := min(end_index, messages.len)
	if ix := latest_compaction_message_ix_before(messages, end_ix) {
		if messages[ix].compaction.kind == .summary {
			request_messages << retained_user_request_messages_before(messages, ix)
		}
		for message in messages[ix..end_ix] { request_messages << message.to_request() }
	} else {
		for message in messages[..end_ix] { request_messages << message.to_request() }
	}
}

pub fn context_usage_from_history(messages &[]Message, request_token_usage map[string]TokenUsage) ?TokenUsage {
	mut ix := messages.len
	for ix > 0 {
		ix--
		if messages[ix].kind != .user { continue }
		if usage := request_token_usage[messages[ix].user.id] {
			if compaction_ix := latest_compaction_message_ix_before(messages, messages.len) {
				if compaction_ix > ix { return none }
			}
			return usage
		}
	}
	return none
}

pub fn subagent_partial_output_from_messages(messages &[]Message, pending_message ?AgentMessage) string {
	mut user_ix := -1
	for ix, message in messages { if message.kind == .user { user_ix = ix } }
	if user_ix < 0 { return '' }
	mut candidates := []AgentMessage{}
	if pending := pending_message { candidates << pending.clone() }
	mut ix := messages.len
	for ix > user_ix + 1 {
		ix--
		if messages[ix].kind == .agent { candidates << messages[ix].agent.clone() }
	}
	mut output := []string{}
	for message in candidates {
		mut text := ''
		for content in message.content { if content.kind == .text { text += content.text } }
		if text == '' { continue }
		chars := text.runes()
		output << chars[max(0, chars.len - 4096)..].string()
		if output.len == 3 { break }
	}
	output.reverse_in_place()
	return output.join('\n\n')
}

pub fn build_thread_title_request(thread_id string, messages &[]Message, temperature ?f32, title_prompt string) CompletionRequest {
	mut request := CompletionRequest{ thread_id: thread_id, intent: .thread_summarization, temperature: temperature }
	extend_request_history_until(messages, mut request.messages, messages.len)
	request.messages << RequestMessage{ role: .user, content: [RequestContent{ kind: .text, text: title_prompt }] }
	return request
}

pub fn (strategy RetryStrategy) delay_after(failure &CompletionError, attempt u8) ?u64 {
	if attempt == 0 || attempt > strategy.max_attempts() { return none }
	if strategy.kind == .fixed_delay { return strategy.delay_ms }
	if int(attempt) <= failure.retry_delays.len { return failure.retry_delays[int(attempt) - 1] }
	return none
}

pub fn (strategy RetryStrategy) max_attempts() u8 {
	return if strategy.kind == .exponential_backoff {
		max_retry_attempts
	} else {
		strategy.attempts
	}
}

pub fn retry_strategy_for(failure &CompletionError) ?RetryStrategy {
	return match failure.kind {
		.provider_rejection, .rate_limit, .server_error, .overloaded, .prompt_too_large {
			if !failure.transient { return none }
			if delay := failure.retry_after_ms {
				RetryStrategy{ kind: .fixed_delay, delay_ms: delay, attempts: max_retry_attempts }
			} else {
				RetryStrategy{ kind: .exponential_backoff }
			}
		}
		.api_read_response, .http_send, .deserialize_response {
			RetryStrategy{ kind: .fixed_delay, delay_ms: base_retry_delay_ms, attempts: 3 }
		}
		.serialize_request, .build_request_body, .stream_ended_unexpectedly {
			RetryStrategy{ kind: .fixed_delay, delay_ms: base_retry_delay_ms, attempts: 1 }
		}
		.other { RetryStrategy{ kind: .fixed_delay, delay_ms: base_retry_delay_ms, attempts: 2 } }
		else { return none }
	}
}

pub fn validate_content_block(value &ContentBlock) ! {
	match value.kind {
		'text', 'image', 'audio', 'resource_link' {}
		'resource' {
			if value.resource_kind !in ['text', 'blob'] {
				return error('Native agent does not support this embedded resource variant')
			}
		}
		else { return error('Native agent does not support this content block variant') }
	}
}

pub fn user_message_content_from_content_block(value &ContentBlock) !UserMessageContent {
	validate_content_block(value)!
	return match value.kind {
		'text' { UserMessageContent{ kind: .text, text: value.text.clone() } }
		'image' {
			UserMessageContent{ kind: .image, image: ModelImage{ source: value.data.clone(), byte_count: value.data.len } }
		}
		'audio' { user_message_content_from_str('[audio]') }
		'resource_link' {
			if mention := value.mention {
				UserMessageContent{ kind: .mention, uri: mention.clone() }
			} else {
				user_message_content_from_str('[${value.name}](${value.uri})')
			}
		}
		else {
			if value.resource_kind == 'blob' {
				user_message_content_from_str('[blob]')
			} else if mention := value.mention {
				UserMessageContent{ kind: .mention, uri: mention.clone(), text: value.text.clone() }
			} else {
				user_message_content_from_str(code_block(value.uri, value.text))
			}
		}
	}
}

pub fn (content &UserMessageContent) to_content_block() ContentBlock {
	return match content.kind {
		.text { ContentBlock{ kind: 'text', text: content.text.clone() } }
		.image {
			ContentBlock{ kind: 'image', data: content.image.source.clone(), mime_type: 'image/png' }
		}
		else {
			ContentBlock{ kind: 'resource', resource_kind: 'text', uri: content.uri.uri.clone(), text: content.text.clone(), mention: content.uri.clone() }
		}
	}
}
