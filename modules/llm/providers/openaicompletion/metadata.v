// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

pub fn capture_reasoning_items_from_output(mut mapper OpenAiResponseEventMapper, output &[]ResponseOutputItem) []CompletionResult {
	mut events := []CompletionResult{}
	for item in output {
		if item.kind == .reasoning { events << capture_reasoning_item(mut mapper, &item.reasoning) }
	}
	return events
}

pub fn capture_message_phase(mut mapper OpenAiResponseEventMapper, message &ResponseOutputMessage) []CompletionResult {
	mapper.current_message_phase = if phase := owned_optional(message.phase) {
		normalize_response_message_phase(&phase)
	} else {
		none
	}
	if mapper.current_message_phase == none && mapper.reasoning_items.len == 0 {
		return []CompletionResult{}
	}
	return emit_response_message_metadata(&mapper)
}

pub fn capture_reasoning_item(mut mapper OpenAiResponseEventMapper, reasoning &ResponseReasoningItem) []CompletionResult {
	item := response_reasoning_input_item_from_output(reasoning)
	for previous in mapper.reasoning_items { if previous == item { return []CompletionResult{} } }
	mut replaced := false
	item_ref := &item
	if id := owned_optional(item_ref.id) {
		for index, previous in mapper.reasoning_items {
			if previous.id == ?string(id) {
				mapper.reasoning_items[index] = item.clone()
				replaced = true
				break
			}
		}
	}
	if !replaced { mapper.reasoning_items << item.clone() }
	return emit_response_message_metadata(&mapper)
}

pub fn emit_response_message_metadata(mapper &OpenAiResponseEventMapper) []CompletionResult {
	metadata := ResponseMessageMetadata{
		phase:           (if retained := owned_optional(mapper.current_message_phase) {
			?string(retained.clone())
		} else {
			none
		})
		reasoning_items: mapper.reasoning_items.clone()
	}
	return [success(CompletionEvent{ kind: .reasoning_details, details: JsonValue{ json_text: response_message_metadata_to_json(&metadata) } })]
}

pub fn response_message_metadata_from_details(details &JsonValue) ?ResponseMessageMetadata {
	fields := json_value_object(details) or { return none }
	phase := optional_string_field(&fields, 'phase') or { return none }
	mut items := []ResponseReasoningInputItem{}
	if raw := json_field(&fields, 'reasoning_items') {
		values := json_value_array(&raw) or { return none }
		for value in values { items << reasoning_input_from_json(&value) or { return none } }
	}
	return ResponseMessageMetadata{
		phase:           (if retained := owned_optional(phase.value) {
			?string(retained.clone())
		} else {
			none
		})
		reasoning_items: items
	}
}

pub fn response_message_phase_from_details(details &JsonValue) ?string {
	metadata := response_message_metadata_from_details(details) or { return none }
	metadata_ref := &metadata
	if phase := owned_optional(metadata_ref.phase) {
		return normalize_response_message_phase(&phase)
	}
	return none
}

pub fn normalize_response_message_phase(phase &string) ?string {
	return match *phase {
		response_message_phase_commentary { response_message_phase_commentary }
		response_message_phase_final_answer { response_message_phase_final_answer }
		else { none }
	}
}

pub fn response_reasoning_input_item_from_output(reasoning &ResponseReasoningItem) ResponseReasoningInputItem {
	mut summary := []ReasoningSummaryPart{}
	for part in reasoning.summary { if part.kind == .summary_text { summary << part.clone() } }
	mut content := []ReasoningContentPart{}
	for part in reasoning.content { if part.kind != .other { content << part.clone() } }
	return ResponseReasoningInputItem{
		id:                (if retained := owned_optional(reasoning.id) {
			?string(retained.clone())
		} else {
			none
		})
		summary:           summary
		content:           content
		encrypted_content: (if retained := owned_optional(reasoning.encrypted_content) {
			?string(retained.clone())
		} else {
			none
		})
		status:            (if retained := owned_optional(reasoning.status) {
			?string(retained.clone())
		} else {
			none
		})
	}
}

struct OptionalText {
	value ?string
}

fn optional_string_field(fields &map[string]JsonValue, name string) !OptionalText {
	if value := json_field(fields, name) {
		if json_value_is_null(&value) { return OptionalText{} }
		text := json_value_as_string(&value) or { return error('expected string or null for ${name}') }
		return OptionalText{ value: text }
	}
	return OptionalText{}
}

fn reasoning_input_from_json(value &JsonValue) !ResponseReasoningInputItem {
	fields := json_value_object(value)!
	id := optional_string_field(&fields, 'id')!
	encrypted := optional_string_field(&fields, 'encrypted_content')!
	status := optional_string_field(&fields, 'status')!
	mut summary := []ReasoningSummaryPart{}
	if raw := json_field(&fields, 'summary') {
		for entry in json_value_array(&raw)! {
			part := json_value_object(&entry)!
			kind := json_value_as_string(&(json_field(&part, 'type') or { return error('summary part requires type') })) or { return error('summary type must be string') }
			if kind != 'summary_text' { return error('unknown response reasoning summary variant') }
			text := json_value_as_string(&(json_field(&part, 'text') or { return error('summary part requires text') })) or { return error('summary text must be string') }
			summary << ReasoningSummaryPart{ kind: .summary_text, text: text }
		}
	}
	mut content := []ReasoningContentPart{}
	if raw := json_field(&fields, 'content') {
		for entry in json_value_array(&raw)! {
			part := json_value_object(&entry)!
			kind := json_value_as_string(&(json_field(&part, 'type') or { return error('reasoning content requires type') })) or { return error('content type must be string') }
			if kind == 'reasoning_text' {
				text := json_value_as_string(&(json_field(&part, 'text') or { return error('reasoning content requires text') })) or { return error('reasoning text must be string') }
				content << ReasoningContentPart{ kind: .reasoning_text, text: text }
			} else {
				content << ReasoningContentPart{ kind: .other }
			}
		}
	}
	return ResponseReasoningInputItem{
		id:                (if retained := owned_optional(id.value) {
			?string(retained.clone())
		} else {
			none
		})
		summary:           summary
		content:           content
		encrypted_content: (if retained := owned_optional(encrypted.value) {
			?string(retained.clone())
		} else {
			none
		})
		status:            (if retained := owned_optional(status.value) {
			?string(retained.clone())
		} else {
			none
		})
	}
}
