// SPDX-License-Identifier: GPL-3.0-or-later
module agentlegacythread

import modules.llm.languagemodelcore as model
import modules.llm.providers.openaiclient as wire
import modules.settings.settingsjson as json
import strconv
import sync.arc

struct Field { found bool value json.JsonValue }

// Serde's derived record visitors accept both objects and positional arrays.
// Missing trailing members still go through each field's required/default rule.
fn record(value &json.JsonValue, keys []string) !json.JsonValue {
	if value.kind == .object_value { return value.clone() }
	if value.kind != .array_value { return error('expected object or record sequence') }
	if value.children.len > keys.len { return error('record sequence contains too many elements') }
	mut normalized := json.json_object()
	for index, child in value.children { normalized.put(keys[index].clone(), child.clone()) }
	return normalized
}

fn field(object &json.JsonValue, key string) Field {
	if object.kind != .object_value { return Field{} }
	index := object.key_index(&key)
	if index < 0 { return Field{} }
	return Field{found: true, value: object.children[index].clone()}
}

fn require_object(value &json.JsonValue) ! {
	if value.kind != .object_value { return error('expected object') }
}

fn required(object &json.JsonValue, key string) !json.JsonValue {
	require_object(object)!
	found := field(object, key)
	if !found.found { return error('missing field `${key}`') }
	return found.value.clone()
}

fn text(value &json.JsonValue) !string {
	if value.kind != .string_value { return error('expected string') }
	return value.text.clone()
}

fn string_field(object &json.JsonValue, key string) !string { value := required(object, key)!; return text(&value)! }

fn default_string(object &json.JsonValue, key string) !string {
	found := field(object, key)
	if !found.found { return '' }
	return text(&found.value)!
}

fn boolean(value &json.JsonValue) !bool {
	if value.kind != .boolean_value { return error('expected boolean') }
	return value.boolean
}

fn default_boolean(object &json.JsonValue, key string) !bool {
	found := field(object, key)
	if !found.found { return false }
	return boolean(&found.value)!
}

fn unsigned(value &json.JsonValue) !u64 {
	if value.kind != .number_value || value.text.len == 0 { return error('expected unsigned integer') }
	for byte in value.text { if byte < `0` || byte > `9` { return error('expected unsigned integer') } }
	return strconv.parse_uint(value.text, 10, 64)!
}

fn unsigned_field(object &json.JsonValue, key string) !u64 { value := required(object, key)!; return unsigned(&value)! }

fn array_field(object &json.JsonValue, key string, required_field bool) ![]json.JsonValue {
	found := field(object, key)
	if !found.found && !required_field { return []json.JsonValue{} }
	if !found.found { return error('missing field `${key}`') }
	if found.value.kind != .array_value { return error('expected array for `${key}`') }
	return found.value.children.clone()
}

fn role(value &json.JsonValue) !Role {
	name := text(value)!
	return match name { 'user' { Role.user } 'assistant' { Role.assistant } 'system' { Role.system } else { return error('unknown role `${name}`') } }
}

fn payload(value &json.JsonValue) !wire.JsonValue { raw := value.str(); return wire.json_value(&raw)! }

pub fn from_json(bytes &[]u8, codecs &Codecs) !SerializedThread {
	source := bytes.bytestr().clone()
	// Parse through serde_json::Value semantics first: validation, finite
	// numbers and last-value-wins duplicate keys precede record decoding.
	canonical := wire.json_value(&source)!
	canonical_text := canonical.to_json()
	root := json.parse_json(&canonical_text, false)!
	found := field(&root, 'version')
	if !found.found { return decode_legacy_thread(&root, codecs)!.upgrade() }
	if found.value.kind == .string_value {
		match found.value.text {
			version_v0_1_0 { return SerializedThreadV0_1_0{saved: decode_thread(&root, codecs)!}.upgrade() }
			version { return decode_thread(&root, codecs)! }
			else { return error('unrecognized serialized thread version: ${json.json_quote(&found.value.text)}') }
		}
	}
	return error('unrecognized serialized thread version: Some(${value_debug(&found.value)})')
}

