// SPDX-License-Identifier: GPL-3.0-or-later
module opencodeprovider

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc

pub const provider_id = 'opencode'
pub const provider_name = 'OpenCode'
pub const api_key_env_var_name = 'OPENCODE_API_KEY'
pub const opencode_api_url = 'https://opencode.ai/zen'
pub const session_header_name = 'x-opencode-session'
pub const reserved_header_names = [session_header_name]
pub const model_catalog_refresh_interval_seconds = u64(3600)
pub const rich_model_catalog_url = 'https://models.opencode.ai/api.json'

pub struct Text implements IClone {
pub:
	present bool
	value string
}
pub fn some_text(value string) Text { return Text{ present: true, value: value } }

pub enum Subscription { zen go }
pub fn (subscription Subscription) display_name() string { return if subscription == .zen { 'Zen' } else { 'Go' } }
pub fn (subscription Subscription) id_prefix() string { return if subscription == .zen { 'zen' } else { 'go' } }
pub fn (subscription Subscription) api_path_suffix() string { return if subscription == .zen { '' } else { '/go' } }

pub enum ApiProtocol { anthropic open_ai_responses open_ai_chat google }

pub struct AvailableModel implements IClone {
pub:
	name string
	display_name Text
	max_tokens u64
	max_output_tokens ?u64
	protocol ?ApiProtocol
	subscription ?Subscription
	reasoning_effort_levels ?[]wire.ReasoningEffort
	custom_model_api_url Text
	interleaved_reasoning bool
}

pub struct OpenCodeSettings implements IClone {
pub:
	api_url string
	available_models []AvailableModel
	custom_headers []wire.Header
	show_zen_models bool
	show_go_models bool
}

// A projection of the pinned opencode::Model. Its constructor is a field-only
// native value and its supports_tools() result is always true in that revision.
pub struct Model implements IClone {
pub:
	name string
	display_name Text
	max_tokens u64
	max_output_tokens ?u64
	protocol ApiProtocol
	reasoning_effort_levels ?[]wire.ReasoningEffort
	custom_model_api_url Text
	interleaved_reasoning bool
}

pub struct DiscoveredModel implements IClone {
pub:
	model Model
	supports_images bool
	supports_thinking bool
}

pub struct ModelConfig implements IClone {
pub:
	id string
	model DiscoveredModel
	subscription Subscription
}

pub struct LanguageModel implements IClone {
pub mut:
	id string
	name string
	provider_id string
	provider_name string
	telemetry_id string
	max_token_count u64
	max_output_tokens ?u64
	supports_tools bool
	supports_images bool
	supports_thinking bool
	supports_disabling_thinking bool
	supported_effort_levels []core.LanguageModelEffortLevel
	tool_choice_auto bool
	tool_choice_any bool
	tool_choice_none bool
	// Preserves every unmodified field supplied by imported LanguageModel::new.
	native_defaults wire.JsonValue
}

pub struct ModelInit {
pub:
	id string
	name string
	provider_id string
	provider_name string
	telemetry_id string
	max_tokens u64
}

pub struct Failure implements IClone {
pub:
	message string
	chain string
	// The native AuthenticateError or anyhow payload is retained without narrowing.
	native wire.JsonValue
}
pub fn (failure &Failure) msg() string { return failure.message.clone() }
pub fn (_ &Failure) code() int { return 0 }
pub fn (failure &Failure) full() string { return if failure.chain.len > 0 { failure.chain.clone() } else { failure.message.clone() } }

pub enum PollState { pending ready failed }
pub struct Unit implements Copy {}
pub struct Poll[T] {
pub:
	state PollState
	error_value Failure
pub mut:
	values []T
}
pub fn ready[T](value T) Poll[T] { return Poll[T]{ state: .ready, values: [value] } }
pub fn failed[T](message string) Poll[T] { return Poll[T]{ state: .failed, error_value: Failure{ message: message } } }

pub struct CachedCatalog {
pub:
	present bool
	catalog string
	fresh bool
}

pub struct CatalogOutcome {
pub:
	ok bool
	catalog string
	error_value Failure
}

pub struct DiscoveryResult implements IClone {
pub:
	subscription Subscription
	ok bool
	models []DiscoveredModel
	error_value Failure
}

pub struct DiscoveryResults implements Owned, IClone {
pub:
	entries []DiscoveryResult
}

pub struct SubscriptionModels {
pub mut:
	subscription Subscription
	present bool
	models []DiscoveredModel
	errors []core.SharedString
}

pub struct KeySnapshot implements Copy {
pub:
	has_key bool
	from_env bool
}

pub struct KeyValues {
pub mut:
	keys []core.SharedString
}

pub struct LanguageModelRequest implements Owned {
pub:
	thread_id Text
	native wire.JsonValue
}

pub struct CompletionConfig {
pub:
	model DiscoveredModel
	api_url string
	api_key core.SharedString
	provider_id string = provider_id
	provider_name string = provider_name
	custom_headers []wire.Header
}

