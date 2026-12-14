// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelrequest

import sync.arc

// The source derives Clone for its request records. Ordinary strings and JSON
// values are copied; SharedText and reasoning-details Arcs retain shared owners.
pub fn (context &CompactedContext) clone() CompactedContext {
	return match context {
		ProviderCompactionState { context.clone() }
		SummaryContext {
			mut state := ?ProviderCompactionState(none)
			if context.provider_state != none { state = context.provider_state.clone() }
			SummaryContext{ content: context.content.clone(), provider_state: state }
		}
	}
}

pub fn (input &LanguageModelToolUseInput) clone() LanguageModelToolUseInput {
	return match input {
		JsonToolInput { JsonToolInput{input.value.clone()} }
		TextToolInput { TextToolInput{input.value.clone()} }
	}
}

pub fn (tool &LanguageModelToolUse) clone() LanguageModelToolUse {
	return LanguageModelToolUse{
		id:                tool.id.clone()
		name:              tool.name.clone()
		raw_input:         tool.raw_input.clone()
		input:             tool.input.clone()
		is_input_complete: tool.is_input_complete
		thought_signature: if value := tool.thought_signature {
			?string(value.clone())
		} else {
			none
		}
	}
}

pub fn (content &MessageContent) clone() MessageContent {
	return match content {
		Text { Text{content.text.clone()} }
		Thinking {
			Thinking{
				text:      content.text.clone()
				signature: if value := content.signature {
					?string(value.clone())
				} else {
					none
				}
			}
		}
		RedactedThinking { RedactedThinking{content.text.clone()} }
		LanguageModelImage { content.clone() }
		LanguageModelToolUse { content.clone() }
		LanguageModelToolResult { content.clone() }
		Compaction { Compaction{content.context.clone()} }
		ReasoningEffort {
			ReasoningEffort{ model_vendor: content.model_vendor, effort: content.effort.clone() }
		}
	}
}

pub fn (message &LanguageModelRequestMessage) clone() LanguageModelRequestMessage {
	mut content := []MessageContent{}
	for index in 0 .. message.content.len { content << message.content[index].clone() }
	mut details := ?arc.Arc[JsonValue](none)
	if message.reasoning_details != none { details = message.reasoning_details.clone() }
	return LanguageModelRequestMessage{
		role:              message.role
		content:           content
		cache:             message.cache
		reasoning_details: details
	}
}

pub fn (format &LanguageModelCustomToolFormat) clone() LanguageModelCustomToolFormat {
	return match format {
		TextFormat { TextFormat{} }
		GrammarFormat { GrammarFormat{format.syntax, format.definition.clone()} }
	}
}

pub fn (input &LanguageModelRequestToolInput) clone() LanguageModelRequestToolInput {
	return match input {
		FunctionToolInput {
			FunctionToolInput{input.input_schema.clone(), input.use_input_streaming}
		}
		CustomToolInput {
			mut format := ?LanguageModelCustomToolFormat(none)
			if input.format != none { format = input.format.clone() }
			CustomToolInput{format}
		}
	}
}

pub fn (tool &LanguageModelRequestTool) clone() LanguageModelRequestTool {
	return LanguageModelRequestTool{tool.name.clone(), tool.description.clone(), tool.input.clone()}
}

pub fn (request &LanguageModelRequest) clone() LanguageModelRequest {
	mut messages := []LanguageModelRequestMessage{}
	for index in 0 .. request.messages.len { messages << request.messages[index].clone() }
	mut tools := []LanguageModelRequestTool{}
	for index in 0 .. request.tools.len { tools << request.tools[index].clone() }
	return LanguageModelRequest{
		thread_id:         if value := request.thread_id { ?string(value.clone()) } else { none }
		prompt_cache_key:  if value := request.prompt_cache_key {
			?string(value.clone())
		} else {
			none
		}
		prompt_id:         if value := request.prompt_id { ?string(value.clone()) } else { none }
		intent:            request.intent
		messages:          messages
		tools:             tools
		tool_choice:       request.tool_choice
		stop:              request.stop.clone()
		temperature:       request.temperature
		thinking_allowed:  request.thinking_allowed
		thinking_effort:   if value := request.thinking_effort {
			?string(value.clone())
		} else {
			none
		}
		speed:             request.speed
		compact_at_tokens: request.compact_at_tokens
		max_output_tokens: request.max_output_tokens
	}
}
