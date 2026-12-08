module copilotresponses

import json2

fn json_value[T](value T) json2.Any { return json2.decode[json2.Any](json2.encode(value)) or { panic('JSON encoder produced invalid JSON: ${err}') } }
fn clone_json(value &json2.Any) json2.Any { return json2.decode[json2.Any](json2.encode(value)) or { panic(err) } }

pub fn (tool &ToolDefinition) value() json2.Any {
	mut fields := {'type':json2.Any('function'),'name':json2.Any(tool.name.clone())}
	if v := tool.description { fields['description'] = v.clone() }
	if v := tool.parameters { fields['parameters'] = clone_json(&v) }
	if v := tool.strict { fields['strict'] = v }
	return json2.Any(fields)
}
pub fn (choice &ToolChoice) value() json2.Any {
	return match choice.kind { .auto { json2.Any('auto') } .required { json2.Any('required') } .none { json2.Any('none') } .other { choice.definition.value() } }
}

pub fn (content &ResponseInputContent) value() json2.Any {
	mut fields := {'type':json2.Any(content.kind.str())}
	if content.kind == .input_image {
		if url := content.image_url { fields['image_url'] = url.clone() }
		fields['detail'] = content.detail.str()
	} else { fields['text'] = content.text.clone() }
	return json2.Any(fields)
}

fn input_content_values(contents &[]ResponseInputContent) []json2.Any {
	mut result := []json2.Any{}
	for content in contents { result << content.value() }
	return result
}

pub fn (item &ResponseInputItem) value() json2.Any {
	mut fields := {'type':json2.Any(item.kind.str())}
	match item.kind {
		.message {
			fields['role'] = item.role.clone()
			if content := item.content { fields['content'] = input_content_values(&content) }
			if status := item.message_status { fields['status'] = status.clone() }
		}
		.function_call {
			fields['call_id'] = item.call_id.clone(); fields['name'] = item.name.clone(); fields['arguments'] = item.arguments.clone()
			if status := item.status { fields['status'] = status.str() }
			if signature := item.thought_signature { fields['thought_signature'] = signature.clone() }
		}
		.function_call_output {
			fields['call_id'] = item.call_id.clone()
			fields['output'] = if item.output.kind == .text { json2.Any(item.output.text.clone()) } else { json2.Any(input_content_values(&item.output.content)) }
			if status := item.status { fields['status'] = status.str() }
		}
		.reasoning {
			if id := item.id { fields['id'] = id.clone() }
			fields['summary'] = json_value(item.summary.clone())
			if encrypted := item.encrypted_content { fields['encrypted_content'] = encrypted.clone() }
		}
	}
	return json2.Any(fields)
}

pub fn (request &Request) json() string {
	mut items := []json2.Any{}
	for item in request.input { items << item.value() }
	mut fields := {'model':json2.Any(request.model.clone()),'input':json2.Any(items),'stream':json2.Any(request.stream),'store':json2.Any(request.store)}
	if temperature := request.temperature { fields['temperature'] = temperature }
	if max_tokens := request.max_output_tokens { fields['max_output_tokens'] = max_tokens }
	if request.tools.len > 0 {
		mut definitions := []json2.Any{}
		for tool in request.tools { definitions << tool.value() }
		fields['tools'] = definitions
	}
	if choice := request.tool_choice { fields['tool_choice'] = choice.value() }
	if reasoning := request.reasoning {
		mut value := {'effort':json2.Any(reasoning.effort.wire_name.clone())}
		if summary := reasoning.summary { value['summary'] = summary.str() }
		fields['reasoning'] = value
	}
	if include := request.include {
		mut values := []string{}
		for _ in include { values << 'reasoning.encrypted_content' }
		fields['include'] = json_value(values)
	}
	return json2.encode(fields)
}

pub fn is_vision_request(request &Request) bool {
	for item in request.input {
		if item.kind == .message { if parts := item.content { for part in parts { if part.kind == .input_image { return true } } } }
	}
	return false
}
