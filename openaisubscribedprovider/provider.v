// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/language_models/src/provider/openai_subscribed.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module openaisubscribedprovider

import sync.arc

pub const subscription_description = "Sign in with your ChatGPT Plus or Pro subscription to use OpenAI models in Zed's agent."
pub const provider_id = 'openai-subscribed'
pub const provider_name = 'ChatGPT Subscription'

pub struct Model implements IClone { pub: id string name string }
pub struct Request { pub: text string }
pub struct Completion { pub: events []string }
pub struct Compaction { pub: text string }
pub struct StateData implements IClone {
pub mut:
	models []Model
	default_id ?string
	fast_id ?string
	authenticated bool
	email ?string
	model_catalog_error ?string
	last_auth_error ?string
	is_signing_in bool
	is_sign_in_cancellable bool
	load_pending bool
}

pub enum ActionKind { sign_in sign_out cancel_sign_in }

// The sibling authentication/catalog/streaming crate and GPUI executor are
// explicit typed adapters. They execute only when an owned task is run.
pub interface Runtime {
	initial_state() StateData
	load_initial() !StateData
	action(kind ActionKind) !StateData
	stream_completion(model &Model, request Request, limiter_id &string) !Completion
	compact(model &Model, request Request, limiter_id &string) !Compaction
}
pub struct UnavailableRuntime {}
pub fn (host &UnavailableRuntime) initial_state() StateData { return StateData{} }
pub fn (host &UnavailableRuntime) load_initial() !StateData { return error('OpenAI subscription state adapter unavailable') }
pub fn (host &UnavailableRuntime) action(kind ActionKind) !StateData { return error('OpenAI subscription authentication adapter unavailable') }
pub fn (host &UnavailableRuntime) stream_completion(model &Model, request Request, limiter_id &string) !Completion { return error('OpenAI subscription streaming adapter unavailable') }
pub fn (host &UnavailableRuntime) compact(model &Model, request Request, limiter_id &string) !Compaction { return error('OpenAI subscription compaction adapter unavailable') }

pub struct RuntimeStorage { host Runtime }
struct SharedLoad {
mut:
	complete bool
	failure string
}
pub struct LoadCell {
	runtime arc.Arc[RuntimeStorage]
mut:
	load shared SharedLoad
}
pub struct StateCell {
	runtime arc.Arc[RuntimeStorage]
	load arc.Arc[LoadCell]
mut:
	data shared StateData
}
pub struct StateHandle implements IClone { pub: owner arc.Arc[StateCell] }
pub fn (state &StateHandle) snapshot() StateData {
	cell := state.owner.get()
	rlock cell.data { return cell.data.clone() }
}
fn (state &StateHandle) update(data StateData) {
	cell := state.owner.get()
	lock cell.data { cell.data = data }
}
pub struct Provider { state StateHandle }
pub fn new_provider(runtime Runtime) Provider {
	runtime_owner := arc.new(RuntimeStorage{host: runtime})
	initial := runtime_owner.get().host.initial_state()
	loader := arc.new(LoadCell{runtime: runtime_owner.clone()})
	return Provider{state: StateHandle{owner: arc.new(StateCell{runtime: runtime_owner, load: loader, data: initial})}}
}
pub fn (provider &Provider) config(model &Model) !Model {
	snapshot := provider.state.snapshot()
	for config in snapshot.models { if config.id == model.id { return config.clone() } }
	return error('model ${model.id} is unavailable')
}
pub fn (provider &Provider) observable_entity() ?StateHandle { return provider.state.clone() }
pub fn (provider &Provider) id() string { return provider_id }
pub fn (provider &Provider) name() string { return provider_name }
pub fn (provider &Provider) icon() string { return 'AiOpenAiGptSub' }
fn selected_model(state &StateData, id ?string) ?Model {
	if value := id { for model in state.models { if model.id == value { return model.clone() } } }
	return none
}
pub fn (provider &Provider) default_model() ?Model {
	snapshot := provider.state.snapshot()
	return selected_model(&snapshot, snapshot.default_id)
}
pub fn (provider &Provider) default_fast_model() ?Model {
	snapshot := provider.state.snapshot()
	return selected_model(&snapshot, snapshot.fast_id)
}
pub fn (provider &Provider) provided_models() []Model { return provider.state.snapshot().models }
pub fn (provider &Provider) recommended_models() []Model {
	if model := provider.default_model() { return [model] }
	return []Model{}
}
pub fn (provider &Provider) is_authenticated() bool { return provider.state.snapshot().authenticated }

