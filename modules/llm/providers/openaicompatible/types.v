// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompatible

import modules.llm.providers.openaicompletion as completion
import sync.arc

pub const api_key_placeholder = '000000000000000000000000000000000000000000000000000'
pub struct Header implements IClone { pub: name string value string }
pub struct ModelCapabilities implements Copy {
pub:
	tools bool = true
	images bool
	parallel_tool_calls bool
	prompt_cache_key bool
	chat_completions bool = true
	interleaved_reasoning bool
	max_tokens_parameter bool
}
pub struct AvailableModel implements IClone {
pub:
	name string
	display_name ?string
	max_tokens u64
	max_output_tokens ?u64
	max_completion_tokens ?u64
	reasoning_effort ?completion.ReasoningEffort
	capabilities ModelCapabilities
}
pub struct Settings implements IClone {
pub:
	api_url_value string
	available_models []AvailableModel
	custom_headers []Header
}
pub fn (settings &'a Settings) api_url['a]() &'a string { return &settings.api_url_value }

pub struct EffortLevel implements IClone {
pub:
	name string
	value string
	is_default bool
	supports_disabling_thinking ?bool
}
pub enum PromptCompactionStrategy { rebuild_prompt }
pub struct LanguageModel implements IClone {
pub:
	id string
	name string
	provider_id arc.Arc[string]
	provider_name arc.Arc[string]
	telemetry_id string
	max_token_count u64
	max_output_tokens ?u64
	supports_tools bool
	supports_images bool
	tool_choice_auto bool
	tool_choice_any bool
	tool_choice_none bool = true
	prompt_compaction_strategy PromptCompactionStrategy
	supports_streaming_tools bool = true
	supports_thinking bool
	supports_disabling_thinking bool
	supported_effort_levels []EffortLevel
	supports_split_token_display bool = true
	supports_fast_mode bool
}

// Native other-module owners. The release callback represents the corresponding
// native/runtime destructor and is called when the final Arc is released.
@[noinit]
pub struct Resource implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut resource Resource) drop() { resource.release(resource.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{ id: id, release: release }) }

// The missing ApiCompatibleProviderState retains the provider identifier and
// credentials. Its native adapter owns observation/authentication behavior.
pub struct StateHandle implements Owned, IClone, Drop {
pub:
	native arc.Arc[Resource]
	provider_id arc.Arc[string]
	credentials arc.Arc[Resource]
}
pub struct StateSnapshot {
pub:
	settings Settings
	// ApiKeyState.key(snapshot.settings.api_url), computed by the state adapter
	// in the same read as the settings snapshot.
	api_key ?string
	authenticated bool
}
// An immutable shared snapshot keeps the returned catalog borrow alive while
// the application is free to publish a newer settings snapshot.
pub struct ModelCatalog { owner arc.Arc[StateSnapshot] }
pub fn (catalog &'a ModelCatalog) models['a]() &'a []AvailableModel { return &catalog.owner.get().settings.available_models }

pub struct ApiTask implements Drop { pub: owner arc.Arc[Resource] }
pub fn (mut task ApiTask) drop() { task.owner.drop() }
pub struct SettingsPage implements Drop {
	state StateHandle
pub:
	provider_label string
	key_placeholder string
mut:
	released bool
}
pub fn (page &SettingsPage) open(mut host Host) arc.Arc[Resource] {
	return host.configuration_view(page.state.clone(), &page.provider_label, &page.key_placeholder)
}
pub enum CompletionErrorKind { model_unavailable no_api_key other }
pub struct CompletionError implements IClone {
pub:
	kind CompletionErrorKind
	provider string
	model string
	message string
}
pub fn (failure &CompletionError) msg() string {
	return match failure.kind {
		.model_unavailable { 'Model ${failure.model} is unavailable from ${failure.provider}' }
		.no_api_key { 'No API key for ${failure.provider}' }
		.other { failure.message.clone() }
	}
}
pub fn (failure &CompletionError) code() int { return int(failure.kind) }

pub enum WireKind { chat responses }
pub type WireRequest = completion.ChatRequest | completion.ResponseRequest
pub enum PollState { pending ready }
pub struct PermitPoll { pub: state PollState pub mut: owners []arc.Arc[Resource] }
pub struct OperationPoll { pub: state PollState pub mut: streams []arc.Arc[Resource] }

// Explicit adapters for GPUI state/tasks, ModelRateLimiters, HTTP operations,
// external event mappers, and the background executor. No source-local routing
// or reasoning algorithm is delegated to this interface.
pub interface Host {
mut:
	new_api_state(id arc.Arc[string], credentials arc.Arc[Resource]) StateHandle
	state_snapshot(state &StateHandle) arc.Arc[StateSnapshot]
	authenticate(state &StateHandle) ApiTask
	set_api_key(state &StateHandle, key ?string) ApiTask
	configuration_view(state StateHandle, label &string, placeholder &string) arc.Arc[Resource]
	new_limiter_registry() arc.Arc[Resource]
	limiter_for_model(registry &Resource, model_id &string) arc.Arc[Resource]
	acquire_stream_permit(limiter &Resource) !PermitPoll
	start_chat(http &Resource, provider &string, api_url &string, api_key &string, request completion.ChatRequest, headers &[]Header) !arc.Arc[Resource]
	start_response(http &Resource, provider &string, api_url &string, api_key &string, request completion.ResponseRequest, headers &[]Header) !arc.Arc[Resource]
	poll_operation(operation &Resource) !OperationPoll
	map_chat_stream(source arc.Arc[Resource]) arc.Arc[Resource]
	map_response_stream(source arc.Arc[Resource], compaction_owner arc.Arc[string]) arc.Arc[Resource]
	background_executor() arc.Arc[Resource]
	stream_in_background(source arc.Arc[Resource], executor arc.Arc[Resource]) arc.Arc[Resource]
}

pub fn (state &StateHandle) clone() StateHandle { return StateHandle{ native: state.native.clone(), provider_id: state.provider_id.clone(), credentials: state.credentials.clone() } }
pub fn (mut state StateHandle) drop() { state.native.drop(); state.provider_id.drop(); state.credentials.drop() }
pub fn (mut page SettingsPage) drop() { if page.released { return }; page.released = true; page.state.drop(); unsafe { page.provider_label.free(); page.key_placeholder.free() } }
