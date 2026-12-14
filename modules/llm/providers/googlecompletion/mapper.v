// SPDX-License-Identifier: GPL-3.0-or-later
module googlecompletion

import rand

pub struct GoogleEventMapper implements Owned {
mut:
	usage               UsageMetadata
	previous_hops_usage ?UsageMetadata
	stop_emitted        bool
}

pub fn new_mapper() GoogleEventMapper { return GoogleEventMapper{} }

pub struct UuidGenerator {}

pub fn (mut _ UuidGenerator) next_id() string { return rand.uuid_v4().replace('-', '') }

pub fn (mut mapper GoogleEventMapper) map_event(event GenerateContentResponse) []CompletionEvent {
	mut ids := UuidGenerator{}
	return mapper.map_event_with_ids(event, mut ids)
}

pub fn (mut mapper GoogleEventMapper) map_event_with_ids(event GenerateContentResponse, mut ids IdGenerator) []CompletionEvent {
	mut events := []CompletionEvent{}
	mut wants_tool := false
	mut reason := ?StopReason(none)
	mut refusal := RefusalDetails{}
	if metadata := event.usage_metadata {
		mut usage := metadata
		if previous := mapper.previous_hops_usage { add_previous_hops_usage(mut usage, &previous) }
		update_usage(mut mapper.usage, &usage)
		// Streamed chunks carry an empty `usageMetadata` until the final one.
		// Reporting usage before the prompt count is known would show zero context.
		if mapper.usage.prompt_token_count != none {
			events << CompletionEvent{ kind: .usage_update, usage: convert_usage(&mapper.usage) }
		}
	}
	if feedback := event.prompt_feedback {
		if block_reason := feedback.block_reason {
			if block_reason !in ['SAFETY', 'OTHER', 'BLOCKLIST', 'PROHIBITED_CONTENT', 'IMAGE_SAFETY'] {
				eprintln('Unexpected Google block_reason: ${block_reason}')
			}
			if !mapper.stop_emitted {
				mapper.stop_emitted = true
				events << CompletionEvent{ kind: .stop, stop_reason: .refusal, refusal: refusal_details(&block_reason, &feedback.safety_ratings, .input) }
			}
			return events
		}
	}
	for candidate in event.candidates {
		if finish := candidate.finish_reason {
			if finish == 'CONTINUATION' {
				// A long decode continues in another request, whose counts start over.
				mapper.previous_hops_usage = mapper.usage
			} else {
				reason = match finish {
					'STOP' { StopReason.end_turn }
					'MAX_TOKENS' { StopReason.max_tokens }
					'SAFETY', 'RECITATION', 'LANGUAGE', 'OTHER', 'BLOCKLIST', 'PROHIBITED_CONTENT',
					'SPII', 'MALFORMED_FUNCTION_CALL', 'IMAGE_SAFETY', 'IMAGE_PROHIBITED_CONTENT',
					'IMAGE_OTHER', 'NO_IMAGE', 'IMAGE_RECITATION', 'UNEXPECTED_TOOL_CALL',
					'TOO_MANY_TOOL_CALLS', 'MISSING_THOUGHT_SIGNATURE', 'MALFORMED_RESPONSE' {
						refusal = refusal_details(&finish, &candidate.safety_ratings, .output)
						StopReason.refusal
					}
					else {
						eprintln('Unexpected google finish_reason: ${finish}')
						StopReason.end_turn
					}
				}
			}
		}
		for part in candidate.content.parts {
			match part.kind {
				.text {
					signature := copy_signature(part.thought_signature)
					if part.thought {
						if part.text.len > 0 || signature != none {
							events << CompletionEvent{ kind: .thinking, text: part.text.clone(), signature: signature }
						}
					} else {
						if signed := signature {
							events << CompletionEvent{ kind: .thinking, signature: signed.clone() }
						}
						if part.text.len > 0 {
							events << CompletionEvent{ kind: .text, text: part.text.clone() }
						}
					}
				}
				.inline_data, .function_response {}
				.function_call {
					wants_tool = true
					id := if existing := part.id {
						existing.clone()
					} else {
						part.name + '-' + ids.next_id()
					}
					// Normalize empty string signatures to None
					events << CompletionEvent{
						kind:     .tool_use
						tool_use: ToolUse{
							id:                id
							name:              shared_text(part.name.clone())
							is_input_complete: true
							input:             part.args.clone()
							raw_input:         part.args.raw.clone()
							thought_signature: copy_signature(part.thought_signature)
						}
					}
				}
			}
		}
	}
	// Even when Gemini wants to use a Tool, the API
	// responds with `finish_reason: STOP`
	if wants_tool { reason = StopReason.tool_use }
	if stop := reason {
		if !mapper.stop_emitted {
			mapper.stop_emitted = true
			events << CompletionEvent{ kind: .stop, stop_reason: stop, refusal: refusal }
		}
	}
	return events
}

