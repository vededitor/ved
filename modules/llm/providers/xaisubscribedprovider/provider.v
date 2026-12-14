// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/language_models/src/provider/x_ai_subscribed.rs.
module xaisubscribedprovider

import modules.llm.languagemodelcore as core
import sync.arc
import modules.llm.providers.xaisubscribed as xai

pub const subscription_description = "Sign in with your SuperGrok subscription to use Grok models in Zed's agent."

// Native ModelRateLimiters and Task::detach_and_log_err attachment. The state,
// model catalog, authentication work and completion work use the real sibling
// xaisubscribed translation, rather than duplicated provider state.
pub interface ProviderServices {
mut:
	new_limiters() arc.Arc[xai.Resource]
	limiter_for_model(limiters &arc.Arc[xai.Resource], model_id &string) arc.Arc[xai.Resource]
	detach_and_log_error(task xai.SignOutTask)
}

@[noinit]
pub struct XAiSubscribedProvider implements Owned, Drop {
mut:
	state xai.StateHandle
	request_limiters arc.Arc[xai.Resource]
}

pub fn new(http_client arc.Arc[xai.Resource], credentials_provider arc.Arc[xai.Resource], mut host xai.Host, mut services ProviderServices) XAiSubscribedProvider {
	state := xai.new_state(http_client, credentials_provider, mut host)
	return XAiSubscribedProvider{state: state, request_limiters: services.new_limiters()}
}

@[markused]
fn (mut provider XAiSubscribedProvider) drop() {
	provider.state.drop()
	provider.request_limiters.drop()
}

/// The current configuration of `model`, if this provider still offers it.
pub fn (provider &XAiSubscribedProvider) config(model &xai.LanguageModel) !xai.SuperGrokModel {
	return resolve_model(model)
}

pub fn resolve_model(model &xai.LanguageModel) !xai.SuperGrokModel {
	for config in xai.all_models() {
		if config.id() == model.id { return config }
	}
	return core.LanguageModelCompletionError{kind: .model_unavailable, provider: model.provider_name.clone(), model_name: model.id.clone()}
}

pub fn (provider &XAiSubscribedProvider) observable_entity() ?xai.StateHandle {
	return provider.state.clone()
}

pub fn (provider &XAiSubscribedProvider) id() string { return xai.provider_id }
pub fn (provider &XAiSubscribedProvider) name() string { return xai.provider_name }
pub fn (provider &XAiSubscribedProvider) icon() string { return 'AiXAi' }

pub fn (provider &XAiSubscribedProvider) default_model(models &xai.ModelServices) ?xai.LanguageModel {
	return xai.language_model(.grok47, models)
}

pub fn (provider &XAiSubscribedProvider) default_fast_model(models &xai.ModelServices) ?xai.LanguageModel {
	return xai.language_model(.grok_build01, models)
}

pub fn (provider &XAiSubscribedProvider) provided_models(models &xai.ModelServices) []xai.LanguageModel {
	if !provider.is_authenticated() { return []xai.LanguageModel{} }
	mut result := []xai.LanguageModel{}
	for model in xai.all_models() { result << xai.language_model(model, models) }
	return result
}

pub fn (provider &XAiSubscribedProvider) recommended_models(models &xai.ModelServices) []xai.LanguageModel {
	if model := provider.default_model(models) { return [model] }
	return []xai.LanguageModel{}
}

fn state_authenticated(state &xai.StateHandle) bool {
	mut guard := state.read()
	authenticated := guard.get().is_authenticated()
	guard.drop()
	return authenticated
}

pub fn (provider &XAiSubscribedProvider) is_authenticated() bool {
	return state_authenticated(&provider.state)
}

pub enum AuthenticationStatus {
	pending
	succeeded
	failed
}

pub struct AuthenticationPoll implements Owned {
pub:
	status AuthenticationStatus
	error_value core.AuthenticateError
}

// The future owns its shared loading receipt, but only a Weak state reference.
// A native executor can poll this owner in the same way as the source Task.
pub struct AuthenticationTask implements Owned, Drop {
mut:
	status AuthenticationStatus
	error_value core.AuthenticateError
	states []xai.StateWeak
	loads []xai.SharedTask
	released bool
}

pub fn ready_authentication() AuthenticationTask {
	return AuthenticationTask{status: .succeeded}
}

fn missing_credentials() AuthenticationTask {
	return AuthenticationTask{status: .failed, error_value: core.AuthenticateError{kind: .credentials_not_found}}
}

