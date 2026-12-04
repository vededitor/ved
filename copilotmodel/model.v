// SPDX-License-Identifier: GPL-3.0-or-later
module copilotmodel

import math
import sync.arc

pub fn language_model(host &Host, model &Model) LanguageModel {
	mut levels := []EffortLevel{}
	for level in model.reasoning_effort_levels {
		name := match level {
			'low' { 'Low'.to_owned() }
			'medium' { 'Medium'.to_owned() }
			'high' { 'High'.to_owned() }
			'xhigh' { 'Extra High'.to_owned() }
			else { level.clone() }
		}
		levels << EffortLevel{ name: name, value: level.clone(), is_default: level == 'high' }
	}
	updates := if model.supports_messages {
		host.supports_mid_conversation_system(&model.id)
	} else {
		model.supports_response
	}
	mut cost := ?CostInfo(none)
	if token := model.token_cost {
		cost = CostInfo{ kind: .token, input_token_cost_per_1m: token.input_dollars_per_1m, output_token_cost_per_1m: token.output_dollars_per_1m }
	} else if multiplier := model.multiplier {
		cost = CostInfo{ kind: .request, cost_per_request: multiplier }
	}
	return LanguageModel{ id: model.id.clone(), name: model.display_name.clone(), provider_id: provider_id, provider_name: provider_name, telemetry_id: 'copilot_chat/${model.id}', max_token_count: model.max_token_count, supports_tools: model.supports_tools, supports_streaming_tools: true, supports_images: model.supports_vision, supports_thinking: model.can_think, supports_system_prompt_updates: updates, supported_effort_levels: levels, tool_choice_support: ToolChoiceSupport{ auto: model.supports_tools, any: model.supports_tools, none: model.supports_tools }, cost_info: cost, max_input_tokens: model.max_prompt_tokens or { model.max_token_count }, max_output_tokens: model.max_output_tokens }
}

pub fn compute_thinking_budget(min_budget ?u32, max_budget ?u32, max_output_tokens u32) ?u32 {
	minimum := min_budget or { u32(1024) }
	output_limit := if max_output_tokens > 0 { max_output_tokens - 1 } else { u32(0) }
	maximum := max_budget or { output_limit }
	normalized := math.max(u32(16000), minimum)
	return math.min(math.min(normalized, maximum), output_limit)
}

pub fn intent_to_chat_location(intent ?CompletionIntent) ChatLocation {
	value := intent or { return .panel }
	return match value {
		.user_prompt, .subagent, .tool_results, .create_file, .edit_file { .agent }
		.thread_summarization, .thread_context_summarization { .panel }
		.inline_assist { .editor }
		.terminal_inline_assist { .terminal }
		.generate_git_commit_message { .other }
	}
}

fn is_user_initiated(intent ?CompletionIntent) bool {
	value := intent or { return true }
	return value in [.user_prompt, .thread_context_summarization, .inline_assist,
		.terminal_inline_assist, .generate_git_commit_message]
}

fn converted_tools(tools &[]RequestTool) ![]FunctionTool {
	mut result := []FunctionTool{}
	for tool in tools {
		if tool.custom { return error('Copilot Chat does not support custom tools') }
		result << FunctionTool{ name: tool.name.clone(), description: tool.description.clone(), parameters: tool.input_schema.clone() }
	}
	return result
}

fn response_effort(value ?string) ReasoningEffort {
	text := value or { return .medium }
	return match text {
		'none' { .none }
		'minimal' { .minimal }
		'low' { .low }
		'medium' { .medium }
		'high' { .high }
		'xhigh' { .xhigh }
		else { .medium }
	}
}

fn clamp_output(limit u64) u32 { return u32(math.min(limit, u64(0xffffffff))) }

pub enum MapperKind {
	chat
	responses
	mapped
}

pub struct CompletionStream implements Owned {
	host   Host
	permit NativeResource
	kind   MapperKind
pub mut:
	upstream        NativeStream
	chat_mapper     ChatEventMapper
	response_mapper CopilotResponsesEventMapper
}

pub struct CompletionPoll implements Owned {
pub:
	pending bool
	done    bool
	events  []CompletionResult
}

