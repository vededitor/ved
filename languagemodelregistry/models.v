// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelregistry

pub fn (registry &LanguageModelRegistry) select_model(selected &SelectedModel, runtime &Runtime) ?LanguageModel {
	return select_model_owned(registry, selected, runtime)
}

fn select_model_owned(registry &LanguageModelRegistry, selected &SelectedModel, runtime &Runtime) ?LanguageModel {
	provider := registry.provider(selected.provider_name()) or { return none }
	mut models := ModelOwners{ values: runtime.provided_models(provider.get()) }
	for models.values.len > 0 {
		model := models.values.pop_left()
		if model.id == *selected.model_name() { return model }
	}
	return none
}

fn (registry &LanguageModelRegistry) configured(selected ?&SelectedModel, runtime &Runtime) []LanguageModel {
	if selection := selected { return optional_array(registry.select_model(selection, runtime)) }
	return []LanguageModel{}
}

pub fn (mut registry LanguageModelRegistry) select_default_model(selected ?&SelectedModel, runtime &Runtime) {
	registry.set_default_model(registry.configured(selected, runtime), runtime)
}

pub fn (mut registry LanguageModelRegistry) select_inline_assistant_model(selected ?&SelectedModel, runtime &Runtime) {
	registry.set_inline_assistant_model(registry.configured(selected, runtime))
}

pub fn (mut registry LanguageModelRegistry) select_commit_message_model(selected ?&SelectedModel, runtime &Runtime) {
	registry.set_commit_message_model(registry.configured(selected, runtime))
}

pub fn (mut registry LanguageModelRegistry) select_thread_summary_model(selected ?&SelectedModel, runtime &Runtime) {
	registry.set_thread_summary_model(registry.configured(selected, runtime))
}

pub fn (mut registry LanguageModelRegistry) select_compaction_model(selected ?&SelectedModel, runtime &Runtime) {
	registry.set_compaction_model(registry.configured(selected, runtime))
}

pub fn (mut registry LanguageModelRegistry) select_inline_alternative_models(alternatives []SelectedModel, runtime &Runtime) {
	mut selected := []LanguageModel{}
	for alternative in alternatives {
		if model := registry.select_model(&alternative, runtime) { selected << model }
	}
	registry.inline_alternatives = selected
}

pub fn (mut registry LanguageModelRegistry) set_default_model(models []LanguageModel, runtime &Runtime) {
	set_default_model_owned(mut registry, models, runtime)
}

fn set_default_model_owned(mut registry LanguageModelRegistry, models []LanguageModel, runtime &Runtime) {
	assert models.len <= 1
	previous := ModelOwners{ values: optional_array(registry.default_model(runtime)) }
	if !same_models(&previous.values, &models) { registry.emit(.default_model_changed, '') }
	registry.default_value = models
}

pub fn (mut registry LanguageModelRegistry) refresh_fallback_model(runtime &Runtime) {
	refresh_fallback_model_owned(mut registry, runtime)
}

fn refresh_fallback_model_owned(mut registry LanguageModelRegistry, runtime &Runtime) {
	if !registry.should_use_fallback || registry.fallback_value.len > 0 { return }
	providers := ProviderOwners{ values: registry.providers() }
	mut fallback := []LanguageModel{}
	for index in 0 .. providers.values.len {
		provider := providers.values[index].get()
		if !runtime.is_authenticated(provider) { continue }
		if model := runtime.provider_default_model(provider) {
			fallback << model
			break
		}
		recommended := ModelOwners{ values: runtime.recommended_models(provider) }
		if recommended.values.len > 0 {
			fallback << recommended.values[0].clone()
			break
		}
	}
	registry.set_fallback_model(fallback)
}

pub fn (mut registry LanguageModelRegistry) set_fallback_model(models []LanguageModel) {
	assert models.len <= 1
	if registry.default_value.len == 0 && !same_models(&registry.fallback_value, &models) {
		registry.emit(.default_model_changed, '')
	}
	registry.fallback_value = models
}

