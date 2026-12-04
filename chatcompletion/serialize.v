// SPDX-License-Identifier: GPL-3.0-or-later
module chatcompletion

// Preserve serde's wire names, tagged content variants, explicit nulls, and
// skip_serializing_if fields. Serializers borrow their inputs throughout.
pub fn serialize_response[E](value &ResponseStreamResult[E], encode_error fn (&E) string) string {
	if problem := owned_option(value.error) {
		return '{"error":' + encode_error(&problem) + '}'
	}
	if event := owned_option(value.event) { return event.to_json() }
	panic('ResponseStreamResult must contain an event or an error')
}

pub fn (value &ResponseStreamError) to_json() string {
	return json_object(&{
		'code':    encode_option(value.code)
		'type':    encode_option(value.error_type)
		'message': quoted(&value.message)
	})
}

pub fn (value &ResponseStreamEvent) to_json() string {
	mut choices := []string{}
	for choice in value.choices { choices << choice.to_json() }
	mut fields := {
		'choices': '[' + choices.join(',') + ']'
		'usage':   'null'
	}
	if usage := value.usage { fields['usage'] = usage.to_json() }
	return json_object(&fields)
}

pub fn (value &ChoiceDelta) to_json() string {
	mut fields := {
		'index':         value.index.str()
		'delta':         'null'
		'finish_reason': encode_option(value.finish_reason)
	}
	if delta := owned_option(value.delta) { fields['delta'] = delta.to_json() }
	return json_object(&fields)
}

pub fn (value &ResponseMessageDelta) to_json() string {
	mut fields := {
		'content': 'null'
	}
	if content := owned_option(value.content) { fields['content'] = content.to_json() }
	if text := owned_option(value.refusal) { fields['refusal'] = quoted(&text) }
	if text := owned_option(value.reasoning) { fields['reasoning'] = quoted(&text) }
	if text := owned_option(value.reasoning_content) { fields['reasoning_content'] = quoted(&text) }
	if calls := owned_option(value.tool_calls) {
		mut items := []string{}
		for call in calls { items << call.to_json() }
		fields['tool_calls'] = '[' + items.join(',') + ']'
	}
	if details := owned_option(value.reasoning_details) {
		fields['reasoning_details'] = details.text.clone()
	}
	return json_object(&fields)
}

pub fn (value &ResponseContent) to_json() string {
	if !value.is_parts { return quoted(&value.text) }
	mut items := []string{}
	for part in value.parts { items << part.to_json() }
	return '[' + items.join(',') + ']'
}

pub fn (value &ResponseContentPart) to_json() string {
	if value.kind == .text { return '{"type":"text","text":' + quoted(&value.text) + '}' }
	mut items := []string{}
	for part in value.thinking { items << part.to_json() }
	return '{"type":"thinking","thinking":[' + items.join(',') + ']}'
}

pub fn (value &ResponseThinkingPart) to_json() string {
	return '{"type":"text","text":' + quoted(&value.text) + '}'
}

pub fn (value &ToolCallChunk) to_json() string {
	mut fields := {
		'id':       encode_option(value.id)
		'function': 'null'
	}
	if index := value.index { fields['index'] = index.str() }
	if function := owned_option(value.function) { fields['function'] = function.to_json() }
	return json_object(&fields)
}

pub fn (value &FunctionChunk) to_json() string {
	mut fields := {
		'name':      encode_option(value.name)
		'arguments': encode_option(value.arguments)
	}
	if signature := owned_option(value.thought_signature) {
		fields['thought_signature'] = quoted(&signature)
	}
	return json_object(&fields)
}

pub fn (value &Usage) to_json() string {
	mut fields := {
		'prompt_tokens':     'null'
		'completion_tokens': 'null'
		'total_tokens':      'null'
	}
	if n := value.prompt_tokens { fields['prompt_tokens'] = n.str() }
	if n := value.completion_tokens { fields['completion_tokens'] = n.str() }
	if n := value.total_tokens { fields['total_tokens'] = n.str() }
	if details := value.prompt_tokens_details {
		fields['prompt_tokens_details'] = details.to_json()
	}
	return json_object(&fields)
}

pub fn (value &PromptTokensDetails) to_json() string {
	mut fields := {
		'cached_tokens':      'null'
		'cache_write_tokens': 'null'
	}
	if n := value.cached_tokens { fields['cached_tokens'] = n.str() }
	if n := value.cache_write_tokens { fields['cache_write_tokens'] = n.str() }
	return json_object(&fields)
}
