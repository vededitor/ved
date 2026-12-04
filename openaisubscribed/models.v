// SPDX-License-Identifier: GPL-3.0-or-later
module openaisubscribed

pub fn all_models() []ChatGptModel {
	return [builtin_model(.gpt56_sol), builtin_model(.gpt56_terra), builtin_model(.gpt56_luna),
		builtin_model(.gpt55), builtin_model(.gpt54), builtin_model(.gpt54_mini)]
}

fn builtin_model(kind ModelKind) ChatGptModel {
	identifier := match kind {
		.gpt56_sol { 'gpt-5.6-sol' }
		.gpt56_terra { 'gpt-5.6-terra' }
		.gpt56_luna { 'gpt-5.6-luna' }
		.gpt55 { 'gpt-5.5' }
		.gpt54 { 'gpt-5.4' }
		else { 'gpt-5.4-mini' }
	}
	name := match kind {
		.gpt56_sol { 'GPT-5.6 Sol' }
		.gpt56_terra { 'GPT-5.6 Terra' }
		.gpt56_luna { 'GPT-5.6 Luna' }
		.gpt55 { 'GPT-5.5' }
		.gpt54 { 'GPT-5.4' }
		else { 'GPT-5.4 Mini' }
	}
	newer := kind in [.gpt56_sol, .gpt56_terra, .gpt56_luna]
	return ChatGptModel{
		kind:           kind
		identifier:     identifier.clone()
		name:           name.clone()
		max_tokens:     if newer {
			u64(372000)
		} else {
			u64(272000)
		}
		images:         true
		default_effort: if kind == .gpt56_sol {
			ReasoningEffort.low
		} else {
			ReasoningEffort.medium
		}
		efforts:        if newer {
			[ReasoningEffort.low, .medium, .high, .xhigh, .max]
		} else {
			[ReasoningEffort.low, .medium, .high, .xhigh]
		}
		priority:       kind != .gpt54_mini
	}
}

pub fn (model &'a ChatGptModel) id['a]() &'a string { return &model.identifier }

pub fn (model &'a ChatGptModel) display_name['a]() &'a string { return &model.name }

pub fn (model &ChatGptModel) max_token_count() u64 { return model.max_tokens }

pub fn (_ &ChatGptModel) max_output_tokens() ?u64 { return none }

pub fn (model &ChatGptModel) supports_images() bool { return model.images }

pub fn (model &ChatGptModel) default_reasoning_effort() ?ReasoningEffort {
	return copy_option(model.default_effort)
}

pub fn (model &'a ChatGptModel) supported_reasoning_efforts['a]() &'a []ReasoningEffort {
	return &model.efforts
}

pub fn (_ &ChatGptModel) supports_parallel_tool_calls() bool { return true }

pub fn (_ &ChatGptModel) supports_prompt_cache_key() bool { return true }

pub fn (model &ChatGptModel) supports_priority() bool { return model.priority }

pub fn (model &ChatGptModel) supports_ultrafast() bool {
	return model.kind == .discovered && model.ultrafast
}

pub fn codex_responses_request(model &ChatGptModel, request LanguageModelRequest, host &Host) !ResponseRequest {
	mut filtered := request
	if speed := filtered.speed {
		if (speed == .fast && !model.supports_priority()) || (speed == .ultrafast && !model.supports_ultrafast()) {
			filtered.speed = none
		}
	}
	return host.convert_request(filtered, ConversionOptions{ model_id: model.id().clone(), parallel_tool_calls: model.supports_parallel_tool_calls(), prompt_cache_key: model.supports_prompt_cache_key(), default_reasoning_effort: model.default_reasoning_effort(), supports_none_reasoning_effort: ReasoningEffort.none in *model.supported_reasoning_efforts(), provider_id: provider_id })!
}

