// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import encoding.base64
import json2

pub struct StreamAdapters {
pub:
	fix_streamed_json    fn (&string) !string = missing_json_repair
	parse_tool_arguments fn (&string) !string = parse_json_arguments
}

fn missing_json_repair(text &string) !string {
	// A complete JSON value needs no repair. Prefix repair belongs to the
	// language_model utility module; callers can provide its native adapter.
	return parse_json_arguments(text)
}

fn parse_json_arguments(text &string) !string {
	if text.len == 0 { return '{}' }
	value := json2.decode[json2.Any](*text)!
	return value.json_str()
}

struct RawToolUse implements IClone {
mut:
	id         string
	name       string
	input_json string
}

pub struct ConverseEventMapper {
mut:
	tool_uses_by_index         map[int]RawToolUse
	redacted_thinking_by_index map[int][]u8
	reasoning_model            ?string
	emitted_tool_use           bool
	report_refusals            bool
	adapters                   StreamAdapters
}

pub fn new_converse_event_mapper(model ConverseModel, adapters StreamAdapters) ConverseEventMapper {
	id := anthropic_model_id(&model) or { '' }
	return ConverseEventMapper{
		reasoning_model: reasoning_source(&model)
		report_refusals: is_openai_model(&model) || id.starts_with('claude-fable-5')
		adapters:        adapters
	}
}

pub fn (mut mapper ConverseEventMapper) map_event(event ConverseEvent) []CompletionEvent {
	mut result := ?CompletionEvent(none)
	match event.kind {
		.text { result = CompletionEvent{ kind: .text, text: event.text.clone() } }
		.tool_delta {
			if found := mapper.raw_tool_copy(event.index) {
				mut tool := found.clone()
				tool.input_json += event.text
				mapper.tool_uses_by_index[event.index] = tool.clone()
				if repaired := mapper.adapters.fix_streamed_json(&tool.input_json) {
					if input := parse_json_arguments(&repaired) {
						result = CompletionEvent{ kind: .tool_use, id: tool.id.clone(), name: tool.name.clone(), raw_input: tool.input_json.clone(), input_json: input, is_input_complete: false }
					}
				}
			}
		}
		.thinking_text { result = CompletionEvent{ kind: .thinking, text: event.text.clone() } }
		.signature { result = CompletionEvent{ kind: .thinking, signature: event.text.clone() } }
		.redacted {
			// A redacted reasoning block may span several binary deltas.
			mut data := mapper.redacted_copy(event.index)
			data << event.data
			mapper.redacted_thinking_by_index[event.index] = data
		}
		.tool_start {
			mapper.tool_uses_by_index[event.index] = RawToolUse{ id: event.id.clone(), name: event.name.clone() }
		}
		.block_stop {
			if event.index in mapper.redacted_thinking_by_index {
				data := mapper.redacted_copy(event.index)
				encoded := base64.encode(data)
				mapper.redacted_thinking_by_index.delete(event.index)
				result = CompletionEvent{ kind: .redacted_thinking, text: encoded }
			} else if value := mapper.raw_tool_copy(event.index) {
				tool := value.clone()
				mapper.tool_uses_by_index.delete(event.index)
				mapper.emitted_tool_use = true
				input := mapper.adapters.parse_tool_arguments(&tool.input_json) or { '{}' }
				result = CompletionEvent{ kind: .tool_use, id: tool.id.clone(), name: tool.name.clone(), raw_input: tool.input_json.clone(), input_json: input, is_input_complete: true }
			}
		}
		.metadata {
			if usage := event.usage {
				result = CompletionEvent{ kind: .usage_update, usage: usage.clone() }
			}
		}
		.message_stop {
			// Models can emit EndTurn after tools. Trust emitted content first.
			stop := if mapper.report_refusals && event.stop_reason in [
				'content_filtered',
				'refusal',
			] {
				StopReason.refusal
			} else if mapper.emitted_tool_use || event.stop_reason == 'tool_use' {
				StopReason.tool_use
			} else {
				StopReason.end_turn
			}
			result = CompletionEvent{ kind: .stop, stop: stop }
		}
		.failure { result = CompletionEvent{ kind: .error, text: event.text.clone() } }
		.other {}
	}
	mut output := []CompletionEvent{}
	if value := result {
		if value.kind == .redacted_thinking || (value.kind == .thinking && value.signature != none) {
			if source := mapper.reasoning_model {
				output << CompletionEvent{ kind: .reasoning_details, reasoning_model: source.clone() }
				mapper.reasoning_model = none
			}
		}
		output << value.clone()
	}
	return output
}

pub fn map_to_language_model_completion_events(events []ConverseEvent, model ConverseModel, adapters StreamAdapters) []CompletionEvent {
	mut mapper := new_converse_event_mapper(model, adapters)
	mut output := []CompletionEvent{}
	for event in events { output << mapper.map_event(event.clone()) }
	return output
}

