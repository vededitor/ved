// SPDX-License-Identifier: GPL-3.0-or-later
module googleprovider

import modules.llm.providers.googleaiclient as google
import modules.llm.providers.googlecompletion as completion
import sync.arc

pub const provider_id = 'google'
pub const provider_name = 'Google AI'
pub const gemini_api_key_var_name = 'GEMINI_API_KEY'
pub const google_ai_api_key_var_name = 'GOOGLE_AI_API_KEY'
// Try GEMINI_API_KEY first as primary, fallback to GOOGLE_AI_API_KEY.
pub const api_key_env_vars = [gemini_api_key_var_name, google_ai_api_key_var_name]!

pub struct AvailableModel implements IClone {
pub:
	name         string
	display_name ?string
	max_tokens   u64
	mode         ?google.GoogleModelMode
}

pub struct GoogleSettings implements IClone {
pub:
	api_url          string
	available_models []AvailableModel
	custom_headers   map[string]string
}

pub struct EffortLevel implements IClone {
pub:
	name                        string
	value                       string
	is_default                  bool
	supports_disabling_thinking ?bool
}

pub struct LanguageModel implements IClone {
pub:
	id                          string
	name                        string
	provider_id                 string = provider_id
	provider_name               string = provider_name
	telemetry_id                string
	max_token_count             u64
	max_output_tokens           ?u64
	supports_tools              bool = true
	supports_images             bool = true
	supports_thinking           bool
	supports_disabling_thinking bool
	supported_effort_levels     []EffortLevel
	tool_choice_auto            bool = true
	tool_choice_any             bool = true
	tool_choice_none            bool = true
}

pub struct ApiKeyConfiguration {
pub:
	has_key         bool
	is_from_env_var bool
	env_var_name    string
	key_url         string = 'https://aistudio.google.com/app/apikey'
}

@[noinit]
pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut resource Resource) drop() { resource.release(resource.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, release: release })
}

pub struct KeySnapshot {
pub:
	has_key         bool
	is_from_env_var bool
	env_var_name    string
	key             ?string
}

pub enum PollState {
	pending
	ready
}

pub struct KeyPoll {
pub:
	state PollState
}

pub struct ModelsPoll {
pub:
	state PollState
pub mut:
	models []google.Model
}

pub struct PermitPoll {
pub:
	state PollState
pub mut:
	owners []arc.Arc[Resource]
}

pub struct StreamPoll {
pub:
	state PollState
pub mut:
	streams []arc.Arc[Resource]
}

// Missing GPUI, credential, ApiKeyState, scheduler, HTTP and mapper contracts.
// The module implements the callback/task algorithms; these methods provide
// only the imported operations that those algorithms invoke.
pub interface Host {
mut:
	settings() GoogleSettings
	new_state_id() u64
	new_key_state(api_url &string, env_vars &[]string) arc.Arc[Resource]
	key_snapshot(key_state &Resource, api_url &string) KeySnapshot
	key_info(key_state &Resource) KeySnapshot
	store_key(key_state arc.Arc[Resource], credentials arc.Arc[Resource], api_url string, key ?string) arc.Arc[Resource]
	load_key(key_state arc.Arc[Resource], credentials arc.Arc[Resource], api_url string) arc.Arc[Resource]
	handle_url_change(key_state arc.Arc[Resource], credentials arc.Arc[Resource], api_url string)
	poll_key(operation &Resource) !KeyPoll
	start_list_models(http &Resource, api_url &string, api_key &string, headers &map[string]string) !arc.Arc[Resource]
	poll_list_models(operation &Resource) !ModelsPoll
	schedule_fetch(task FetchTask) arc.Arc[Resource]
	detach_key(task KeyTask)
	observe_settings(observer SettingsObserver)
	notify(state_id u64)
	log_error(message &string)
	new_limiter_registry() arc.Arc[Resource]
	limiter_for_model(registry &Resource, model_id &string) arc.Arc[Resource]
	acquire_stream_permit(limiter &Resource) !PermitPoll
	start_google_stream(http arc.Arc[Resource], api_url &string, api_key &string, request completion.GenerateContentRequest, headers &map[string]string) !arc.Arc[Resource]
	poll_google_stream(operation &Resource) !StreamPoll
	map_google_stream(stream arc.Arc[Resource]) arc.Arc[Resource]
}

pub enum CompletionErrorKind {
	model_unavailable
	no_api_key
	other
}

pub struct CompletionError implements IClone {
pub:
	kind    CompletionErrorKind
	model   string
	message string
}

pub fn (failure &CompletionError) msg() string {
	return match failure.kind {
		.model_unavailable { 'Model ${failure.model} is unavailable from Google AI' }
		.no_api_key { 'No API key for Google AI' }
		.other { failure.message.clone() }
	}
}

pub fn (failure &CompletionError) code() int { return int(failure.kind) }