pub struct AuthenticationTask {
	ready bool
	missing bool
	state arc.Weak[StateCell]
	load arc.Arc[LoadCell]
}
pub fn (provider &Provider) authenticate() AuthenticationTask {
	snapshot := provider.state.snapshot()
	return AuthenticationTask{ready: snapshot.authenticated, missing: !snapshot.load_pending,
		state: provider.state.owner.downgrade(), load: provider.state.owner.get().load.clone()}
}
pub fn (task AuthenticationTask) run() ! {
	if task.ready { return }
	if task.missing { return error('CredentialsNotFound') }
	loader := task.load.get()
	lock loader.load {
		if !loader.load.complete {
			if value := loader.runtime.get().host.load_initial() {
				strong := task.state.upgrade() or {
					loader.load.failure = 'provider state was released'
					loader.load.complete = true
					return error(loader.load.failure.clone())
				}
				state := StateHandle{owner: strong}
				state.update(value)
			} else { loader.load.failure = err.msg() }
			loader.load.complete = true
		}
		if loader.load.failure.len > 0 { return error(loader.load.failure.clone()) }
	}
	strong := task.state.upgrade() or { return error('provider state was released') }
	state := StateHandle{owner: strong}
	if !state.snapshot().authenticated { return error('CredentialsNotFound') }
}

pub struct SettingsView {
pub:
	title ?string
	description ?string
	view ConfigurationView
}
pub struct ConfigurationView { state StateHandle compact bool }
pub struct ViewAction { state StateHandle kind ActionKind }
pub fn (action ViewAction) run() ! {
	updated := action.state.owner.get().runtime.get().host.action(action.kind)!
	action.state.update(updated)
}
pub struct RenderedSettings {
pub:
	description ?string
	label string
	button_label string
	button_id string
	loading bool
	disabled bool
	full_width bool
	show_cancel bool
	error_text ?string
	action ViewAction
	cancel ViewAction
}
pub fn (provider &Provider) settings_view() ?SettingsView {
	authenticated := provider.is_authenticated()
	return SettingsView{title: if authenticated { ?string(none) } else { ?string('Configure ChatGPT') },
		description: if authenticated { ?string(none) } else { ?string(subscription_description) },
		view: ConfigurationView{state: provider.state.clone(), compact: true}}
}
pub fn (provider &Provider) authentication_error_message() string {
	return 'Your ChatGPT subscription session is invalid or has expired. Sign in again via Settings > AI > LLM Providers to continue.'
}
pub fn (provider &Provider) missing_credentials_error_message() string {
	return 'You are not signed in to your ChatGPT account. Sign in via Settings > AI > LLM Providers to continue.'
}
pub struct FastModeConfirmation { pub: title string message string }
pub fn (provider &Provider) fast_mode_confirmation() ?FastModeConfirmation {
	return FastModeConfirmation{title: 'Enable Fast Mode for OpenAI?', message: "Fast mode sends requests using OpenAI's Priority processing tier, which targets significantly lower latency than the standard tier and is billed at a premium per-token rate."}
}
pub struct CompletionTask {
	state StateHandle
	model ?Model
	request Request
	failure string
}
pub fn (provider &Provider) stream_completion(model &Model, request Request) CompletionTask {
	config := provider.config(model) or { return CompletionTask{state: provider.state.clone(), request: request, failure: err.msg()} }
	return CompletionTask{state: provider.state.clone(), model: config, request: request}
}
pub fn (task CompletionTask) run() !Completion {
	if task.failure.len > 0 { return error(task.failure) }
	model := task.model or { return error('missing model') }
	return task.state.owner.get().runtime.get().host.stream_completion(&model, task.request, &model.id)
}
pub struct CompactionTask { state StateHandle model ?Model request Request failure string }
pub fn (provider &Provider) compact(model &Model, request Request) CompactionTask {
	config := provider.config(model) or { return CompactionTask{state: provider.state.clone(), request: request, failure: err.msg()} }
	return CompactionTask{state: provider.state.clone(), model: config, request: request}
}
pub fn (task CompactionTask) run() !Compaction {
	if task.failure.len > 0 { return error(task.failure) }
	model := task.model or { return error('missing model') }
	return task.state.owner.get().runtime.get().host.compact(&model, task.request, &model.id)
}
pub fn (view &ConfigurationView) render() RenderedSettings {
	state := view.state.snapshot()
	cancel := ViewAction{state: view.state.clone(), kind: .cancel_sign_in}
	if state.authenticated {
		label := if email := state.email { 'Signed in as ${email}' } else { 'Signed in' }
		return RenderedSettings{label: label, button_label: 'Sign Out', button_id: 'openai-subscribed-sign-out', error_text: state.model_catalog_error,
			action: ViewAction{state: view.state.clone(), kind: .sign_out}, cancel: cancel}
	}
	return RenderedSettings{description: if view.compact { ?string(none) } else { ?string(subscription_description) },
		button_label: if state.is_signing_in { 'Signing in…' } else { 'Sign In' }, button_id: 'sign-in', loading: state.is_signing_in,
		disabled: state.is_signing_in, full_width: !view.compact, show_cancel: state.is_sign_in_cancellable, error_text: state.last_auth_error,
		action: ViewAction{state: view.state.clone(), kind: .sign_in}, cancel: cancel}
}