pub fn (mut registry LanguageModelRegistry) set_inline_assistant_model(models []LanguageModel) {
	assert models.len <= 1
	if !same_models(&registry.inline_value, &models) {
		registry.emit(.inline_assistant_model_changed, '')
	}
	registry.inline_value = models
}

pub fn (mut registry LanguageModelRegistry) set_commit_message_model(models []LanguageModel) {
	assert models.len <= 1
	if !same_models(&registry.commit_value, &models) {
		registry.emit(.commit_message_model_changed, '')
	}
	registry.commit_value = models
}

pub fn (mut registry LanguageModelRegistry) set_thread_summary_model(models []LanguageModel) {
	assert models.len <= 1
	if !same_models(&registry.summary_value, &models) {
		registry.emit(.thread_summary_model_changed, '')
	}
	registry.summary_value = models
}

pub fn (mut registry LanguageModelRegistry) set_compaction_model(models []LanguageModel) {
	assert models.len <= 1
	if !same_models(&registry.compaction_value, &models) {
		registry.emit(.compaction_model_changed, '')
	}
	registry.compaction_value = models
}

pub fn (registry &LanguageModelRegistry) default_model(runtime &Runtime) ?LanguageModel {
	if runtime.debug_simulate_no_provider() { return none }
	if registry.default_value.len > 0 { return registry.default_value[0].clone() }
	if registry.should_use_fallback { return optional_model(&registry.fallback_value) }
	return none
}

pub fn (registry &LanguageModelRegistry) authenticated_default_model(runtime &Runtime) ?LanguageModel {
	return authenticated_default_model_owned(registry, runtime)
}

fn authenticated_default_model_owned(registry &LanguageModelRegistry, runtime &Runtime) ?LanguageModel {
	model := registry.default_model(runtime) or { return none }
	providers := ProviderOwners{ values: registry.visible_providers() }
	for index in 0 .. providers.values.len {
		provider := providers.values[index].get()
		if provider.id == model.provider_id && runtime.is_authenticated(provider) { return model }
	}
	return none
}

pub fn (registry &LanguageModelRegistry) default_fast_model(runtime &Runtime) ?LanguageModel {
	return default_fast_model_owned(registry, runtime)
}

fn default_fast_model_owned(registry &LanguageModelRegistry, runtime &Runtime) ?LanguageModel {
	model := registry.default_model(runtime) or { return none }
	provider := registry.provider(&model.provider_id) or { return none }
	return runtime.provider_default_fast_model(provider.get())
}

pub fn (registry &LanguageModelRegistry) inline_assistant_model(runtime &Runtime) ?LanguageModel {
	if runtime.debug_simulate_no_provider() { return none }
	if registry.inline_value.len > 0 { return registry.inline_value[0].clone() }
	return registry.default_model(runtime)
}

pub fn (registry &LanguageModelRegistry) commit_message_model(runtime &Runtime) ?LanguageModel {
	if runtime.debug_simulate_no_provider() { return none }
	if registry.commit_value.len > 0 { return registry.commit_value[0].clone() }
	if model := registry.default_fast_model(runtime) { return model }
	return registry.default_model(runtime)
}

pub fn (registry &LanguageModelRegistry) thread_summary_model(runtime &Runtime) ?LanguageModel {
	if runtime.debug_simulate_no_provider() { return none }
	if registry.summary_value.len > 0 { return registry.summary_value[0].clone() }
	if model := registry.default_fast_model(runtime) { return model }
	return registry.default_model(runtime)
}

pub fn (registry &LanguageModelRegistry) compaction_model(runtime &Runtime) ?LanguageModel {
	if runtime.debug_simulate_no_provider() { return none }
	return optional_model(&registry.compaction_value)
}

pub fn (registry &'a LanguageModelRegistry) inline_alternative_models['a]() &'a []LanguageModel {
	return &registry.inline_alternatives
}
