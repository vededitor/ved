// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/language_model/src/registry.rs.
module languagemodelregistry

import sync.arc

pub const zed_cloud_provider_id = 'zed.dev'

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut lease NativeLease) drop() { lease.release(lease.id) }

// The native lease retains the complete external model capabilities. Registry
// logic reads only the two identifiers, as in the selected Rust source.
pub struct LanguageModel implements Owned, IClone {
pub:
	id          string
	provider_id string
	retained    []arc.Arc[NativeLease]
}

pub fn (model &LanguageModel) clone() LanguageModel {
	mut retained := []arc.Arc[NativeLease]{}
	for index in 0 .. model.retained.len { retained << model.retained[index].clone() }
	return LanguageModel{ id: model.id.clone(), provider_id: model.provider_id.clone(), retained: retained }
}

pub fn (model &LanguageModel) is_same_as(other &LanguageModel) bool {
	return model.id == other.id && model.provider_id == other.provider_id
}

pub fn (model &LanguageModel) is_provided_by_zed() bool {
	return model.provider_id == zed_cloud_provider_id
}

pub struct LanguageModelProvider implements Owned {
pub:
	id        string
	name      string
	native_id u64
	retained  []arc.Arc[NativeLease]
}

// Temporary native-owner collections need an owning scope, including when a
// search returns before consuming the remaining elements.
struct ProviderOwners implements Owned {
	values []arc.Arc[LanguageModelProvider]
}

struct ModelOwners implements Owned {
mut:
	values []LanguageModel
}

pub struct RegistryLifetime {}

pub struct ProviderObserver implements Owned {
pub:
	registry    arc.Weak[RegistryLifetime]
	provider_id string
}

pub enum AuthenticateErrorKind {
	none
	credentials_not_found
	connection_refused
	other
}

pub struct AuthenticationOutcome implements Owned {
pub:
	kind    AuthenticateErrorKind
	message string
}

pub interface Runtime {
	is_authenticated(provider &LanguageModelProvider) bool
	provided_models(provider &LanguageModelProvider) []LanguageModel
	provider_default_model(provider &LanguageModelProvider) ?LanguageModel
	recommended_models(provider &LanguageModelProvider) []LanguageModel
	provider_default_fast_model(provider &LanguageModelProvider) ?LanguageModel
	debug_simulate_no_provider() bool
mut:
	subscribe_provider(provider arc.Arc[LanguageModelProvider], observer ProviderObserver)
	authenticate(provider &LanguageModelProvider) AuthenticationOutcome
	refresh_models(provider &LanguageModelProvider)
	log_error(message &string)
}

pub type BuiltinProviderHidingFn = fn (&string) ?string

pub struct SelectedModel implements Owned {
pub:
	provider arc.Arc[string]
	model    arc.Arc[string]
}

pub fn selected_model(provider string, model string) SelectedModel {
	return SelectedModel{ provider: arc.new(provider), model: arc.new(model) }
}

pub fn selected_model_from_str(id &string) !SelectedModel {
	separator := id.index('/') or { return error('Invalid model identifier format: `${*id}`. Expected `provider_id/model_id`') }
	provider := (*id)[..separator]
	model := (*id)[separator + 1..]
	if provider.len == 0 || model.len == 0 {
		return error("Provider and model ids can't be empty: `${*id}`")
	}
	return selected_model(provider, model)
}

pub fn (selected &'a SelectedModel) provider_name['a]() &'a string {
	return selected.provider.get()
}

pub fn (selected &'a SelectedModel) model_name['a]() &'a string { return selected.model.get() }

pub enum ConfigurationErrorKind {
	no_provider
	model_not_found
	provider_not_authenticated
}

pub struct ConfigurationError implements Owned {
pub:
	kind      ConfigurationErrorKind
	providers []arc.Arc[LanguageModelProvider]
}

pub fn (failure &ConfigurationError) debug_string() string {
	return match failure.kind {
		.no_provider { 'NoProvider' }
		.model_not_found { 'ModelNotFound' }
		.provider_not_authenticated { 'ProviderNotAuthenticated(${failure.providers[0].get().id})' }
	}
}

pub fn (failure &ConfigurationError) str() string {
	return match failure.kind {
		.no_provider { 'Configure at least one LLM provider to start using the panel.' }
		.model_not_found {
			'LLM provider is not configured or does not support the configured model.'
		}
		.provider_not_authenticated {
			'${failure.providers[0].get().name} LLM provider is not configured.'
		}
	}
}

pub struct ModelUnavailableError {
pub:
	provider_id string
	model_id    string
}

pub fn (failure ModelUnavailableError) msg() string {
	return 'Model ${failure.model_id} from provider ${failure.provider_id} is unavailable'
}

pub fn (_ ModelUnavailableError) code() int { return 1 }

pub enum EventKind {
	default_model_changed
	inline_assistant_model_changed
	commit_message_model_changed
	compaction_model_changed
	thread_summary_model_changed
	provider_state_changed
	added_provider
	removed_provider
	providers_changed
}

pub struct Event implements Owned {
pub:
	kind        EventKind
	provider_id string
}

pub struct AuthenticationState implements Owned {
pub:
	ready arc.Atomic[bool]
}

pub struct AuthenticationRequest implements Owned {
pub:
	provider arc.Arc[LanguageModelProvider]
	registry arc.Weak[RegistryLifetime]
	task     arc.Weak[AuthenticationState]
}

pub struct RefreshRequest implements Owned {
pub:
	provider arc.Arc[LanguageModelProvider]
	registry arc.Weak[RegistryLifetime]
}

pub struct LanguageModelRegistry implements Owned {
mut:
	lifetime                arc.Arc[RegistryLifetime]
	should_use_fallback     bool
	default_value           []LanguageModel
	fallback_value          []LanguageModel
	inline_value            []LanguageModel
	commit_value            []LanguageModel
	summary_value           []LanguageModel
	compaction_value        []LanguageModel
	provider_map            map[string]arc.Arc[LanguageModelProvider]
	authentication_tasks    map[string]arc.Arc[AuthenticationState]
	inline_alternatives     []LanguageModel
	installed_extension_ids map[string]bool
	hiding_functions        []BuiltinProviderHidingFn
	authentication_requests []AuthenticationRequest
	refresh_requests        []RefreshRequest
pub mut:
	events        []Event
	notifications int
}

pub fn new_registry() LanguageModelRegistry {
	return LanguageModelRegistry{ lifetime: arc.new(RegistryLifetime{}) }
}

pub struct App implements Owned {
pub mut:
	registry LanguageModelRegistry
}

pub fn init_registry() App { return App{ registry: new_registry() } }

pub fn global(app &App) arc.Arc[RegistryLifetime] { return app.registry.lifetime.clone() }

pub fn read_global['a](app &'a App) &'a LanguageModelRegistry { return &app.registry }

fn optional_model(values &[]LanguageModel) ?LanguageModel {
	if values.len == 0 { return none }
	return (*values)[0].clone()
}

fn optional_array(value ?LanguageModel) []LanguageModel {
	if model := value { return [model] }
	return []LanguageModel{}
}

fn same_models(left &[]LanguageModel, right &[]LanguageModel) bool {
	if left.len != right.len { return false }
	return left.len == 0 || (*left)[0].is_same_as(&(*right)[0])
}
