// SPDX-License-Identifier: GPL-3.0-or-later
module evalcli

import modules.project.lsplogstore as native

pub fn selected_model(model_name &string) !SelectedModel {
	parts := model_name.split_nth('/', 2)
	if parts.len != 2 {
		return error('Invalid model identifier format: `${*model_name}`. Expected `provider_id/model_id`')
	}
	if parts[0].len == 0 || parts[1].len == 0 {
		return error("Provider and model ids can't be empty: `${*model_name}`")
	}
	return SelectedModel{ provider: parts[0].clone(), model: parts[1].clone() }
}

pub fn selected_model_name(selected &SelectedModel) string {
	return '${selected.provider}/${selected.model}'
}

pub fn openai_compatible_providers_override(mut host Host) ?string {
	name := openai_compatible_providers_env
	value := host.env(&name) or { return none }
	if trim_space(&value).len == 0 { return none }
	return value
}

pub fn anthropic_available_models_override(mut host Host) ?string {
	name := anthropic_available_models_env
	value := host.env(&name) or { return none }
	if trim_space(&value).len == 0 { return none }
	return value
}

pub fn apply_openai_compatible_providers(providers_json &string, mut host Host) ! {
	settings := '{"language_models": {"openai_compatible": ${*providers_json}}}'
	host.set_user_settings(&settings) or { return error('applying openai_compatible provider settings: ${err}') }
}

pub fn apply_anthropic_available_models(models_json &string, mut host Host) ! {
	settings := '{"language_models": {"anthropic": {"available_models": ${*models_json}}}}'
	host.set_user_settings(&settings) or { return error('applying anthropic available_models settings: ${err}') }
}

pub fn model_id_matches_selected(provider_id &string, available &string, selected &string) bool {
	if *available == *selected { return true }
	if *provider_id != 'anthropic' { return false }
	return anthropic_model_ids_match(available, selected)
}

pub fn anthropic_model_alias_base(model_id &string) string {
	// Strip suffixes in exactly the source order, once each.
	return model_id.trim_string_right('-latest').trim_string_right('-thinking').trim_string_right('-1m-context')
}

pub fn anthropic_dated_model_id_matches_base(available &string, selected &string) bool {
	if !available.starts_with(*selected) { return false }
	suffix := (*available)[selected.len..]
	if !suffix.starts_with('-') { return false }
	date := suffix[1..]
	if date.len != 8 { return false }
	for b in date { if b < `0` || b > `9` { return false } }
	return true
}

pub fn anthropic_model_ids_match(available &string, selected &string) bool {
	a := anthropic_model_alias_base(available)
	s := anthropic_model_alias_base(selected)
	return a == s || anthropic_dated_model_id_matches_base(&a, &s)
}

pub fn find_available_model(selected &SelectedModel, mut host Host) ?Model {
	models := host.available_models()
	for i in 0 .. models.len {
		if models[i].provider == selected.provider && models[i].id == selected.model {
			return models[i].clone()
		}
	}
	mut best := -1
	for i in 0 .. models.len {
		if models[i].provider == selected.provider && model_id_matches_selected(&models[i].provider, &models[i].id, &selected.model) {
			if best < 0 || models[i].id >= models[best].id { best = i }
		}
	}
	if best < 0 { return none }
	return models[best].clone()
}

pub fn ensure_provider_authenticated(selected &SelectedModel, mut host Host) ! {
	providers := host.providers()
	for provider in providers {
		if provider.id != selected.provider { continue }
		if !provider.authenticated {
			return error('Provider ${selected.provider} is not authenticated')
		}
		return
	}
	return error('Provider ${selected.provider} not found')
}

pub fn model_not_found_error(model_name &string, mut host Host) string {
	models := host.available_models()
	mut names := []string{}
	for model in models { names << '${model.provider}/${model.id}' }
	available := if names.len == 0 { '(none)' } else { names.join(', ') }
	return 'Model ${*model_name} not found. Available: ${available}'
}

pub fn wait_for_model(selected SelectedModel) ModelWait { return ModelWait{ selected: selected } }

pub fn (mut wait ModelWait) poll(mut host Host) PollState {
	if wait.done { return .ready }
	if wait.started_at == none { wait.started_at = host.now_ms() }
	if wait.timers.len > 0 {
		timer := wait.timers[0].clone()
		if host.poll_timer(&timer) == .pending { return .pending }
		wait.timers = []native.Entity{}
	}
	if model := find_available_model(&wait.selected, mut host) {
		_ = model.id.len
		wait.done = true
		return .ready
	}
	ensure_provider_authenticated(&wait.selected, mut host) or {
		wait.error_message = err.msg()
		wait.done = true
		return .ready
	}
	mut has_models := false
	models := host.available_models()
	for model in models {
		if model.provider == wait.selected.provider {
			has_models = true
			break
		}
	}
	should_wait := wait.selected.provider == 'anthropic' || !has_models
	started := wait.started_at or { 0 }
	if !should_wait || host.now_ms() - started >= model_discovery_timeout_ms {
		name := selected_model_name(&wait.selected)
		wait.error_message = model_not_found_error(&name, mut host)
		wait.done = true
		return .ready
	}
	wait.timers << host.start_timer(model_discovery_poll_interval_ms)
	return .pending
}