pub fn (provider &XAiSubscribedProvider) authenticate() AuthenticationTask {
	if provider.is_authenticated() { return ready_authentication() }
	mut guard := provider.state.read()
	loads := guard.get().load_task()
	guard.drop()
	if loads.len > 0 {
		return AuthenticationTask{loads: loads, states: [provider.state.downgrade()]}
	}
	return missing_credentials()
}

fn (mut task AuthenticationTask) release_captures() {
	for task.loads.len > 0 {
		mut load := task.loads.pop()
		load.drop()
	}
	for task.states.len > 0 {
		mut state := task.states.pop()
		state.drop()
	}
}

fn (mut task AuthenticationTask) finish(status AuthenticationStatus, problem core.AuthenticateError) {
	task.status = status
	task.error_value = problem
	task.release_captures()
}

pub fn (mut task AuthenticationTask) poll() AuthenticationPoll {
	if task.status == .pending {
		result := task.loads[0].poll()
		if result.state == .pending { return AuthenticationPoll{status: .pending} }
		if result.state == .failed {
			detail := if result.error_value.alternate.len > 0 { result.error_value.alternate.clone() } else { result.error_value.message.clone() }
			task.finish(.failed, core.AuthenticateError{kind: .other, detail: detail})
		} else {
			mut state := task.states[0].upgrade() or {
				task.finish(.failed, core.AuthenticateError{kind: .other, detail: 'entity has been released'.to_owned()})
				return AuthenticationPoll{status: task.status, error_value: task.error_value.clone()}
			}
			authenticated := state_authenticated(&state)
			state.drop()
			if authenticated {
				task.finish(.succeeded, core.AuthenticateError{})
			} else {
				task.finish(.failed, core.AuthenticateError{kind: .credentials_not_found})
			}
		}
	}
	return AuthenticationPoll{status: task.status, error_value: task.error_value.clone()}
}

@[markused]
pub fn (mut task AuthenticationTask) drop() {
	if task.released { return }
	task.released = true
	task.release_captures()
	unsafe {
		task.states.free()
		task.loads.free()
		task.error_value.detail.free()
	}
}

pub struct ProviderSettingsView implements Owned, Drop {
pub:
	title ?string
	description ?string
mut:
	state xai.StateHandle
}

pub fn (provider &XAiSubscribedProvider) settings_view() ?ProviderSettingsView {
	authenticated := provider.is_authenticated()
	return ProviderSettingsView{
		title: if authenticated { none } else { 'Configure SuperGrok'.to_owned() }
		description: if authenticated { none } else { subscription_description.to_owned() }
		state: provider.state.clone()
	}
}

pub fn (settings &ProviderSettingsView) create_view() ConfigurationView {
	return ConfigurationView{state: settings.state.clone(), compact: true}
}

@[markused]
fn (mut settings ProviderSettingsView) drop() {
	settings.state.drop()
	drop_owned(settings.title)
	drop_owned(settings.description)
}

pub fn (provider &XAiSubscribedProvider) authentication_error_message() string {
	return 'Your SuperGrok session is invalid or has expired. Sign in again via Settings > AI > LLM Providers to continue.'
}

pub fn (provider &XAiSubscribedProvider) missing_credentials_error_message() string {
	return 'You are not signed in to SuperGrok. Sign in via Settings > AI > LLM Providers to continue.'
}

pub struct CompletionTask implements Owned, Drop {
mut:
	futures []xai.CompletionFuture
	errors []core.LanguageModelCompletionError
	done bool
	released bool
}

pub fn (provider &XAiSubscribedProvider) stream_completion(model &xai.LanguageModel, request xai.LanguageModelRequest, mut host xai.Host, mut services ProviderServices) CompletionTask {
	config := provider.config(model) or {
		return CompletionTask{errors: [core.LanguageModelCompletionError{kind: .model_unavailable, provider: model.provider_name.clone(), model_name: model.id.clone()}]}
	}
	limiter := services.limiter_for_model(&provider.request_limiters, &model.id)
	return CompletionTask{futures: [xai.stream_completion(config, &provider.state, &limiter, request, mut host)]}
}

pub fn (mut task CompletionTask) poll(mut host xai.Host) xai.CompletionPoll {
	if task.done { return xai.CompletionPoll{} }
	if task.errors.len > 0 {
		task.done = true
		return xai.CompletionPoll{state: .failed, error_value: task.errors[0].clone()}
	}
	result := task.futures[0].poll(mut host)
	if result.state != .pending { task.done = true }
	return result
}

@[markused]
pub fn (mut task CompletionTask) drop() {
	if task.released { return }
	task.released = true
	for task.futures.len > 0 {
		mut future := task.futures.pop()
		future.drop()
	}
	unsafe {
		task.futures.free()
		task.errors.free()
	}
}
