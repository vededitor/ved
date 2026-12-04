// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

pub fn decode_context_management(value &JsonValue) !ContextManagement {
	fields := value.object()!
	kind := required_string(&fields, 'type')!
	if kind != 'compaction' { return error('unknown context management type ${kind}') }
	return ContextManagement{ compact_threshold: required_number(&fields, 'compact_threshold')! }
}

pub fn decode_response_includable(value &JsonValue) !ResponseIncludable {
	name := value.as_string() or { return error('expected response includable string') }
	if name != 'reasoning.encrypted_content' { return error('unknown response includable ${name}') }
	return .reasoning_encrypted_content
}

pub fn decode_custom_tool_format(value &JsonValue) !CustomToolFormat {
	fields := value.object()!
	kind := required_string(&fields, 'type')!
	if kind == 'text' { return CustomToolFormat{} }
	if kind != 'grammar' { return error('unknown custom tool format ${kind}') }
	syntax := required_string(&fields, 'syntax')!
	parsed := match syntax {
		'lark' { CustomToolGrammarSyntax.lark }
		'regex' { CustomToolGrammarSyntax.regex }
		else { return error('unknown custom tool grammar syntax ${syntax}') }
	}
	return CustomToolFormat{ kind: .grammar, syntax: parsed, definition: required_string(&fields, 'definition')! }
}

pub fn decode_tool_definition(value &JsonValue) !ToolDefinition {
	fields := value.object()!
	kind := required_string(&fields, 'type')!
	name := required_string(&fields, 'name')!
	mut description := optional_string(&fields, 'description')!
	if kind == 'function' {
		strict := optional_bool(&fields, 'strict')!
		return ToolDefinition{ kind: .function, name: name, description: description.take(), parameters: optional_json(&fields, 'parameters'), strict: strict.value }
	}
	if kind == 'custom' {
		mut format := ?CustomToolFormat(none)
		if raw := optional_json(&fields, 'format') { format = decode_custom_tool_format(&raw)! }
		return ToolDefinition{ kind: .custom, name: name, description: description.take(), format: format }
	}
	return error('unknown tool definition type ${kind}')
}

pub fn decode_input_content(value &JsonValue) !ResponseInputContent {
	fields := value.object()!
	kind := required_string(&fields, 'type')!
	return match kind {
		'input_text' {
			ResponseInputContent{ kind: .text, text: required_string(&fields, 'text')! }
		}
		'input_image' {
			ResponseInputContent{ kind: .image, image_url: required_string(&fields, 'image_url')! }
		}
		'output_text' {
			ResponseInputContent{ kind: .output_text, text: required_string(&fields, 'text')!, annotations: default_array(&fields, 'annotations')! }
		}
		'refusal' {
			ResponseInputContent{ kind: .refusal, refusal: required_string(&fields, 'refusal')! }
		}
		else { return error('unknown response input content ${kind}') }
	}
}

fn decode_input_contents(values &[]JsonValue) ![]ResponseInputContent {
	mut result := []ResponseInputContent{cap: values.len}
	for i in 0 .. values.len {
		value := values[i]
		result << decode_input_content(&value)!
	}
	return result
}

pub fn decode_function_call_output_content(value &JsonValue) !ResponseFunctionCallOutputContent {
	if text := value.as_string() { return ResponseFunctionCallOutputContent{ text: text } }
	values := value.array()!
	return ResponseFunctionCallOutputContent{ is_list: true, list: decode_input_contents(&values)! }
}

pub fn decode_reasoning_content_part(value &JsonValue) !ReasoningContentPart {
	fields := value.object()!
	kind := required_string(&fields, 'type')!
	if kind != 'reasoning_text' { return ReasoningContentPart{ kind: .other } }
	return ReasoningContentPart{ text: required_string(&fields, 'text')! }
}

fn decode_reasoning_content(values &[]JsonValue) ![]ReasoningContentPart {
	mut parts := []ReasoningContentPart{cap: values.len}
	for i in 0 .. values.len {
		value := values[i]
		parts << decode_reasoning_content_part(&value)!
	}
	return parts
}

pub fn decode_compaction_item(value &JsonValue) !ResponseCompactionItem {
	fields := value.object()!
	mut name := optional_string(&fields, 'id')!
	mut id := ?SharedText(none)
	if text := name.take() { id = shared_text(text) }
	return ResponseCompactionItem{ id: id, encrypted_content: shared_text(required_string(&fields, 'encrypted_content')!) }
}

pub fn decode_reasoning_input(value &JsonValue) !ResponseReasoningInputItem {
	fields := value.object()!
	mut summary := []ResponseReasoningSummaryPart{}
	raw_summary := default_array(&fields, 'summary')!
	for i in 0 .. raw_summary.len {
		part := raw_summary[i].object()!
		kind := required_string(&part, 'type')!
		if kind != 'summary_text' { return error('unknown input reasoning summary part ${kind}') }
		summary << ResponseReasoningSummaryPart{ text: required_string(&part, 'text')! }
	}
	content := default_array(&fields, 'content')!
	mut id := optional_string(&fields, 'id')!
	mut encrypted := optional_string(&fields, 'encrypted_content')!
	mut status := optional_string(&fields, 'status')!
	return ResponseReasoningInputItem{ id: id.take(), summary: summary, content: decode_reasoning_content(&content)!, encrypted_content: encrypted.take(), status: status.take() }
}

pub fn decode_input_item(value &JsonValue) !ResponseInputItem {
	fields := value.object()!
	kind := required_string(&fields, 'type')!
	match kind {
		'message' {
			role := required_string(&fields, 'role')!
			content := required_array(&fields, 'content')!
			mut phase := optional_string(&fields, 'phase')!
			return ResponseInputItem{ kind: .message, message: ResponseMessageItem{ role: parse_role(&role)!, content: decode_input_contents(&content)!, phase: phase.take() } }
		}
		'function_call' {
			return ResponseInputItem{ kind: .function_call, function_call: ResponseFunctionCallItem{ call_id: required_string(&fields, 'call_id')!, name: required_string(&fields, 'name')!, arguments: required_string(&fields, 'arguments')! } }
		}
		'function_call_output' {
			output := required(&fields, 'output')!
			return ResponseInputItem{ kind: .function_call_output, function_call_output: ResponseFunctionCallOutputItem{ call_id: required_string(&fields, 'call_id')!, output: decode_function_call_output_content(&output)! } }
		}
		'custom_tool_call' {
			mut id := optional_string(&fields, 'id')!
			return ResponseInputItem{ kind: .custom_tool_call, custom_tool_call: ResponseCustomToolCallItem{ id: id.take(), call_id: required_string(&fields, 'call_id')!, name: required_string(&fields, 'name')!, input: required_string(&fields, 'input')! } }
		}
		'custom_tool_call_output' {
			output := required(&fields, 'output')!
			return ResponseInputItem{ kind: .custom_tool_call_output, custom_tool_call_output: ResponseCustomToolCallOutputItem{ call_id: required_string(&fields, 'call_id')!, output: decode_function_call_output_content(&output)! } }
		}
		'reasoning' {
			return ResponseInputItem{ kind: .reasoning, reasoning: decode_reasoning_input(value)! }
		}
		'compaction' {
			return ResponseInputItem{ kind: .compaction, compaction: decode_compaction_item(value)! }
		}
		'compaction_trigger' { return ResponseInputItem{ kind: .compaction_trigger } }
		else { return error('unknown response input item ${kind}') }
	}
}
