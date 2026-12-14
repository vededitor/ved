// SPDX-License-Identifier: GPL-3.0-or-later
module xaisubscribed

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire

pub enum SuperGrokModel {
	grok47
	grok46
	grok45
	grok_build01
}

pub fn all_models() []SuperGrokModel { return [.grok47, .grok46, .grok45, .grok_build01] }

pub fn (model SuperGrokModel) x_ai_model() ?XaiModel {
	return match model {
		.grok47 { XaiModel.grok47 }
		.grok46 { XaiModel.grok46 }
		.grok45 { XaiModel.grok45 }
		// grok-build-0.1 is SuperGrok-only; it is not in the BYOK catalog.
		.grok_build01 { none }
	}
}

pub fn (model SuperGrokModel) id() string {
	return match model {
		.grok47 { 'grok-4.7' }
		.grok46 { 'grok-4.6' }
		.grok45 { 'grok-4.5' }
		.grok_build01 { 'grok-build-0.1' }
	}
}

pub fn (model SuperGrokModel) display_name() string {
	return match model {
		.grok47 { 'Grok 4.7' }
		.grok46 { 'Grok 4.6' }
		.grok45 { 'Grok 4.5' }
		.grok_build01 { 'Grok Build 0.1' }
	}
}

pub fn (model SuperGrokModel) max_token_count(models &ModelServices) u64 {
	if native := model.x_ai_model() { return models.capabilities(native).max_token_count }
	return 256000
}

pub fn (model SuperGrokModel) max_output_tokens(models &ModelServices) ?u64 {
	if native := model.x_ai_model() { return models.capabilities(native).max_output_tokens }
	return u64(64000)
}

pub fn (model SuperGrokModel) supports_images(models &ModelServices) bool {
	if native := model.x_ai_model() { return models.capabilities(native).images }
	return true
}

pub fn (model SuperGrokModel) supports_tools(models &ModelServices) bool {
	if native := model.x_ai_model() { return models.capabilities(native).tools }
	return true
}

pub fn (model SuperGrokModel) supports_parallel_tool_calls(models &ModelServices) bool {
	if native := model.x_ai_model() { return models.capabilities(native).parallel_tool_calls }
	return true
}

pub fn (model SuperGrokModel) supports_reasoning_effort(models &ModelServices) bool {
	if native := model.x_ai_model() { return models.capabilities(native).reasoning_effort }
	return false
}

pub fn advertised_reasoning_efforts(model SuperGrokModel) []wire.ReasoningEffort {
	// xAI rejects `reasoning_effort: "none"` on grok-4.5 and newer. Compact and
	// title requests disable thinking, so we omit the field instead of sending none.
	return match model {
		.grok45 { [wire.ReasoningEffort.low, .medium, .high] }
		.grok46, .grok47 { [wire.ReasoningEffort.low, .medium, .high, .xhigh] }
		else { []wire.ReasoningEffort{} }
	}
}

pub fn default_thinking_reasoning_effort(model SuperGrokModel) ?wire.ReasoningEffort {
	return if model == .grok_build01 { none } else { wire.ReasoningEffort.high }
}

pub fn reasoning_effort_for_request(request &LanguageModelRequest, model SuperGrokModel) ?wire.ReasoningEffort {
	efforts := advertised_reasoning_efforts(model)
	if efforts.len == 0 || !request.thinking_allowed { return none }
	if request.thinking_effort.present {
		for effort in efforts {
			if effort.str() == request.thinking_effort.value && effort != .none { return effort }
		}
	}
	return default_thinking_reasoning_effort(model)
}

pub fn supported_thinking_effort_levels(model SuperGrokModel) []core.LanguageModelEffortLevel {
	mut result := []core.LanguageModelEffortLevel{}
	default_effort := default_thinking_reasoning_effort(model)
	for effort in advertised_reasoning_efforts(model) {
		if effort in [.none, .max] { continue }
		name := match effort {
			.minimal { 'Minimal' }
			.low { 'Low' }
			.medium { 'Medium' }
			.high { 'High' }
			.xhigh { 'Extra High' }
			else { '' }
		}
		result << core.LanguageModelEffortLevel{ name: core.shared_string(name), value: core.shared_string(effort.str()), is_default: if default_value := default_effort {
			default_value == effort
		} else {
			false
		} }
	}
	return result
}

pub fn map_completion_error(problem core.LanguageModelCompletionError) core.LanguageModelCompletionError {
	if problem.kind == .provider_rejection && problem.category.kind == .permission && problem.provider == provider_name {
		return core.LanguageModelCompletionError{ kind: .provider_rejection, provider: problem.provider.clone(), status: problem.status, raw_code: if code := problem.raw_code {
			code.clone()
		} else {
			none
		}, message: inference_forbidden_message.to_owned(), retry_after: problem.retry_after, category: problem.category }
	}
	return problem
}

/// Describes a SuperGrok model as a [`LanguageModel`].
pub fn language_model(model SuperGrokModel, models &ModelServices) LanguageModel {
	mut value := models.new_language_model(model.id(), model.display_name(), provider_id, provider_name, '${provider_id}/${model.id()}', model.max_token_count(models))
	value.supports_tools = model.supports_tools(models)
	value.supports_images = model.supports_images(models)
	value.supports_streaming_tools = true
	value.tool_choice_support = ToolChoiceSupport{ auto: true, none: true, any: true }
	value.supports_thinking = model.supports_reasoning_effort(models)
	value.supported_effort_levels = supported_thinking_effort_levels(model)
	value.max_output_tokens = model.max_output_tokens(models)
	value.supports_split_token_display = true
	return value
}

struct RuntimeModels {
	host &Host
}

fn (models &RuntimeModels) capabilities(model XaiModel) ModelCapabilities {
	return models.host.capabilities(model)
}

fn (models &RuntimeModels) new_language_model(id string, name string, pid string, pname string, telemetry string, max_input u64) LanguageModel {
	return models.host.new_language_model(id, name, pid, pname, telemetry, max_input)
}
