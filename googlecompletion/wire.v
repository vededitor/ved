// SPDX-License-Identifier: GPL-3.0-or-later
module googlecompletion

import json2

// Typed serde_json adapter. Canonicalization keeps embedded objects as objects,
// including arbitrary JSON Schema keywords and streamed function arguments.
pub fn parse_json(text &string) !JsonValue {
	value := json2.decode[json2.Any](text.clone())!
	return JsonValue{ raw: canonical_json(&value) }
}

fn canonical_json(value &json2.Any) string {
	match value {
		map[string]json2.Any {
			mut fields := map[string]string{}
			for key, item in value { fields[key.clone()] = canonical_json(&item) }
			return object_json(&fields)
		}
		[]json2.Any {
			mut parts := []string{}
			for item in value { parts << canonical_json(&item) }
			return '[' + parts.join(',') + ']'
		}
		else { return value.json_str() }
	}
}

pub fn quote(value &string) string { return json2.Any(value.clone()).json_str() }

pub fn object_json(fields &map[string]string) string {
	mut keys := fields.keys()
	keys.sort()
	mut parts := []string{}
	for key in keys { parts << quote(&key) + ':' + fields[key] }
	return '{' + parts.join(',') + '}'
}

pub fn string_array_json(values &[]string) string {
	mut parts := []string{}
	for value in values { parts << quote(value) }
	return '[' + parts.join(',') + ']'
}

fn inline_data_json(data &InlineData) string {
	return '{"inlineData":{"mimeType":' + quote(&data.mime_type) + ',"data":' + quote(&data.data) + '}}'
}

pub fn (part &Part) to_json() string {
	mut fields := map[string]string{}
	match part.kind {
		.text {
			fields['text'] = quote(&part.text)
			if part.thought { fields['thought'] = 'true' }
			if signature := part.thought_signature {
				fields['thoughtSignature'] = quote(&signature)
			}
		}
		.inline_data { return inline_data_json(&part.inline_data) }
		.function_call {
			mut call := {
				'name': quote(&part.name)
				'args': part.args.raw.clone()
			}
			if id := part.id { call['id'] = quote(&id) }
			fields['functionCall'] = object_json(&call)
			if signature := part.thought_signature {
				fields['thoughtSignature'] = quote(&signature)
			}
		}
		.function_response {
			mut response := {
				'name':     quote(&part.name)
				'response': part.response.raw.clone()
			}
			if id := part.id { response['id'] = quote(&id) }
			if part.response_parts.len > 0 {
				mut images := []string{}
				for data in part.response_parts { images << inline_data_json(&data) }
				response['parts'] = '[' + images.join(',') + ']'
			}
			fields['functionResponse'] = object_json(&response)
		}
	}
	return object_json(&fields)
}

fn parts_json(parts &[]Part) string {
	mut values := []string{}
	for part in parts { values << part.to_json() }
	return '[' + values.join(',') + ']'
}

pub fn (request &GenerateContentRequest) to_json() string {
	mut fields := map[string]string{}
	if request.model_id.len > 0 {
		model := 'models/' + request.model_id
		fields['model'] = quote(&model)
	}
	if request.has_system_instruction {
		fields['systemInstruction'] = '{"parts":' + parts_json(&request.system_instruction) + '}'
	}
	mut contents := []string{}
	for content in request.contents {
		contents << '{"role":' + quote(&content.role) + ',"parts":' + parts_json(&content.parts) + '}'
	}
	fields['contents'] = '[' + contents.join(',') + ']'
	config := &request.generation_config
	mut generation := {
		'candidateCount': config.candidate_count.str()
		'stopSequences':  string_array_json(&config.stop_sequences)
	}
	if maximum := config.max_output_tokens { generation['maxOutputTokens'] = maximum.str() }
	if temperature := config.temperature { generation['temperature'] = temperature.str() }
	if thinking := config.thinking_config {
		mut options := map[string]string{}
		if budget := thinking.thinking_budget { options['thinkingBudget'] = budget.str() }
		if level := thinking.thinking_level {
			name := level.str().to_upper()
			options['thinkingLevel'] = quote(&name)
		}
		if include := thinking.include_thoughts { options['includeThoughts'] = include.str() }
		generation['thinkingConfig'] = object_json(&options)
	}
	fields['generationConfig'] = object_json(&generation)
	if request.tools.len > 0 {
		mut declarations := []string{}
		for tool in request.tools {
			declarations << '{"name":' + quote(&tool.name) + ',"description":' + quote(&tool.description) + ',"parametersJsonSchema":' + tool.parameters_json_schema.raw + '}'
		}
		fields['tools'] = '[{"functionDeclarations":[' + declarations.join(',') + ']}]'
	}
	if choice := request.tool_choice {
		mode := choice.str().to_upper()
		fields['toolConfig'] = '{"functionCallingConfig":{"mode":' + quote(&mode) + '}}'
	}
	return object_json(&fields)
}