pub fn codex_extra_headers(credentials &CodexCredentials, routing_cache_key ?&string) []Header {
	mut result := [Header{ name: 'originator', value: 'zed' },
		Header{ name: 'openai-beta', value: 'responses=experimental' }]
	if id := copy_option(credentials.account_id) {
		if id.len > 0 && valid_header_value(&id) {
			result << Header{ name: 'chatgpt-account-id', value: id.clone() }
		}
	}
	if key := routing_cache_key {
		if valid_header_value(key) {
			result << Header{ name: 'session-id', value: key.clone() }
			result << Header{ name: 'thread-id', value: key.clone() }
		}
	}
	return result
}

fn valid_header_value(value &string) bool {
	for byte in value.bytes() { if byte != 9 && (byte < 32 || byte == 127) { return false } }
	return true
}

pub fn model_from_catalog(entry CatalogModel) ChatGptModel {
	model := &entry
	mut default_effort := ?ReasoningEffort(none)
	if value := copy_option(model.default_reasoning_level) {
		default_effort = parse_reasoning_effort(&value)
	}
	mut efforts := []ReasoningEffort{}
	for preset in model.supported_reasoning_levels {
		if effort := parse_reasoning_effort(&preset.effort) { efforts << effort }
	}
	if efforts.len == 0 {
		if effort := default_effort { efforts << effort }
	}
	mut priority := 'fast' in model.additional_speed_tiers
	mut ultrafast := false
	for tier in model.service_tiers {
		if tier.id in ['priority', 'fast'] { priority = true }
		if tier.id == 'ultrafast' { ultrafast = true }
	}
	mut images := true
	if modalities := copy_option(model.input_modalities) { images = 'image' in modalities }
	maximum := model.context_window or { model.max_context_window or { u64(272000) } }
	return ChatGptModel{ kind: .discovered, identifier: model.slug.clone(), name: model.display_name.clone(), max_tokens: maximum, images: images, default_effort: default_effort, efforts: efforts, priority: priority, ultrafast: ultrafast }
}

pub fn parse_reasoning_effort(value &string) ?ReasoningEffort {
	return match *value {
		'none' { ?ReasoningEffort(.none) }
		'minimal' { ?ReasoningEffort(.minimal) }
		'low' { ?ReasoningEffort(.low) }
		'medium' { ?ReasoningEffort(.medium) }
		'high' { ?ReasoningEffort(.high) }
		'xhigh' { ?ReasoningEffort(.xhigh) }
		'max' { ?ReasoningEffort(.max) }
		else { none }
	}
}

pub fn language_model(model &ChatGptModel) LanguageModel {
	mut efforts := []EffortLevel{}
	for effort in *model.supported_reasoning_efforts() {
		if effort == .none { continue }
		name := match effort {
			.minimal { 'Minimal' }
			.low { 'Low' }
			.medium { 'Medium' }
			.high { 'High' }
			.xhigh { 'Extra High' }
			.max { 'Max' }
			else { '' }
		}
		value := match effort {
			.minimal { 'minimal' }
			.low { 'low' }
			.medium { 'medium' }
			.high { 'high' }
			.xhigh { 'xhigh' }
			.max { 'max' }
			else { '' }
		}
		efforts << EffortLevel{ name: name.clone(), value: value.clone(), is_default: model.default_reasoning_effort() == ?ReasoningEffort(effort) }
	}
	return LanguageModel{ id: model.id().clone(), name: model.display_name().clone(), provider_id: provider_id, provider_name: provider_name, telemetry_id: 'openai-subscribed/${*model.id()}', max_token_count: model.max_token_count(), max_output_tokens: model.max_output_tokens(), supports_tools: true, supports_images: model.supports_images(), tool_choice_all: true, preserve_request_prefix: true, supports_streaming_tools: true, supports_thinking: true, supports_fast_mode: model.supports_priority(), supports_ultrafast_mode: model.supports_ultrafast(), supports_server_side_compaction: true, supports_explicit_compaction: true, supported_effort_levels: efforts }
}