// Missing OpenAI sibling logic is an explicit contract, including its mutable
// streaming state. The adapter is owned by the Mantle mapper, never borrowed
// beyond its caller's lifetime or replaced by a fabricated success.
pub interface ResponseMapper {
mut:
	map_event(event ResponseEvent) []CompletionEvent
}

pub struct MissingResponseMapper {}

pub fn (mut mapper MissingResponseMapper) map_event(event ResponseEvent) []CompletionEvent {
	return [CompletionEvent{ kind: .error, text: 'Missing OpenAI Responses event mapper adapter (${event.kind})' }]
}

pub enum SnapshotKind {
	undetermined
	cumulative
	independent
}

struct MessageSnapshot implements IClone {
mut:
	item_id             string
	text                string
	emitted_text_length int
	kind                SnapshotKind
	phase               ?string
	output_index        int
	content_index       ?int
}

struct PreviousMessage implements IClone {
mut:
	text  string
	phase ?string
}

pub struct MantleResponseEventMapper {
mut:
	open_ai_mapper         ResponseMapper = MissingResponseMapper{}
	current_message        ?MessageSnapshot
	previous_message       ?PreviousMessage
	pending_message_events []CompletionEvent
}

pub fn new_mantle_response_event_mapper(mapper ResponseMapper) MantleResponseEventMapper {
	return MantleResponseEventMapper{ open_ai_mapper: mapper }
}

pub fn (mut mapper MantleResponseEventMapper) map_stream(events []ResponseEvent) []CompletionEvent {
	mut output := []CompletionEvent{}
	for event in events { output << mapper.map_event(event.clone()) }
	return output
}

pub fn (mut mapper MantleResponseEventMapper) map_event(event ResponseEvent) []CompletionEvent {
	match event.kind {
		.output_item_added {
			mut events := mapper.finish_current_message()
			if event.item_kind == .message {
				if item_id := event.item_id {
					mapper.current_message = MessageSnapshot{ item_id: item_id.clone(), phase: event.phase, output_index: event.output_index }
					mapper.map_message_added(event.clone())
				} else {
					mapper.flush_pending_message(mut events, false)
					events << mapper.open_ai_mapper.map_event(event.clone())
				}
			} else {
				mapper.previous_message = none
				events << mapper.open_ai_mapper.map_event(event.clone())
			}
			return events
		}
		.output_text_delta {
			return mapper.map_text_delta(event.item_id or { '' }, event.output_index, event.content_index, event.text.clone())
		}
		.output_text_done {
			if current := mapper.current_message_copy() {
				if event.item_id == ?string(current.item_id) && event.text.starts_with(current.text) {
					suffix := event.text[current.text.len..].clone()
					if suffix.len == 0 { return []CompletionEvent{} }
					return mapper.map_text_delta(event.item_id or { '' }, event.output_index, event.content_index, suffix)
				}
			}
			mut events := mapper.finish_current_message()
			events << mapper.open_ai_mapper.map_event(event.clone())
			return events
		}
		.content_part_added, .content_part_done, .refusal_delta, .refusal_done {
			if current := mapper.current_message_copy() {
				if event.item_id == ?string(current.item_id) {
					return mapper.open_ai_mapper.map_event(event.clone())
				}
			}
		}
		.output_item_done {
			mut was_merged := false
			if current := mapper.current_message_copy() {
				mut updated := current.clone()
				if event.item_kind == .message && event.item_id == ?string(current.item_id) {
					updated.phase = event.phase
				}
				was_merged = updated.kind == .cumulative
				mapper.current_message = updated
			}
			mut events := mapper.finish_current_message()
			if event.item_kind != .message { mapper.previous_message = none }
			for result in mapper.open_ai_mapper.map_event(event.clone()) {
				// Same-phase merged messages already emitted their reasoning metadata.
				if !was_merged || result.kind != .reasoning_details { events << result.clone() }
			}
			return events
		}
		.failure {
			mut events := mapper.finish_current_message()
			events << CompletionEvent{ kind: .error, text: event.text.clone() }
			return events
		}
		.other {}
	}
	mut events := mapper.finish_current_message()
	events << mapper.open_ai_mapper.map_event(event.clone())
	return events
}

fn (mut mapper MantleResponseEventMapper) map_message_added(event ResponseEvent) {
	assert mapper.pending_message_events.len == 0
	mapper.pending_message_events = mapper.open_ai_mapper.map_event(event)
}

