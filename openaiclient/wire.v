// SPDX-License-Identifier: GPL-3.0-or-later
module openaiclient

import json2
import math
import strconv

pub fn json_value(source &string) !JsonValue {
	_ = json_root_span(source)!
	value := json2.decode[json2.Any](*source, strict: true)!
	finite_json(&value)!
	return JsonValue{ raw: canonical_json(source)! }
}

// serde_json::Value owns normalized objects: duplicate keys keep their final
// value. Preserve integer tokens instead of routing them through f64.
fn canonical_json(source &string) !string {
	root := json_root_span(source)!
	raw := (*source)[root.start..root.end]
	if raw.starts_with('{') {
		mut fields := map[string]string{}
		for member in json_members(source, root)! {
			value := (*source)[member.value.start..member.value.end]
			fields[member.name.clone()] = canonical_json(&value)!
		}
		mut keys := fields.keys()
		keys.sort()
		mut values := []string{}
		for key in keys { values << quoted(&key) + ':' + fields[key] }
		return '{' + values.join(',') + '}'
	}
	if raw.starts_with('[') {
		mut values := []string{}
		for item in array_values(&raw)! { values << canonical_json(&item)! }
		return '[' + values.join(',') + ']'
	}
	if raw.starts_with('"') {
		decoded := json2.decode[string](raw, strict: true)!
		return quoted(&decoded)
	}
	if raw in ['null', 'true', 'false'] { return raw }
	if !raw.contains('.') && !raw.contains_any('eE') && raw != '-0' {
		if raw.starts_with('-') {
			if number := strconv.parse_int(raw, 10, 64) { return number.str() }
		} else {
			if number := strconv.parse_uint(raw, 10, 64) { return number.str() }
		}
	}
	number := strconv.atof64(raw)!
	if math.is_inf(number, 0) || math.is_nan(number) { return error('number out of range') }
	return number.str()
}

fn finite_json(value &json2.Any) ! {
	match value {
		f64 {
			if math.is_inf(value, 0) || math.is_nan(value) { return error('number out of range') }
		}
		[]json2.Any {
			for item in value { finite_json(&item)! }
		}
		map[string]json2.Any {
			for _, item in value { finite_json(&item)! }
		}
		else {}
	}
}

fn json_equal(left &string, right &string) bool {
	if *left == *right { return true }
	if left.starts_with('{') && right.starts_with('{') {
		lm := json_members(left, json_root_span(left) or { return false }) or { return false }
		rm := json_members(right, json_root_span(right) or { return false }) or { return false }
		if lm.len != rm.len { return false }
		for index, item in lm {
			other := &rm[index]
			if item.name != other.name { return false }
			a := (*left)[item.value.start..item.value.end]
			b := (*right)[other.value.start..other.value.end]
			if !json_equal(&a, &b) { return false }
		}
		return true
	}
	if left.starts_with('[') && right.starts_with('[') {
		a := array_values(left) or { return false }
		b := array_values(right) or { return false }
		if a.len != b.len { return false }
		for index, item in a { if !json_equal(&item, &b[index]) { return false } }
		return true
	}
	if left.contains_any('.eE') && right.contains_any('.eE') {
		a := strconv.atof64(*left) or { return false }
		b := strconv.atof64(*right) or { return false }
		return a == b
	}
	return false
}

fn tagged_fields(source &string, known &[]string) !map[string]string {
	root := json_root_span(source)!
	if (*source)[root.start] != `{` { return error('expected internally tagged object') }
	return raw_fields(source, known)!
}

fn quoted(value &string) string { return json2.encode(value.clone()) }

fn optional_string(value ?string) string {
	if text := value { return quoted(&text) }
	return 'null'
}

fn optional_u64(value ?u64) string {
	if number := value { return number.str() }
	return 'null'
}

fn wire_object(fields &[]string) string { return '{' + fields.join(',') + '}' }

fn field(name string, value string) string { return json2.encode(name) + ':' + value }

fn raw_fields(source &string, known &[]string) !map[string]string {
	normal := json_struct_text(source, known)!
	_ = json_value(&normal)!
	members := json_members(&normal, json_root_span(&normal)!)!
	reject_known_duplicates(&members, known)!
	mut fields := map[string]string{}
	for member in members {
		fields[member.name.clone()] = normal[member.value.start..member.value.end]
	}
	return fields
}

