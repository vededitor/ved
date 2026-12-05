// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicprovider

import sync.arc

pub struct StateIdentity implements Copy {
pub:
	id u64
}

// The native ApiKeyState implementation owns its storage and applies its own
// credential/URL semantics. Async native callbacks use the supplied weak target;
// they never retain the temporary borrow of this interface or a V state guard.
pub interface ApiKeyStore {
	has_key() bool
	key(&string) ?string
	is_from_env_var() bool
	env_var_name() string
mut:
	store(string, ?string, arc.Arc[Resource], arc.Weak[StateIdentity]) Job[Unit]
	load_if_needed(string, arc.Arc[Resource], arc.Weak[StateIdentity]) Job[Unit]
	handle_url_change(string, arc.Arc[Resource], arc.Weak[StateIdentity])
	drop()
}

// Sibling Anthropic model capabilities and language_model defaults. These
// methods have no approximate model-name heuristics or success fallbacks.
pub interface ModelServices {
	supports_fast_mode(&string) bool
	binds_thinking_blocks_to_prefix(&string) bool
	supports_forced_tool_use(&string) bool
	supports_per_message_effort(&string) bool
	request_id(&Model, bool) string
	beta_headers(&Model) []string
	new_language_model(string, string, string, string, string, u64) LanguageModel
}

pub enum LimitMode {
	stream
	run
}

pub interface Runtime {
	settings() AnthropicSettings
	supports_fast_mode(&string) bool
	binds_thinking_blocks_to_prefix(&string) bool
	supports_forced_tool_use(&string) bool
	supports_per_message_effort(&string) bool
	request_id(&Model, bool) string
	beta_headers(&Model) []string
	new_language_model(string, string, string, string, string, u64) LanguageModel
	unavailable_error(&LanguageModel) Failure
	state_unavailable_error() Failure
mut:
	new_state_id() u64
	new_api_key_state(string, string) ApiKeyStore
	new_rate_limiters() arc.Arc[Resource]
	observe_settings(SettingsObserver)
	detach_auth(AuthTask)
	schedule_fetch(StateWeak)
	notify(u64)
	log_error(&Failure)
	list_models(arc.Arc[Resource], string, string, CustomHeaders) Job[ModelList]
	model_limiter(&arc.Arc[Resource], &string) arc.Arc[Resource]
	acquire(arc.Arc[Resource], LimitMode) Job[PermitGranted]
	convert_request(LanguageModelRequest, RequestConversion) !AnthropicRequest
	into_count_tokens_request(AnthropicRequest) AnthropicRequest
	into_compact_request(AnthropicRequest) AnthropicRequest
	stream_completion(arc.Arc[Resource], string, string, AnthropicRequest, []string, CustomHeaders) Job[StreamOpened]
	count_input_tokens(arc.Arc[Resource], string, string, AnthropicRequest, []string, CustomHeaders) Job[CountedTokens]
	background_executor() arc.Arc[Resource]
	map_events(StreamOwner, string, string) StreamOwner
	stream_in_background(StreamOwner, arc.Arc[Resource]) StreamOwner
	collect_compaction_result(StreamOwner, string) Job[CompactionResult]
}

struct RuntimeModels {
	runtime &Runtime
}

fn (models &RuntimeModels) supports_fast_mode(id &string) bool {
	return models.runtime.supports_fast_mode(id)
}

fn (models &RuntimeModels) binds_thinking_blocks_to_prefix(id &string) bool {
	return models.runtime.binds_thinking_blocks_to_prefix(id)
}

fn (models &RuntimeModels) supports_forced_tool_use(id &string) bool {
	return models.runtime.supports_forced_tool_use(id)
}

fn (models &RuntimeModels) supports_per_message_effort(id &string) bool {
	return models.runtime.supports_per_message_effort(id)
}

fn (models &RuntimeModels) request_id(model &Model, tools bool) string {
	return models.runtime.request_id(model, tools)
}

fn (models &RuntimeModels) beta_headers(model &Model) []string {
	return models.runtime.beta_headers(model)
}

fn (models &RuntimeModels) new_language_model(id string, name string, provider_id string, provider_name string, telemetry string, max_input u64) LanguageModel {
	return models.runtime.new_language_model(id, name, provider_id, provider_name, telemetry, max_input)
}
