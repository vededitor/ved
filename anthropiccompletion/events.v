// SPDX-License-Identifier: GPL-3.0-or-later
module anthropiccompletion

import sync.arc

pub fn (mut mapper AnthropicEventMapper) map_event(event WireEvent) []CompletionEvent {
	wire := &event
	match wire.kind {
		.content_block_start {
			match wire.block_kind {
				.text { return [CompletionEvent{ kind: .text, text: wire.text.clone() }] }
				.thinking { return [CompletionEvent{ kind: .thinking, text: wire.text.clone() }] }
				.redacted_thinking {
					return [CompletionEvent{ kind: .redacted_thinking, text: wire.text.clone() }]
				}
				.tool_use {
					mapper.tool_uses_by_index[wire.index] = RawToolUse{ id: wire.id.clone(), name: wire.name.clone() }
					return []CompletionEvent{}
				}
				.compaction_summary {
					mut events := [CompletionEvent{ kind: .compaction_started }]
					mut compaction := if existing := lookup_compaction(&mapper, wire.index) {
						existing.clone()
					} else {
						RawCompaction{}
					}
					if encrypted := owned_option(wire.encrypted_content) {
						if encrypted.len > 0 {
							compaction.encrypted_content = EncryptedContent{ present: true, values: [arc.new(encrypted.clone())] }
						}
					}
					if content := owned_option(wire.content) {
						if content.len > 0 {
							compaction.summary += content
							events << CompletionEvent{ kind: .compaction_summary_delta, text: content.clone() }
						}
					}
					mapper.compactions_by_index[wire.index] = compaction
					return events
				}
				else { return []CompletionEvent{} }
			}
		}
		.content_block_delta {
			match wire.delta_kind {
				.text { return [CompletionEvent{ kind: .text, text: wire.text.clone() }] }
				.thinking { return [CompletionEvent{ kind: .thinking, text: wire.text.clone() }] }
				.signature { return [CompletionEvent{ kind: .thinking, signature: wire.text.clone() }] }
				.compaction {
					if existing := lookup_compaction(&mapper, wire.index) {
						mut compaction := existing.clone()
						if encrypted := owned_option(wire.encrypted_content) {
							if encrypted.len > 0 {
								compaction.encrypted_content = EncryptedContent{ present: true, values: [arc.new(encrypted.clone())] }
							}
						}
						mut events := []CompletionEvent{}
						if content := owned_option(wire.content) {
							if content.len > 0 {
								compaction.summary += content
								events << CompletionEvent{ kind: .compaction_summary_delta, text: content.clone() }
							}
						}
						mapper.compactions_by_index[wire.index] = compaction
						return events
					}
					return [failure_event('Anthropic streamed a compaction delta before starting its content block')]
				}
				.input_json {
					if existing := lookup_tool(&mapper, wire.index) {
						mut tool := existing.clone()
						tool.input_json += wire.text
						mapper.tool_uses_by_index[wire.index] = tool.clone()
						fixed := mapper.host.fix_streamed_json(&tool.input_json) or { return []CompletionEvent{} }
						input := mapper.host.parse_json(&fixed) or { return []CompletionEvent{} }
						return [CompletionEvent{ kind: .tool_use, id: tool.id.clone(), name: tool.name.clone(), input: input, raw_input: tool.input_json.clone(), is_input_complete: false }]
					}
					return []CompletionEvent{}
				}
			}
		}
		.content_block_stop {
			if stored := lookup_compaction(&mapper, wire.index) {
				compaction := stored.clone()
				mapper.compactions_by_index.delete(wire.index)
				if compaction.summary.len == 0 {
					return [CompletionEvent{ kind: .compaction_failed }]
				}
				mut state := OptionalProviderState{}
				if compaction.encrypted_content.present {
					state = optional_provider_state(provider_compaction_state_from_encrypted_content(mapper.compaction_state_owner.clone(), compaction.encrypted_content.values[0].clone()))
				}
				return [CompletionEvent{ kind: .compaction_finished, context: CompactedContext{ content: compaction.summary.clone(), provider_state: state } }]
			}
			if stored := lookup_tool(&mapper, wire.index) {
				tool := stored.clone()
				mapper.tool_uses_by_index.delete(wire.index)
				input_json := trim_unicode(&tool.input_json)
				input := mapper.host.parse_tool_arguments(&input_json) or {
					return [CompletionEvent{ kind: .tool_use_json_parse_error, id: tool.id.clone(), name: tool.name.clone(), raw_input: input_json.clone(), json_parse_error: err.msg() }]
				}
				return [CompletionEvent{ kind: .tool_use, id: tool.id.clone(), name: tool.name.clone(), input: input, raw_input: tool.input_json.clone(), is_input_complete: true }]
			}
			return []CompletionEvent{}
		}
		.message_start {
			update_usage(mut mapper.usage, &wire.usage)
			mut events := [
				CompletionEvent{ kind: .usage_update, usage: convert_usage(&mapper.usage) },
				CompletionEvent{ kind: .start_message, id: wire.id.clone() },
			]
			if wire.input_transformations.len > 0 {
				events << CompletionEvent{ kind: .input_transformations, input_transformations: wire.input_transformations.clone() }
			}
			return events
		}
		.message_delta {
			update_usage(mut mapper.usage, &wire.usage)
			if reason := owned_option(wire.stop_reason) {
				match reason {
					'end_turn', 'compaction' { mapper.stop_reason = StopReason{ kind: .end_turn } }
					'max_tokens' { mapper.stop_reason = StopReason{ kind: .max_tokens } }
					'tool_use' { mapper.stop_reason = StopReason{ kind: .tool_use } }
					'refusal' {
						mut categories := []string{}
						if category := owned_option(wire.stop_category) {
							categories << category.clone()
						}
						mapper.stop_reason = StopReason{ kind: .refusal, refusal_reason: 'refusal', categories: categories }
					}
					else {
						message := 'Unexpected anthropic stop_reason: ${reason}'
						mapper.host.log(&message)
						mapper.stop_reason = StopReason{ kind: .end_turn }
					}
				}
			}
			return [CompletionEvent{ kind: .usage_update, usage: convert_usage(&mapper.usage) }]
		}
		.message_stop {
			if mapper.compactions_by_index.len > 0 {
				mapper.compactions_by_index.clear()
				return [failure_event('Anthropic ended the stream without finishing its compaction summary')]
			}
			return [CompletionEvent{ kind: .stop, stop_reason: mapper.stop_reason.clone() }]
		}
		.error, .transport_error {
			provider_error := ProviderError{ is_api: wire.kind == .error, code: wire.error.code.clone(), message: wire.error.message.clone(), status: wire.error.status }
			return [CompletionEvent{ kind: .failure, error: mapper.host.map_error(&provider_error, &mapper.provider_name) }]
		}
		.other { return []CompletionEvent{} }
	}
}