fn required(fields &map[string]string, name string) !string {
	if name !in *fields { return error('missing field `${name}`') }
	return (*fields)[name].clone()
}

fn string_field(fields &map[string]string, name string) !string {
	return json2.decode[string](required(fields, name)!, strict: true)!
}

struct OptionalString {
	value ?string
}

struct OptionalUnsigned {
	value ?u64
}

fn optional_string_field(fields &map[string]string, name string) !OptionalString {
	if name !in *fields || (*fields)[name] == 'null' { return OptionalString{} }
	return OptionalString{ value: json2.decode[string]((*fields)[name].clone(), strict: true)! }
}

fn unsigned_json(source &string) !u64 {
	if source.len == 0 { return error('expected unsigned integer') }
	for byte in source.bytes() {
		if byte < `0` || byte > `9` { return error('expected unsigned integer') }
	}
	return strconv.parse_uint(*source, 10, 64)!
}

fn optional_unsigned_field(fields &map[string]string, name string) !OptionalUnsigned {
	if name !in *fields || (*fields)[name] == 'null' { return OptionalUnsigned{} }
	raw := (*fields)[name].clone()
	return OptionalUnsigned{ value: unsigned_json(&raw)! }
}

fn array_values(source &string) ![]string {
	mut values := []string{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		values << (*source)[span.start..span.end]
	}
	return values
}

pub fn (part &MessagePart) to_json() string {
	if part.kind == .text { return '{"type":"text","text":' + quoted(&part.text) + '}' }
	mut image := ['"url":' + quoted(&part.image_url.url)]
	if detail := part.image_url.detail { image << '"detail":' + quoted(&detail) }
	return '{"type":"image_url","image_url":' + wire_object(&image) + '}'
}

pub fn (content &MessageContent) to_json() string {
	if !content.multipart { return quoted(&content.text) }
	mut parts := []string{}
	for part in &content.parts { parts << part.to_json() }
	return '[' + parts.join(',') + ']'
}

pub fn (function &FunctionContent) to_json() string {
	mut fields := ['"name":' + quoted(&function.name), '"arguments":' + quoted(&function.arguments)]
	if signature := function.thought_signature {
		fields << '"thought_signature":' + quoted(&signature)
	}
	return wire_object(&fields)
}

pub fn (call &ToolCall) to_json() string {
	return '{"id":' + quoted(&call.id) + ',"type":"function","function":' + call.function.to_json() + '}'
}

pub fn (message &RequestMessage) to_json() string {
	mut fields := ['"role":' + json2.encode(message.role.str())]
	content := if value := message.content { value.to_json() } else { 'null' }
	fields << '"content":' + content
	if message.role == .assistant {
		if message.tool_calls.len > 0 {
			mut calls := []string{}
			for call in &message.tool_calls { calls << call.to_json() }
			fields << '"tool_calls":[' + calls.join(',') + ']'
		}
		if reasoning := message.reasoning_content {
			fields << '"reasoning_content":' + quoted(&reasoning)
		}
		if details := message.reasoning_details {
			fields << '"reasoning_details":' + details.to_json()
		}
	} else if message.role == .tool {
		fields << '"tool_call_id":' + quoted(&message.tool_call_id)
	}
	return wire_object(&fields)
}

pub fn (tool &ToolDefinition) to_json() string {
	parameters := if value := tool.function.parameters { value.to_json() } else { 'null' }
	return '{"type":"function","function":{"name":' + quoted(&tool.function.name) + ',"description":' + optional_string(tool.function.description) + ',"parameters":' + parameters + '}}'
}

pub fn (choice &ToolChoice) to_json() string {
	return if choice.kind == .other {
		choice.other.to_json()
	} else {
		json2.encode(choice.kind.str())
	}
}