// Pending is distinct from EOF, so native event loops can resume the stream.
pub fn (mut stream CompletionStream) next() CompletionPoll {
	read := stream.upstream.next(mut stream.upstream.resource)
	if read.pending || read.done { return CompletionPoll{ pending: read.pending, done: read.done } }
	if failure := read.error {
		return CompletionPoll{ events: [CompletionResult{ error: failure.clone() }] }
	}
	events := match stream.kind {
		.chat { stream.chat_mapper.map_chat_event(&stream.host, read.event.chat) }
		.responses { stream.response_mapper.map_response_event(&stream.host, read.event.responses) }
		.mapped { [read.event.mapped.clone()] }
	}
	return CompletionPoll{ events: events }
}

pub fn stream_completion(host &Host, model &Model, copilot &arc.Arc[NativeResource], limiter &arc.Arc[NativeResource], request Request, cx &arc.Arc[NativeResource]) !CompletionStream {
	provider_key := provider_id.to_owned()
	provider_display := provider_name.to_owned()
	user_initiated := is_user_initiated(request.intent)
	location := intent_to_chat_location(request.intent)
	if model.supports_messages {
		max_output := model.max_output_tokens or { request.max_output_tokens or { return error('Copilot did not provide an output limit for this model') } }
		mut effort := ?string(none)
		if configured := request.thinking_effort {
			effort = host.parse_anthropic_effort(&configured)
		}
		mode := if model.supports_adaptive_thinking {
			AnthropicMode{ thinking: true }
		} else if model.supports_thinking {
			AnthropicMode{ thinking: true, budget_tokens: compute_thinking_budget(model.min_thinking_budget, model.max_thinking_budget, clamp_output(max_output)) }
		} else {
			AnthropicMode{}
		}
		mut anthropic := host.into_anthropic(request, model.id.clone(), 0, max_output, mode, false, &provider_key)!
		anthropic.temperature = none
		for mut tool in anthropic.tools { tool.eager_input_streaming = false }
		if model.supports_adaptive_thinking && anthropic.thinking in [.enabled, .adaptive] {
			anthropic.thinking = .adaptive
			anthropic.summarized_display = true
			anthropic.block_binding = none
			anthropic.output_effort = effort
		}
		beta := if !model.supports_adaptive_thinking && model.supports_thinking {
			?string('interleaved-thinking-2025-05-14'.to_owned())
		} else {
			?string(none)
		}
		body := host.serialize_anthropic_stream(anthropic, true)!
		permit := host.acquire_limiter(limiter.get())!
		native := host.stream_messages(copilot.clone(), body, location, user_initiated, beta, cx.clone())!
		mapped := host.map_anthropic_stream(native, &provider_display, &provider_key, cx.clone())!
		return CompletionStream{ host: *host, permit: permit, kind: .mapped, upstream: mapped }
	}
	if model.supports_response {
		converted := into_copilot_responses(host, model, request)!
		permit := host.acquire_limiter(limiter.get())!
		native := host.stream_responses(copilot.clone(), converted, location, user_initiated, cx.clone())!
		mapper := new_responses_mapper()
		mapped := mapper.map_stream(*host, native, permit)
		return host.stream_in_background(mapped, cx.clone())!
	}
	converted := into_copilot_chat(host, model, request)!
	streaming := converted.stream
	permit := host.acquire_limiter(limiter.get())!
	native := host.stream_chat(copilot.clone(), converted, location, user_initiated, cx.clone())!
	return map_to_language_model_completion_events(*host, native, streaming, permit)
}

fn (item &ReasoningItem) copy_id() ?string {
	if value := item.id { return value.clone() }
	return none
}

fn (item &ReasoningItem) copy_encrypted() ?string {
	if value := item.encrypted_content { return value.clone() }
	return none
}

fn (item &OutputItem) copy_signature() ?string {
	if value := item.thought_signature { return value.clone() }
	return none
}

fn (item &OutputItem) copy_encrypted() ?string {
	if value := item.encrypted_content { return value.clone() }
	return none
}

fn (item &ToolUse) copy_signature() ?string {
	if value := item.thought_signature { return value.clone() }
	return none
}

fn (mapper &ChatEventMapper) copy_opaque() ?string {
	if value := mapper.reasoning_opaque { return value.clone() }
	return none
}

fn (mapper &ChatEventMapper) copy_text() ?string {
	if value := mapper.reasoning_text { return value.clone() }
	return none
}