fn (mut mapper MantleResponseEventMapper) map_text_delta(item_id string, output_index int, content_index ?int, delta string) []CompletionEvent {
	current := mapper.current_message_copy() or {
		mut events := mapper.finish_current_message()
		events << mapper.map_text_event(item_id, output_index, content_index, delta)
		return events
	}
	if current.item_id != item_id {
		mut events := mapper.finish_current_message()
		events << mapper.map_text_event(item_id, output_index, content_index, delta)
		return events
	}
	mut updated := current.clone()
	updated.text += delta
	updated.output_index = output_index
	updated.content_index = content_index
	kind := updated.kind
	snapshot := updated.text.clone()
	phase := updated.phase
	mapper.current_message = updated
	match kind {
		.undetermined {
			if previous := mapper.previous_message_copy() {
				if previous.phase == phase {
					if snapshot.starts_with(previous.text) && snapshot.len > previous.text.len {
						mut value := (mapper.current_message_copy() or { return []CompletionEvent{} }).clone()
						value.kind = .cumulative
						value.emitted_text_length = previous.text.len
						mapper.current_message = value
						mut events := []CompletionEvent{}
						mapper.flush_pending_message(mut events, true)
						events << mapper.map_snapshot_suffix(output_index, content_index)
						return events
					}
					// Delay equal or shorter prefixes until they extend or diverge.
					if previous.text.starts_with(snapshot) { return []CompletionEvent{} }
				}
			}
			mut value := (mapper.current_message_copy() or { return []CompletionEvent{} }).clone()
			value.kind = .independent
			mapper.current_message = value
			mut events := []CompletionEvent{}
			mapper.flush_pending_message(mut events, false)
			events << mapper.map_text_event(item_id, output_index, content_index, snapshot)
			return events
		}
		.cumulative { return mapper.map_snapshot_suffix(output_index, content_index) }
		.independent { return mapper.map_text_event(item_id, output_index, content_index, delta) }
	}
}

fn (mut mapper MantleResponseEventMapper) map_snapshot_suffix(output_index int, content_index ?int) []CompletionEvent {
	mut current := (mapper.current_message_copy() or { return []CompletionEvent{} }).clone()
	if current.text.len <= current.emitted_text_length { return []CompletionEvent{} }
	item_id := current.item_id.clone()
	suffix := current.text[current.emitted_text_length..].clone()
	current.emitted_text_length = current.text.len
	mapper.current_message = current
	return mapper.map_text_event(item_id, output_index, content_index, suffix)
}

fn (mut mapper MantleResponseEventMapper) map_text_event(item_id string, output_index int, content_index ?int, delta string) []CompletionEvent {
	if delta.len == 0 { return []CompletionEvent{} }
	return mapper.open_ai_mapper.map_event(ResponseEvent{ kind: .output_text_delta, item_id: item_id, output_index: output_index, content_index: content_index, text: delta })
}

pub fn (mut mapper MantleResponseEventMapper) finish_current_message() []CompletionEvent {
	mut events := []CompletionEvent{}
	mapper.finish_current_message_into(mut events)
	return events
}

fn (mut mapper MantleResponseEventMapper) finish_current_message_into(mut events []CompletionEvent) {
	current := mapper.current_message_copy() or {
		mapper.flush_pending_message(mut events, false)
		return
	}
	message := current.clone()
	mapper.current_message = none
	match message.kind {
		.cumulative { mapper.flush_pending_message(mut events, true) }
		.independent { mapper.flush_pending_message(mut events, false) }
		.undetermined {
			// Equal and shrinking messages were not confirmed cumulative: emit
			// the withheld start and text as an independent message.
			mapper.flush_pending_message(mut events, false)
			if message.text.len > 0 {
				events << mapper.map_text_event(message.item_id.clone(), message.output_index, message.content_index, message.text.clone())
			}
		}
	}
	if message.text.len > 0 {
		mapper.previous_message = PreviousMessage{ text: message.text.clone(), phase: message.phase }
	}
}

fn (mut mapper MantleResponseEventMapper) flush_pending_message(mut events []CompletionEvent, suppress_start_message bool) {
	for event in mapper.pending_message_events {
		if suppress_start_message && event.kind in [.start_message, .reasoning_details] { continue }
		events << event.clone()
	}
	mapper.pending_message_events = []CompletionEvent{}
}

fn (mapper &MantleResponseEventMapper) current_message_copy() ?MessageSnapshot {
	if value := mapper.current_message { return value.clone() }
	return none
}

fn (mapper &MantleResponseEventMapper) previous_message_copy() ?PreviousMessage {
	if value := mapper.previous_message { return value.clone() }
	return none
}

fn (mapper &ConverseEventMapper) redacted_copy(index int) []u8 {
	if value := mapper.redacted_thinking_by_index[index] { return value.clone() }
	return []u8{}
}

fn (mapper &ConverseEventMapper) raw_tool_copy(index int) ?RawToolUse {
	if value := mapper.tool_uses_by_index[index] { return value.clone() }
	return none
}