pub fn (request &Request) encode_json() !string {
	mut messages := []string{}
	for message in &request.messages {
		if message.role != .assistant && message.content == none {
			return error('non-assistant message requires content')
		}
		messages << message.to_json()
	}
	mut fields := ['"model":' + quoted(&request.model), '"messages":[' + messages.join(',') + ']',
		'"stream":' + request.stream.str()]
	if options := request.stream_options {
		fields << '"stream_options":{"include_usage":' + options.include_usage.str() + '}'
	}
	if count := request.max_completion_tokens { fields << '"max_completion_tokens":' + count.str() }
	if count := request.max_tokens { fields << '"max_tokens":' + count.str() }
	if request.stop.len > 0 { fields << '"stop":' + json2.encode(request.stop) }
	if temperature := request.temperature {
		fields << '"temperature":' + if math.is_nan(temperature) || math.is_inf(temperature, 0) {
			'null'
		} else {
			temperature.str()
		}
	}
	if choice := request.tool_choice { fields << '"tool_choice":' + choice.to_json() }
	if parallel := request.parallel_tool_calls {
		fields << '"parallel_tool_calls":' + parallel.str()
	}
	if request.tools.len > 0 {
		mut tools := []string{}
		for tool in &request.tools { tools << tool.to_json() }
		fields << '"tools":[' + tools.join(',') + ']'
	}
	if key := request.prompt_cache_key { fields << '"prompt_cache_key":' + quoted(&key) }
	if effort := request.reasoning_effort {
		fields << '"reasoning_effort":' + json2.encode(effort.str())
	}
	if tier := request.service_tier { fields << '"service_tier":' + json2.encode(tier.wire_name()) }
	return wire_object(&fields)
}

pub fn parse_message_content(source &string) !MessageContent {
	root := json_root_span(source)!
	if (*source)[root.start] == `"` {
		return MessageContent{ multipart: false, text: json2.decode[string](*source, strict: true)! }
	}
	mut parts := []MessagePart{}
	for raw in array_values(source)! {
		tag := tagged_fields(&raw, &['type'])!
		kind := string_field(&tag, 'type')!
		known := if kind == 'text' { ['type', 'text'] } else { ['type', 'image_url'] }
		fields := raw_fields(&raw, &known)!
		if kind == 'text' {
			parts << MessagePart{ text: string_field(&fields, 'text')! }
		} else if kind == 'image_url' {
			image_raw := required(&fields, 'image_url')!
			image := raw_fields(&image_raw, &['url', 'detail'])!
			parts << MessagePart{ kind: .image, image_url: ImageUrl{ url: string_field(&image, 'url')!, detail: (optional_string_field(&image, 'detail')!).value } }
		} else {
			return error('unknown message part `${kind}`')
		}
	}
	return MessageContent{ parts: parts }
}

pub fn parse_message(source &string) !RequestMessage {
	tag := tagged_fields(source, &['role'])!
	role_name := string_field(&tag, 'role')!
	role := match role_name {
		'assistant' { MessageRole.assistant }
		'user' { MessageRole.user }
		'system' { MessageRole.system }
		'tool' { MessageRole.tool }
		else { return error('unknown message role `${role_name}`') }
	}
	known := match role {
		.assistant { ['role', 'content', 'tool_calls', 'reasoning_content', 'reasoning_details'] }
		.tool { ['role', 'content', 'tool_call_id'] }
		else { ['role', 'content'] }
	}
	fields := raw_fields(source, &known)!
	mut content := ?MessageContent(none)
	if 'content' in fields && fields['content'] != 'null' {
		raw := fields['content'].clone()
		content = parse_message_content(&raw)!
	}
	if role != .assistant && content == none { return error('missing message content') }
	mut calls := []ToolCall{}
	mut reasoning := ?string(none)
	mut details := ?SharedJson(none)
	mut id := ''
	if role == .assistant {
		if 'tool_calls' in fields {
			calls_raw := fields['tool_calls'].clone()
			for raw in array_values(&calls_raw)! {
				call := raw_fields(&raw, &['id', 'type', 'function'])!
				if string_field(&call, 'type')! != 'function' {
					return error('unknown tool call type')
				}
				function_raw := required(&call, 'function')!
				function := raw_fields(&function_raw, &['name', 'arguments', 'thought_signature'])!
				calls << ToolCall{ id: string_field(&call, 'id')!, function: FunctionContent{ name: string_field(&function, 'name')!, arguments: string_field(&function, 'arguments')!, thought_signature: (optional_string_field(&function, 'thought_signature')!).value } }
			}
		}
		reasoning = (optional_string_field(&fields, 'reasoning_content')!).value
		if 'reasoning_details' in fields && fields['reasoning_details'] != 'null' {
			raw := fields['reasoning_details'].clone()
			details = shared_json(json_value(&raw)!)
		}
	} else if role == .tool {
		id = string_field(&fields, 'tool_call_id')!
	}
	return RequestMessage{ role: role, content: content, tool_calls: calls, reasoning_content: reasoning, reasoning_details: details, tool_call_id: id }
}

