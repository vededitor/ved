// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

import sync.arc

// Rust Arc<str> and Arc<Value> retain allocation identity. IClone recursively
// calls Arc.clone; it does not copy the allocation or evade ownership checks.
pub struct SharedText implements IClone {
	owner arc.Arc[string]
}

pub fn shared_text(value string) SharedText {
	$if !ownership ? {
		$compile_error('openaicompletion requires V -ownership')
	}
	return SharedText{ owner: arc.new(value) }
}

pub fn shared_text_copy(value &SharedText) string { return value.owner.get().clone() }

pub fn (value &SharedText) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &SharedText) clone() SharedText { return SharedText{ owner: value.owner.clone() } }

pub struct SharedJson implements IClone {
	owner arc.Arc[JsonValue]
}

pub fn shared_json(value JsonValue) SharedJson { return SharedJson{ owner: arc.new(value) } }

pub fn shared_json_copy(value &SharedJson) JsonValue { return value.owner.get().clone() }

pub fn (value &SharedJson) clone() SharedJson { return SharedJson{ owner: value.owner.clone() } }

pub fn (value &SharedJson) strong_count() u64 { return value.owner.strong_count() }

fn clone_optional_string(value ?&string) ?string {
	if present := value { return present.clone() }
	return none
}

fn clone_optional_json(value &[]SharedJson) []SharedJson { return value.clone() }

fn optional_json_equal(left &[]SharedJson, right &[]SharedJson) bool {
	if left.len == 0 { return right.len == 0 }
	if right.len == 0 { return false }
	left_value := left[0].clone()
	right_value := right[0].clone()
	return shared_json_copy(&left_value).json_text == shared_json_copy(&right_value).json_text
}

// Read optional owning payloads through a borrowed parent. This keeps the
// original field live and avoids moving an Arc out of a retained snapshot.

pub fn chat_message_copy_content_parts(message &ChatMessage) []ContentPart {
	if value := owned_optional(message.content) {
		return value
	}
	return []ContentPart{}
}

pub fn completion_result_event_copy(result &CompletionResult) !CompletionEvent {
	if value := owned_optional(result.event) {
		return value
	}
	return error('completion result has no successful event')
}

pub fn completion_event_tool_copy(event &CompletionEvent) !ToolUse {
	if value := owned_optional(event.tool_use) {
		return value
	}
	return error('completion event has no tool use')
}

pub fn completion_event_compaction_copy(event &CompletionEvent) !ProviderCompactionState {
	if value := owned_optional(event.compaction) {
		return value
	}
	return error('completion event has no compaction state')
}

// Rust Option<Arc<Value>> has at most one owner. This lowering avoids owning
// Option payload extraction in the current compiler; malformed host data fails.
fn validate_reasoning_cardinality(request &LanguageModelRequest) ! {
	for index, message in request.messages {
		if message.reasoning_details.len > 1 {
			return error('message ${index} reasoning_details requires zero or one shared JSON value')
		}
	}
}

fn content_tool_use_snapshot(content &Content) []ToolUse {
	if tool := owned_optional(content.tool_use) {
		return [tool]
	}
	return []ToolUse{}
}

// Acquire an owned Option before destructuring its payload. Passing a borrowed
// field copies it using IClone; a fresh Option transfers its existing owner.
fn owned_optional[T](value ?T) ?T { return value }