fn value_debug(value &json.JsonValue) string {
	if value.kind == .array_value {
		mut items := []string{}
		for child in value.children { items << value_debug(&child) }
		return 'Array [' + items.join(', ') + ']'
	}
	if value.kind == .object_value {
		mut items := []string{}
		for index, key in value.keys { items << json.json_quote(&key) + ': ' + value_debug(&value.children[index]) }
		return 'Object {' + items.join(', ') + '}'
	}
	return match value.kind {
		.null_value { 'Null' }
		.boolean_value { 'Bool(${value.boolean})' }
		.number_value { 'Number(${value.text})' }
		.string_value { 'String(${json.json_quote(&value.text)})' }
		.array_value { 'Array ${value.str()}' }
		.object_value { 'Object ${value.str()}' }
	}
}

fn decode_snapshots(root &json.JsonValue, codecs &Codecs) ![]arc.Arc[ProjectSnapshot] {
	found := field(root, 'initial_project_snapshot')
	if !found.found || found.value.kind == .null_value { return []arc.Arc[ProjectSnapshot]{} }
	encoded := payload(&found.value)!
	return [arc.new(codecs.decode_project_snapshot(&encoded)!)]
}

fn decode_usage(input &json.JsonValue) !TokenUsage {
	value := record(input, ['input_tokens', 'output_tokens', 'cache_creation_input_tokens', 'cache_read_input_tokens'])!
	return TokenUsage{input_tokens: default_unsigned(value, 'input_tokens')!,
		output_tokens: default_unsigned(value, 'output_tokens')!,
		cache_creation_input_tokens: default_unsigned(value, 'cache_creation_input_tokens')!,
		cache_read_input_tokens: default_unsigned(value, 'cache_read_input_tokens')!}
}

fn default_unsigned(value &json.JsonValue, key string) !u64 {
	found := field(value, key)
	if !found.found { return 0 }
	return unsigned(&found.value)!
}

fn decode_detailed(value &json.JsonValue) !DetailedSummaryState {
	if value.kind == .string_value {
		return match value.text {
			'NotGenerated' { DetailedSummaryState{} }
			'Generating' { DetailedSummaryState{kind: .generating} }
			else { return error('unknown detailed summary variant `${value.text}`') }
		}
	}
	if value.kind != .object_value || value.keys.len != 1 { return error('expected detailed summary enum') }
	variant := value.keys[0].clone()
	inner := &value.children[0]
	if variant == 'Generated' {
		generated := record(inner, ['text'])!
		return DetailedSummaryState{kind: .generated, text: [model.shared_string(string_field(&generated, 'text')!)]}
	}
	if inner.kind == .null_value && variant in ['NotGenerated', 'Generating'] {
		return DetailedSummaryState{kind: if variant == 'NotGenerated' { .not_generated } else { .generating }}
	}
	return error('invalid detailed summary variant `${variant}`')
}

fn decode_thread(input &json.JsonValue, codecs &Codecs) !SerializedThread {
	root := record(input, ['version', 'summary', 'updated_at', 'messages', 'initial_project_snapshot', 'cumulative_token_usage',
		'request_token_usage', 'detailed_summary_state', 'model', 'tool_use_limit_reached', 'profile'])!
	mut messages := []SerializedMessage{}
	for item in array_field(root, 'messages', true)! { messages << decode_message(&item, codecs)! }
	date := string_field(root, 'updated_at')!
	mut usage := TokenUsage{}
	usage_field := field(root, 'cumulative_token_usage')
	if usage_field.found { usage = decode_usage(&usage_field.value)! }
	mut requests := []TokenUsage{}
	for item in array_field(root, 'request_token_usage', false)! { requests << decode_usage(&item)! }
	mut detailed := DetailedSummaryState{}
	detailed_field := field(root, 'detailed_summary_state')
	if detailed_field.found { detailed = decode_detailed(&detailed_field.value)! }
	mut models := []SerializedLanguageModel{}
	model_field := field(root, 'model')
	if model_field.found && model_field.value.kind != .null_value {
		model_record := record(&model_field.value, ['provider', 'model'])!
		models << SerializedLanguageModel{provider: string_field(&model_record, 'provider')!, model: string_field(&model_record, 'model')!}
	}
	mut profiles := []model.SharedString{}
	profile_field := field(root, 'profile')
	if profile_field.found && profile_field.value.kind != .null_value { profiles << model.shared_string(text(&profile_field.value)!) }
	return SerializedThread{version: string_field(root, 'version')!, summary: model.shared_string(string_field(root, 'summary')!),
		updated_at: codecs.decode_datetime(&date)!, messages: messages,
		initial_project_snapshot: decode_snapshots(root, codecs)!, cumulative_token_usage: usage,
		request_token_usage: requests, detailed_summary_state: detailed, model: models,
		tool_use_limit_reached: default_boolean(root, 'tool_use_limit_reached')!, profile: profiles}
}

