// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicprovider

/// Pick the model from `models` whose id starts with the earliest matching
/// prefix in `preferred_prefixes`. Within a single prefix bucket the model
/// with the lexicographically greatest id wins, which roughly corresponds to
/// the highest version since Anthropic ids embed dated suffixes.
pub fn pick_preferred_model(models &[]Model, prefixes &[]string) ?Model {
	for prefix in prefixes {
		mut best := -1
		for index in 0 .. models.len {
			if models[index].id.starts_with(prefix) && (best < 0 || models[index].id >= models[best].id) {
				best = index
			}
		}
		if best >= 0 { return models[best].clone() }
	}
	return none
}

/// Convert a settings-defined `available_models` entry into an `anthropic::Model`.
pub fn available_model_to_anthropic_model(available &AvailableModel, api &ModelServices) Model {
	mode := available.mode or { ModelMode{} }
	thinking := mode.kind in [.thinking, .adaptive]
	adaptive := mode.kind == .adaptive
	speed := available.supports_fast_mode or { api.supports_fast_mode(&available.name) }
	mut headers := available.extra_beta_headers.clone()
	if speed && !contains_trimmed(&headers, fast_mode_beta_header) {
		headers << fast_mode_beta_header.to_owned()
	}
	if api.binds_thinking_blocks_to_prefix(&available.name) && !contains_trimmed(&headers, thinking_binding_controls_beta_header) {
		headers << thinking_binding_controls_beta_header.to_owned()
	}
	return Model{
		id:                         available.name.clone()
		display_name:               if name := available.display_name {
			name.clone()
		} else {
			available.name.clone()
		}
		max_input_tokens:           available.max_tokens
		max_output_tokens:          available.max_output_tokens or { u64(4096) }
		default_temperature:        available.default_temperature or { f32(1.0) }
		mode:                       mode
		thinking_types:             none
		supports_thinking:          thinking
		supports_adaptive_thinking: adaptive
		supports_images:            true
		supports_speed:             speed
		supports_compaction:        false
		supported_effort_levels:    if adaptive {
			[Effort.low, .medium, .high, .xhigh, .max]
		} else {
			[]Effort{}
		}
		tool_override:              clone_text(available.tool_override)
		extra_beta_headers:         headers
	}
}

fn unicode_space(value rune) bool {
	return value in [rune(9), rune(10), rune(11), rune(12), rune(13), rune(32), rune(0x85), rune(0xa0),
		rune(0x1680), rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (value >= 0x2000 && value <= 0x200a)
}

fn contains_trimmed(values &[]string, needle string) bool {
	expected := needle.runes()
	for index in 0 .. values.len {
		chars := values[index].runes()
		mut start := 0
		mut end := chars.len
		for start < end && unicode_space(chars[start]) { start++ }
		for end > start && unicode_space(chars[end - 1]) { end-- }
		if end - start != expected.len { continue }
		mut equal := true
		for offset in 0 .. expected.len {
			if chars[start + offset] != expected[offset] {
				equal = false
				break
			}
		}
		if equal { return true }
	}
	return false
}

pub fn language_model(model &Model, api &ModelServices) LanguageModel {
	mut value := api.new_language_model(model.id.clone(), model.display_name.clone(), provider_id.to_owned(), provider_name.to_owned(), 'anthropic/${model.id}', model.max_input_tokens)
	value.supports_tools = true
	value.supports_images = model.supports_images
	value.supports_streaming_tools = true
	value.tool_choice_support = ToolChoiceSupport{ auto: true, none: true, any: api.supports_forced_tool_use(&model.id) }
	value.supports_thinking = model.supports_thinking
	value.supports_fast_mode = model.supports_speed
	value.supports_ultrafast_mode = false
	value.refusal_fallback_model_id = if model.id.starts_with(fable_model_id_prefix) {
		?string(fable_fallback_model_id.to_owned())
	} else {
		?string(none)
	}
	value.supports_server_side_compaction = model.supports_compaction
	value.supports_explicit_compaction = model.supports_compaction
	value.supports_explicit_compaction_output_limit = model.supports_compaction
	value.minimum_explicit_compaction_input_tokens = if model.supports_compaction {
		?u64(min_compaction_trigger_tokens)
	} else {
		?u64(none)
	}
	mut efforts := []EffortLevel{}
	for effort in model.supported_effort_levels {
		name, wire := match effort {
			.low { 'Low', 'low' }
			.medium { 'Medium', 'medium' }
			.high { 'High', 'high' }
			.xhigh { 'XHigh', 'xhigh' }
			.max { 'Max', 'max' }
		}
		efforts << EffortLevel{ name: name.to_owned(), value: wire.to_owned(), is_default: effort == .high, supports_disabling_thinking: none }
	}
	value.supported_effort_levels = efforts
	value.max_output_tokens = model.max_output_tokens
	return value
}

fn clone_text(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn clone_thinking(value ?ThinkingTypes) ?ThinkingTypes {
	if types := value { return types.clone() }
	return none
}

pub fn settings(runtime &Runtime) AnthropicSettings { return runtime.settings() }

pub fn api_url(runtime &Runtime) string {
	configured := settings(runtime)
	return if configured.api_url.len == 0 {
		default_api_url.to_owned()
	} else {
		configured.api_url.clone()
	}
}
