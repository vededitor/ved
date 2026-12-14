// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

// The native language_model_core partial_json_fixer is a sibling dependency.
// Valid complete JSON works here; incomplete prefixes require its typed adapter.
// A missing adapter emits no fabricated partial tool event and final parsing
// continues normally, exactly as the source's unsuccessful partial parse does.
pub struct CompletionAdapters {
pub:
	fix_streamed_json    fn (&string) !string    = missing_partial_json_fixer
	parse_tool_arguments fn (&string) !JsonValue = parse_tool_arguments
}

fn missing_partial_json_fixer(text &string) !string {
	_ := parse_json(text) or { return error('Missing language_model_core::fix_streamed_json / partial_json_fixer adapter') }
	return text.clone()
}

pub fn parse_tool_arguments(arguments &string) !JsonValue {
	if arguments.len == 0 { return JsonValue{ json_text: '{}' } }
	return parse_json(arguments)
}

struct CompactionReplay {
	present bool
	items   []JsonValue
}

// These small sibling helpers are executable to keep replay validation concrete.
fn provider_compaction_items(state &ProviderCompactionState, owner &string) !CompactionReplay {
	if state.provider_id != *owner { return CompactionReplay{} }
	if state.format != compaction_state_format {
		return error('unsupported OpenAI compaction state format: ${state.format}')
	}
	value := parse_json(&state.payload) or { return error('malformed OpenAI compaction state payload: ${err}') }
	items := json_value_array(&value) or { return error('malformed OpenAI compaction state payload: ${err}') }
	validate_compaction_items(&items)!
	return CompactionReplay{ present: true, items: items }
}

pub fn provider_compaction_state_from_items(owner string, items []JsonValue) !ProviderCompactionState {
	validate_compaction_items(&items)!
	return ProviderCompactionState{ provider_id: owner, format: compaction_state_format, payload: raw_json_array(&items) }
}

fn validate_compaction_items(items &[]JsonValue) ! {
	if items.len == 0 { return error('OpenAI returned an empty compaction output') }
	mut types := []string{}
	for item in items {
		fields := json_value_object(item) or { continue }
		if raw := json_field(&fields, 'type') {
			if kind := json_value_as_string(&raw) {
				if kind in ['compaction', 'compaction_summary', 'context_compaction'] { return }
				types << kind.clone()
			}
		}
	}
	return error('OpenAI compaction output did not contain a recognized compaction item (output types: ${types.join(', ')})')
}

// Response SSE decoding and native HTTP streaming belong to responses.rs.
// Hosts may use their own decoder, then submit the complete typed event. This
// placeholder reports the missing boundary; it cannot fabricate stream data.
pub struct WireAdapters {
pub:
	decode_event fn (&string) !ResponseStreamEvent = missing_response_decoder
}

fn missing_response_decoder(_ &string) !ResponseStreamEvent {
	return error('Missing open_ai::responses::StreamEvent decoder adapter')
}

pub fn example_summary() string {
	request := LanguageModelRequest{
		messages: [LanguageModelRequestMessage{ role: .user, content: [Content{ text: 'Hello' }] }]
	}
	model := 'model'
	provider := 'openai'
	response := into_open_ai_response(request, &model, false, false, none, none, false, &provider) or { return 'OpenAI completion: ${err}' }
	usage := token_usage_from_response_usage(&ResponseUsage{ input_tokens: 12, cached_tokens: 2, output_tokens: 3 })
	return 'OpenAI completion: ${response.input.items.len} input item, ${usage.input_tokens} uncached input tokens, ${usage.cache_read_input_tokens} cached tokens, ${usage.output_tokens} output tokens'
}
