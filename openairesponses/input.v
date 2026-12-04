// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

pub fn (request Request) into_count_tokens_request() CountTokensRequest {
	return CountTokensRequest{
		model:               request.model
		instructions:        request.instructions
		input:               request.input
		tools:               request.tools
		tool_choice:         request.tool_choice
		parallel_tool_calls: request.parallel_tool_calls
		reasoning:           request.reasoning
	}
}

pub fn (request Request) into_compact_request() CompactRequest {
	return CompactRequest{
		model:            request.model
		instructions:     request.instructions
		input:            request.input
		prompt_cache_key: request.prompt_cache_key
		service_tier:     request.service_tier
	}
}

pub fn new_response_input(provider_items []JsonValue, generated_items []ResponseInputItem) ResponseInput {
	return ResponseInput{ provider_items: provider_items, generated_items: generated_items }
}

pub fn (input &ResponseInput) is_empty() bool {
	return input.leading_item.len == 0 && input.provider_items.len == 0 && input.generated_items.len == 0
}

pub fn (input ResponseInput) with_leading_item(item ResponseInputItem) ResponseInput {
	mut result := input
	for result.leading_item.len > 0 { drop_owned(result.leading_item.pop()) }
	result.leading_item << item
	return result
}

pub fn (mut input ResponseInput) push(item ResponseInputItem) {
	input.generated_items << item
}

pub fn (input &'a ResponseInput) generated['a]() &'a []ResponseInputItem {
	return &input.generated_items
}

pub fn (input &ResponseInput) to_json() string {
	mut parts := []string{cap: input.leading_item.len + input.provider_items.len + input.generated_items.len}
	for i in 0 .. input.leading_item.len { parts << input.leading_item[i].to_json() }
	for i in 0 .. input.provider_items.len { parts << input.provider_items[i].text.clone() }
	for i in 0 .. input.generated_items.len { parts << input.generated_items[i].to_json() }
	return '[' + parts.join(',') + ']'
}

pub fn (response CompactedResponse) into_compacted_context(owner string) !CompactedContext {
	return CompactedContext{ provider_state: provider_compaction_state_from_items(owner, response.output)! }
}

// Packages a canonical replacement window into opaque provider state owned by
// the backend that produced its encrypted items, not merely the wire protocol.
pub fn provider_compaction_state_from_items(owner string, items []JsonValue) !ProviderCompactionState {
	validate_compaction_items(&items)!
	return ProviderCompactionState{ provider_id: owner, format: compaction_state_format, payload: json_values(&items) }
}

pub struct CompactionItems implements Owned {
pub:
	present bool
	items   []JsonValue
}

// A different owner falls back to full transcript replay without parsing the
// foreign format or attempting to decrypt another backend's items.
pub fn provider_compaction_items(state &ProviderCompactionState, owner &string) !CompactionItems {
	if state.provider_id != *owner { return CompactionItems{} }
	if state.format != compaction_state_format {
		return error('unsupported OpenAI compaction state format: ${state.format}')
	}
	value := parse_json(&state.payload) or { return error('malformed OpenAI compaction state payload: ${err.msg()}') }
	items := value.array() or { return error('malformed OpenAI compaction state payload: ${err.msg()}') }
	validate_compaction_items(&items)!
	return CompactionItems{ present: true, items: items }
}

fn validate_compaction_items(items &[]JsonValue) ! {
	if items.len == 0 { return error('OpenAI returned an empty compaction output') }
	mut item_types := []string{}
	mut recognized := false
	for i in 0 .. items.len {
		fields := items[i].object() or { continue }
		value := field(&fields, 'type') or { continue }
		item_type := value.as_string() or { continue }
		if item_type in ['compaction', 'compaction_summary', 'context_compaction'] {
			recognized = true
		}
		item_types << item_type
	}
	if !recognized {
		return error('OpenAI compaction output did not contain a recognized compaction item (output types: ${item_types.join(', ')})')
	}
}