pub fn refusal_details(reason &string, ratings &[]SafetyRating, stage RefusalStage) RefusalDetails {
	mut categories := []string{}
	for rating in ratings {
		if blocked := rating.blocked {
			if blocked { categories << rating.category.clone() }
		}
	}
	return RefusalDetails{ reason: reason.clone(), categories: categories, stage: stage }
}

/// Later long decode hops count everything generated so far as input again. That's already in
/// the output counts, so the first hop's input counts are kept to avoid overstating the context.
pub fn add_previous_hops_usage(mut usage UsageMetadata, previous_hops_usage &UsageMetadata) {
	usage.prompt_token_count = previous_hops_usage.prompt_token_count
	usage.cached_content_token_count = previous_hops_usage.cached_content_token_count
	if count := usage.candidates_token_count {
		usage.candidates_token_count = count + (previous_hops_usage.candidates_token_count or { 0 })
	}
	if count := usage.thoughts_token_count {
		usage.thoughts_token_count = count + (previous_hops_usage.thoughts_token_count or { 0 })
	}
}

pub fn update_usage(mut usage UsageMetadata, fresh &UsageMetadata) {
	if count := fresh.prompt_token_count { usage.prompt_token_count = count }
	if count := fresh.cached_content_token_count { usage.cached_content_token_count = count }
	if count := fresh.candidates_token_count { usage.candidates_token_count = count }
	if count := fresh.tool_use_prompt_token_count { usage.tool_use_prompt_token_count = count }
	if count := fresh.thoughts_token_count { usage.thoughts_token_count = count }
	if count := fresh.total_token_count { usage.total_token_count = count }
}

pub fn convert_usage(usage &UsageMetadata) TokenUsage {
	prompt := usage.prompt_token_count or { 0 }
	cached := usage.cached_content_token_count or { 0 }
	return TokenUsage{ input_tokens: prompt - cached, output_tokens: (usage.candidates_token_count or { 0 }) + (usage.thoughts_token_count or { 0 }), cache_read_input_tokens: cached }
}

pub struct GoogleMappedStream implements Owned {
mut:
	mapper  GoogleEventMapper
	source  ResponseStream
	pending []CompletionEvent
	index   int
	ended   bool
}

// Consuming the mapper and stream preserves the Rust move into try_unfold.
pub fn (mapper GoogleEventMapper) map_stream(source ResponseStream) GoogleMappedStream {
	return GoogleMappedStream{ mapper: mapper, source: source }
}

pub fn (mut stream GoogleMappedStream) next() ?CompletionEvent {
	for {
		if stream.index < stream.pending.len {
			item := stream.pending[stream.index].clone()
			stream.index++
			return item
		}
		if stream.ended { return none }
		item := stream.source.next()
		match item.kind {
			.response {
				stream.pending = stream.mapper.map_event(item.response)
				stream.index = 0
			}
			.error {
				stream.ended = true
				return CompletionEvent{ kind: .error, error: item.error }
			}
			.end {
				stream.ended = true
				if !stream.mapper.stop_emitted {
					return CompletionEvent{ kind: .error, error: 'StreamEndedUnexpectedly: Google' }
				}
				return none
			}
		}
	}
	return none
}
