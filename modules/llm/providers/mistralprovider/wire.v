// SPDX-License-Identifier: GPL-3.0-or-later
module mistralprovider

import modules.llm.providers.googlecompletion as core

fn part_json(part &MessagePart) string {
	return match part.kind {
		.text { '{"type":"text","text":' + core.quote(&part.text) + '}' }
		.image_url { '{"type":"image_url","image_url":' + core.quote(&part.image_url) + '}' }
		.thinking {
			mut thoughts := []string{}
			for text in part.thinking {
				thoughts << '{"type":"text","text":' + core.quote(&text) + '}'
			}
			'{"type":"thinking","thinking":[' + thoughts.join(',') + ']}'
		}
	}
}

fn content_json(content &MessageContent) string {
	if !content.multipart { return core.quote(&content.text) }
	mut parts := []string{}
	for part in content.parts { parts << part_json(&part) }
	return '[' + parts.join(',') + ']'
}

pub fn (request &Request) to_json() string {
	mut fields := {
		'model':          core.quote(&request.model)
		'stream':         request.stream.str()
		'stream_options': '{"stream_tool_calls":' + request.stream_tool_calls.str() + '}'
	}
	mut messages := []string{}
	for message in request.messages {
		role := message.role.str()
		mut data := {
			'role': core.quote(&role)
		}
		if message.has_content { data['content'] = content_json(&message.content) }
		if message.role == .tool { data['tool_call_id'] = core.quote(&message.tool_call_id) }
		if message.tool_calls.len > 0 {
			mut calls := []string{}
			for call in message.tool_calls {
				calls << '{"id":' + core.quote(&call.id) + ',"type":"function","function":{"name":' + core.quote(&call.name) + ',"arguments":' + core.quote(&call.arguments) + '}}'
			}
			data['tool_calls'] = '[' + calls.join(',') + ']'
		}
		messages << core.object_json(&data)
	}
	fields['messages'] = '[' + messages.join(',') + ']'
	if maximum := request.max_tokens { fields['max_tokens'] = maximum.str() }
	if temperature := request.temperature { fields['temperature'] = temperature.str() }
	if choice := request.tool_choice {
		name := choice.str()
		fields['tool_choice'] = core.quote(&name)
	}
	if parallel := request.parallel_tool_calls { fields['parallel_tool_calls'] = parallel.str() }
	if effort := request.reasoning_effort {
		name := effort.str()
		fields['reasoning_effort'] = core.quote(&name)
	}
	if request.tools.len > 0 {
		mut tools := []string{}
		for tool in request.tools {
			tools << '{"type":"function","function":{"name":' + core.quote(&tool.name) + ',"description":' + core.quote(&tool.description) + ',"parameters":' + tool.parameters.raw + '}}'
		}
		fields['tools'] = '[' + tools.join(',') + ']'
	}
	return core.object_json(&fields)
}
