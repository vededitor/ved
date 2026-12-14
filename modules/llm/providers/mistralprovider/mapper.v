// SPDX-License-Identifier: GPL-3.0-or-later
module mistralprovider

import modules.llm.providers.googlecompletion as core

pub struct MistralEventMapper implements Owned {
mut:
	tool_calls_by_index map[int]RawToolCall
	parser              ToolArgumentParser
}

pub fn new_mapper(parser ToolArgumentParser) MistralEventMapper {
	return MistralEventMapper{ parser: parser }
}

pub fn (mut mapper MistralEventMapper) map_event(event StreamResponse) []core.CompletionEvent {
	if event.choices.len == 0 {
		return [core.CompletionEvent{ kind: .error, error: 'Response contained no choices' }]
	}
	choice := &event.choices[0]
	mut events := []core.CompletionEvent{}
	if content := owned_option(choice.delta.content) {
		if !content.multipart {
			events << core.CompletionEvent{ kind: .text, text: content.text.clone() }
		} else {
			for part in content.parts {
				match part.kind {
					.text { events << core.CompletionEvent{ kind: .text, text: part.text.clone() } }
					.thinking {
						for text in part.thinking {
							events << core.CompletionEvent{ kind: .thinking, text: text.clone() }
						}
					}
					.image_url {
						// We currently don't emit a separate event for images in responses.
					}
				}
			}
		}
	}
	for chunk in choice.delta.tool_calls {
		mut entry := if previous := mapper.tool_calls_by_index[chunk.index] {
			previous.clone()
		} else {
			RawToolCall{}
		}
		if id := chunk.id {
			if id.len > 0 && id != 'null' { entry.id = id.clone() }
		}
		if function := owned_option(chunk.function) {
			if name := function.name {
				if name.len > 0 { entry.name = name.clone() }
			}
			if arguments := function.arguments { entry.arguments += arguments }
		}
		if entry.id.len > 0 && entry.name.len > 0 {
			repaired := mapper.parser.fix_streamed_json(&entry.arguments)
			if input := core.parse_json(&repaired) {
				events << core.CompletionEvent{ kind: .tool_use, tool_use: core.ToolUse{ id: entry.id.clone(), name: core.shared_text(entry.name.clone()), is_input_complete: false, input: input, raw_input: entry.arguments.clone() } }
			}
		}
		mapper.tool_calls_by_index[chunk.index] = entry
	}
	if usage := event.usage {
		events << core.CompletionEvent{ kind: .usage_update, usage: core.TokenUsage{ input_tokens: usage.prompt_tokens, output_tokens: usage.completion_tokens } }
	}
	if finish := choice.finish_reason {
		match finish {
			'stop' { events << core.CompletionEvent{ kind: .stop, stop_reason: .end_turn } }
			'tool_calls' {
				finished := mapper.process_tool_calls()
				for completed in finished { events << completed.clone() }
				events << core.CompletionEvent{ kind: .stop, stop_reason: .tool_use }
			}
			else {
				eprintln('Unexpected Mistral stop_reason: ${finish}')
				events << core.CompletionEvent{ kind: .stop, stop_reason: .end_turn }
			}
		}
	}
	return events.clone()
}

pub fn (mut mapper MistralEventMapper) process_tool_calls() []core.CompletionEvent {
	mut results := []core.CompletionEvent{}
	// Rust HashMap drain order is deliberately unspecified. Cloning here makes
	// the V map iteration borrow independent before clear destroys its entries.
	calls := mapper.tool_calls_by_index.values().clone()
	mapper.tool_calls_by_index.clear()
	for call in calls {
		if call.id.len == 0 || call.name.len == 0 {
			results << core.CompletionEvent{ kind: .error, error: 'Received incomplete tool call: missing id or name' }
			continue
		}
		if input := mapper.parser.parse_tool_arguments(&call.arguments) {
			results << core.CompletionEvent{ kind: .tool_use, tool_use: core.ToolUse{ id: call.id.clone(), name: core.shared_text(call.name.clone()), is_input_complete: true, input: input, raw_input: call.arguments.clone() } }
		} else {
			results << core.CompletionEvent{ kind: .tool_use_json_parse_error, tool_use: core.ToolUse{ id: call.id.clone(), name: core.shared_text(call.name.clone()), raw_input: call.arguments.clone() }, error: err.msg() }
		}
	}
	return results
}

pub struct MappedStream implements Owned {
mut:
	mapper  MistralEventMapper
	source  ResponseStream
	pending []core.CompletionEvent
	index   int
}

pub fn (mapper MistralEventMapper) map_stream(source ResponseStream) MappedStream {
	return MappedStream{ mapper: mapper, source: source }
}

pub fn (mut stream MappedStream) next() ?core.CompletionEvent {
	for {
		if stream.index < stream.pending.len {
			event := stream.pending[stream.index].clone()
			stream.index++
			return event
		}
		item := stream.source.next()
		match item.kind {
			.response {
				stream.pending = stream.mapper.map_event(item.response)
				stream.index = 0
			}
			.error { return core.CompletionEvent{ kind: .error, error: item.error } }
			.end { return none }
		}
	}
	return none
}