fn failure_event(message string) CompletionEvent {
	return CompletionEvent{ kind: .failure, error: CompletionError{ kind: .other, message: message } }
}

pub fn update_usage(mut usage Usage, new_usage &Usage) {
	if value := new_usage.input_tokens { usage.input_tokens = value }
	if value := new_usage.output_tokens { usage.output_tokens = value }
	if value := new_usage.cache_creation_input_tokens { usage.cache_creation_input_tokens = value }
	if value := new_usage.cache_read_input_tokens { usage.cache_read_input_tokens = value }
	if iterations := owned_option(new_usage.iterations) { usage.iterations = iterations.clone() }
}

fn saturating_add(a u64, b u64) u64 {
	if b > u64(0xffffffffffffffff) - a { return u64(0xffffffffffffffff) }
	return a + b
}

pub fn convert_usage(usage &Usage) TokenUsage {
	if iterations := owned_option(usage.iterations) {
		mut total := TokenUsage{}
		for iteration in iterations {
			total.input_tokens = saturating_add(total.input_tokens, iteration.input_tokens or { u64(0) })
			total.output_tokens = saturating_add(total.output_tokens, iteration.output_tokens or { u64(0) })
			total.cache_creation_input_tokens = saturating_add(total.cache_creation_input_tokens, iteration.cache_creation_input_tokens or { u64(0) })
			total.cache_read_input_tokens = saturating_add(total.cache_read_input_tokens, iteration.cache_read_input_tokens or { u64(0) })
		}
		return total
	}
	return TokenUsage{ input_tokens: usage.input_tokens or { u64(0) }, output_tokens: usage.output_tokens or { u64(0) }, cache_creation_input_tokens: usage.cache_creation_input_tokens or { u64(0) }, cache_read_input_tokens: usage.cache_read_input_tokens or { u64(0) } }
}

fn lookup_compaction(mapper &AnthropicEventMapper, index int) ?RawCompaction {
	for key, value in mapper.compactions_by_index { if key == index { return value.clone() } }
	return none
}

fn lookup_tool(mapper &AnthropicEventMapper, index int) ?RawToolUse {
	for key, value in mapper.tool_uses_by_index { if key == index { return value.clone() } }
	return none
}