fn decode_legacy_thread(input &json.JsonValue, codecs &Codecs) !LegacySerializedThread {
	root := record(input, ['summary', 'updated_at', 'messages', 'initial_project_snapshot'])!
	mut messages := []LegacySerializedMessage{}
	for item in array_field(root, 'messages', true)! {
		message_record := record(&item, ['id', 'role', 'text', 'tool_uses', 'tool_results'])!
		role_value := required(&message_record, 'role')!
		messages << LegacySerializedMessage{id: unsigned_field(&message_record, 'id')!, role: role(&role_value)!,
			text: string_field(&message_record, 'text')!, tool_uses: decode_tool_uses(&message_record)!, tool_results: decode_tool_results(&message_record, codecs)!}
	}
	date := string_field(root, 'updated_at')!
	return LegacySerializedThread{summary: model.shared_string(string_field(root, 'summary')!), updated_at: codecs.decode_datetime(&date)!,
		messages: messages, initial_project_snapshot: decode_snapshots(root, codecs)!}
}

fn decode_message(input &json.JsonValue, codecs &Codecs) !SerializedMessage {
	root := record(input, ['id', 'role', 'segments', 'tool_uses', 'tool_results', 'context', 'creases', 'is_hidden'])!
	role_value := required(root, 'role')!
	mut segments := []SerializedMessageSegment{}
	for item in array_field(root, 'segments', false)! {
		tag := string_field(&item, 'type')!
		match tag {
			'text' { segments << SerializedMessageSegment{kind: .text, text: string_field(&item, 'text')!} }
			'thinking' {
				mut signature := ?string(none)
				found := field(&item, 'signature')
				if found.found && found.value.kind != .null_value { signature = text(&found.value)! }
				segments << SerializedMessageSegment{kind: .thinking, text: string_field(&item, 'text')!, signature: signature}
			}
			'RedactedThinking' { segments << SerializedMessageSegment{kind: .redacted_thinking, data: string_field(&item, 'data')!} }
			else { return error('unknown message segment `${tag}`') }
		}
	}
	mut creases := []SerializedCrease{}
	for item in array_field(root, 'creases', false)! {
		crease_record := record(&item, ['start', 'end', 'icon_path', 'label'])!
		creases << SerializedCrease{start: unsigned_field(&crease_record, 'start')!, end: unsigned_field(&crease_record, 'end')!,
			icon_path: model.shared_string(string_field(&crease_record, 'icon_path')!), label: model.shared_string(string_field(&crease_record, 'label')!)}
	}
	return SerializedMessage{id: unsigned_field(root, 'id')!, role: role(&role_value)!, segments: segments,
		tool_uses: decode_tool_uses(root)!, tool_results: decode_tool_results(root, codecs)!,
		context: default_string(root, 'context')!, creases: creases, is_hidden: default_boolean(root, 'is_hidden')!}
}

fn decode_tool_uses(root &json.JsonValue) ![]SerializedToolUse {
	mut tools := []SerializedToolUse{}
	for item in array_field(root, 'tool_uses', false)! {
		tool_record := record(&item, ['id', 'name', 'input'])!
		input := required(&tool_record, 'input')!
		tools << SerializedToolUse{id: model.tool_use_id_from_string(string_field(&tool_record, 'id')!),
			name: model.shared_string(string_field(&tool_record, 'name')!), input: payload(&input)!}
	}
	return tools
}

fn decode_tool_results(root &json.JsonValue, codecs &Codecs) ![]SerializedToolResult {
	mut results := []SerializedToolResult{}
	for item in array_field(root, 'tool_results', false)! {
		result_record := record(&item, ['tool_use_id', 'is_error', 'content', 'output'])!
		content_value := required(&result_record, 'content')!
		content := payload(&content_value)!
		error_value := required(&result_record, 'is_error')!
		mut output := []wire.JsonValue{}
		output_field := field(&result_record, 'output')
		if output_field.found && output_field.value.kind != .null_value { output << payload(&output_field.value)! }
		results << SerializedToolResult{tool_use_id: model.tool_use_id_from_string(string_field(&result_record, 'tool_use_id')!),
			is_error: boolean(&error_value)!, content: codecs.decode_tool_result_content(&content)!, output: output}
	}
	return results
}