pub fn parse_usage(source &string) !Usage {
	fields := raw_fields(source, &['prompt_tokens', 'completion_tokens', 'total_tokens',
		'prompt_tokens_details'])!
	mut details := ?PromptTokensDetails(none)
	if 'prompt_tokens_details' in fields && fields['prompt_tokens_details'] != 'null' {
		raw := fields['prompt_tokens_details'].clone()
		d := raw_fields(&raw, &['cached_tokens', 'cache_write_tokens'])!
		details = PromptTokensDetails{ cached_tokens: (optional_unsigned_field(&d, 'cached_tokens')!).value, cache_write_tokens: (optional_unsigned_field(&d, 'cache_write_tokens')!).value }
	}
	return Usage{ prompt_tokens: (optional_unsigned_field(&fields, 'prompt_tokens')!).value, completion_tokens: (optional_unsigned_field(&fields, 'completion_tokens')!).value, total_tokens: (optional_unsigned_field(&fields, 'total_tokens')!).value, prompt_tokens_details: details }
}

pub fn parse_response(value &JsonValue) !Response {
	source := value.to_json()
	fields := raw_fields(&source, &['id', 'object', 'created', 'model', 'choices', 'usage'])!
	mut choices := []Choice{}
	choices_raw := required(&fields, 'choices')!
	for raw in array_values(&choices_raw)! {
		choice := raw_fields(&raw, &['index', 'message', 'finish_reason'])!
		index_raw := required(&choice, 'index')!
		index := unsigned_json(&index_raw)!
		if index > u64(0xffffffff) { return error('choice index is outside u32 range') }
		message_raw := required(&choice, 'message')!
		choices << Choice{ index: u32(index), message: parse_message(&message_raw)!, finish_reason: (optional_string_field(&choice, 'finish_reason')!).value }
	}
	created := required(&fields, 'created')!
	usage := required(&fields, 'usage')!
	return Response{ id: string_field(&fields, 'id')!, object: string_field(&fields, 'object')!, created: unsigned_json(&created)!, model: string_field(&fields, 'model')!, choices: choices, usage: parse_usage(&usage)! }
}

pub fn parse_embeddings(source &string) !OpenAiEmbeddingResponse {
	fields := raw_fields(source, &['data'])!
	raw := required(&fields, 'data')!
	mut data := []OpenAiEmbedding{}
	for item in array_values(&raw)! {
		entry := raw_fields(&item, &['embedding'])!
		embedding := required(&entry, 'embedding')!
		data << OpenAiEmbedding{ embedding: json2.decode[[]f32](embedding, strict: true)! }
	}
	return OpenAiEmbeddingResponse{ data: data }
}

pub fn (details &PromptTokensDetails) to_json() string {
	return '{"cached_tokens":' + optional_u64(details.cached_tokens) + ',"cache_write_tokens":' + optional_u64(details.cache_write_tokens) + '}'
}

pub fn (usage &Usage) to_json() string {
	mut fields := ['"prompt_tokens":' + optional_u64(usage.prompt_tokens),
		'"completion_tokens":' + optional_u64(usage.completion_tokens),
		'"total_tokens":' + optional_u64(usage.total_tokens)]
	if details := usage.prompt_tokens_details {
		fields << '"prompt_tokens_details":' + details.to_json()
	}
	return wire_object(&fields)
}

pub fn (choice &Choice) to_json() string {
	return '{"index":' + choice.index.str() + ',"message":' + choice.message.to_json() + ',"finish_reason":' + optional_string(choice.finish_reason) + '}'
}

pub fn (response &Response) to_json() string {
	mut choices := []string{}
	for choice in &response.choices { choices << choice.to_json() }
	return '{"id":' + quoted(&response.id) + ',"object":' + quoted(&response.object) + ',"created":' + response.created.str() + ',"model":' + quoted(&response.model) + ',"choices":[' + choices.join(',') + '],"usage":' + response.usage.to_json() + '}'
}