// An exclusive native request retains its original HTTP version, extensions,
// and arbitrary AsyncBody. Header injection never replaces this carrier.
@[noinit]
pub struct NativeRequest implements Drop {
pub:
	id u64
	release fn (u64) @[required]
mut:
	released bool
}
pub fn native_request(id u64, release fn (u64)) NativeRequest { return NativeRequest{ id: id, release: release } }
@[markused]
fn (mut request NativeRequest) drop() {
	if request.released { return }
	request.released = true
	request.release(request.id)
}

pub struct HttpRequest implements Owned {
pub mut:
	method string
	uri string
	headers []wire.Header
	body []u8
	// Zero for a synthesized byte-body request, one for an existing native request.
	native_requests []NativeRequest
}

pub struct Granted {
pub mut:
	owners []arc.Arc[Resource]
}

pub struct StreamStartPoll {
pub:
	state PollState
	error_value core.LanguageModelCompletionError
pub mut:
	streams []arc.Arc[Resource]
}

pub enum EventState { pending item ended failed }
pub struct EventPoll {
pub:
	state EventState
	event core.LanguageModelCompletionEvent
	error_value core.LanguageModelCompletionError
}

// Imported services are typed and required. Local workers own all catalog,
// subscription, settings-observer, header, completion and configuration logic.
pub interface Host {
mut:
	settings() OpenCodeSettings
	global_fs() arc.Arc[Resource]
	temp_dir() string
	join_path(base &string, component &string) string
	background_executor() arc.Arc[Resource]
	new_entity_id() u64
	new_api_key_state(api_url &string, env_name &string) arc.Arc[Resource]
	key_snapshot(key_state &arc.Arc[Resource]) KeySnapshot
	key_for_url(key_state &arc.Arc[Resource], api_url &string) KeyValues
	store_api_key(key_state &arc.Arc[Resource], credentials arc.Arc[Resource], api_url string, key Text) arc.Arc[Resource]
	load_api_key_if_needed(key_state &arc.Arc[Resource], credentials arc.Arc[Resource], api_url string) arc.Arc[Resource]
	poll_unit(operation &arc.Arc[Resource]) Poll[Unit]
	observe_settings(state WeakCell[State])
	observe_state(state WeakCell[State], view WeakCell[ConfigurationView])
	notify(entity_id u64)
	spawn(work Work) arc.Arc[Resource]
	spawn_in_window(work Work) arc.Arc[Resource]
	detach_native(task arc.Arc[Resource])
	detach(task Task, log_errors bool)
	register_task_wake(task &arc.Arc[Resource])
	load_cached(fs arc.Arc[Resource], path string, executor arc.Arc[Resource]) arc.Arc[Resource]
	poll_cached(operation &arc.Arc[Resource]) Poll[CachedCatalog]
	fetch_catalog(client &arc.Arc[Resource], executor &arc.Arc[Resource], url &string) arc.Arc[Resource]
	poll_catalog(operation &arc.Arc[Resource]) Poll[string]
	parse_model_catalog(catalog &string, subscription Subscription, available_models ?[]string) ![]DiscoveredModel
	decode_catalog_object(catalog &string) !map[string]wire.JsonValue
	encode_catalog_object(catalog &map[string]wire.JsonValue) !string
	store_cached(fs &arc.Arc[Resource], path string, catalog string) arc.Arc[Resource]
	timer(executor &arc.Arc[Resource], seconds u64) arc.Arc[Resource]
	log_warning(message string)
	log_error(message string)
	new_rate_limiters() arc.Arc[Resource]
	limiter_for_model(limiters &arc.Arc[Resource], model_id &string) arc.Arc[Resource]
	acquire_limiter(limiter &arc.Arc[Resource]) arc.Arc[Resource]
	poll_permit(operation &arc.Arc[Resource]) Poll[Granted]
	new_language_model(init ModelInit) LanguageModel
	random_u64() u64
	user_agent(client &arc.Arc[Resource]) Text
	proxy(client &arc.Arc[Resource]) Text
	send_http(client &arc.Arc[Resource], request HttpRequest) arc.Arc[Resource]
	start_completion(client arc.Arc[InjectHeaderClient], config CompletionConfig, request LanguageModelRequest) arc.Arc[Resource]
	poll_completion(operation &arc.Arc[Resource]) StreamStartPoll
	stream_in_background(stream CompletionStream, executor arc.Arc[Resource]) arc.Arc[Resource]
	poll_stream(stream &arc.Arc[Resource]) EventPoll
	new_input_field(placeholder &string, label &string) arc.Arc[Resource]
	input_text(input &arc.Arc[Resource]) string
	set_input_text(input &arc.Arc[Resource], text string)
	update_subscription_setting(fs arc.Arc[Resource], patch SettingsPatch)
	entity_dropped_error() Failure
}
