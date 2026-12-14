// SPDX-License-Identifier: GPL-3.0-or-later
module openaiprovider

import modules.llm.providers.openaiclient as wire
import sync.arc

pub fn new_provider(http arc.Arc[Resource],credentials arc.Arc[Resource],configuration Settings,mut host Host) Provider {
 url:=api_url(&configuration)
 key:=host.create_key(&url,&api_key_env_var_name)
 state:=State{owner:arc.new(StateCell{credentials:credentials,data:StateData{configuration:configuration,key:key_at_url(&key,&url)}})}
 host.observe_settings(state.owner.downgrade())
 return Provider{http:http,state:state,limiters:host.new_limiters()}
}
pub fn settings(state &State) Settings { return state.snapshot().configuration.clone() }
pub fn api_url(configuration &Settings) string { return if configuration.api_url.len==0 { default_api_url } else { configuration.api_url.clone() } }
pub fn (state &State) is_authenticated() bool { return state.snapshot().key.key!=none }
pub struct KeyTask implements Owned { state arc.Weak[StateCell] credentials arc.Arc[Resource] url string previous KeySnapshot key ?string store bool }
pub fn (state &State) set_api_key(key ?string) KeyTask { configuration:=settings(state);return KeyTask{state:state.owner.downgrade(),credentials:state.owner.get().credentials.clone(),url:api_url(&configuration),key:key,store:true} }
pub fn (state &State) authenticate() KeyTask { snapshot:=state.snapshot();return KeyTask{state:state.owner.downgrade(),credentials:state.owner.get().credentials.clone(),url:api_url(&snapshot.configuration),previous:snapshot.key.clone()} }
pub fn (task KeyTask) run(mut host Host) ! {
 key:=if task.store { host.store_key(task.credentials.get(),&task.url,clone_optional(task.key))! } else { host.load_key(task.credentials.get(),&task.url,&task.previous)! }
 owner:=task.state.upgrade() or { return error('provider state was released') };cell:=owner.get()
 lock cell.data { cell.data.key=key_at_url(&key,&task.url) }
 host.notify()
}
fn clone_optional(value ?string) ?string { if text:=value { return text.clone() };return none }
pub fn (state &State) handle_settings_change(configuration Settings,mut host Host) {
 url:=api_url(&configuration);snapshot:=state.snapshot();cell:=state.owner.get()
 key:=host.handle_url_change(cell.credentials.get(),&url,&snapshot.key)
 lock cell.data { cell.data.configuration=configuration;cell.data.key=key }
 host.notify()
}
/// Every model this provider offers, keyed by id: the built-in models,
/// with settings entries added or overriding built-in ones.
pub fn (provider &Provider) open_ai_models() []wire.Model {
 mut models:=map[string]wire.Model{}
 for model in wire.builtin_models() { if model.kind!=.custom { models[model.id()]=model.clone() } }
 snapshot:=provider.state.snapshot()
 for model in snapshot.configuration.available_models {
  models[model.name]=wire.Model{kind:.custom,custom:wire.CustomModel{name:model.name.clone(),display_name:clone_optional(model.display_name),max_tokens:model.max_tokens,max_output_tokens:model.max_output_tokens,max_completion_tokens:model.max_completion_tokens,reasoning_effort:model.reasoning_effort,supports_chat_completions:model.capabilities.chat_completions,supports_images:model.capabilities.images}}
 }
 mut keys:=models.keys();keys.sort();mut result:=[]wire.Model{}
 for key in keys { result<<models[key].clone() }
 return result
}
/// The current configuration of `model`, if this provider still offers it.
pub fn (provider &Provider) config(model &LanguageModel) !wire.Model { for candidate in provider.open_ai_models() { if candidate.id()==model.id { return candidate.clone() } };return error('Model ${model.id} is unavailable from OpenAI') }
pub fn (provider &Provider) observable_entity() ?State { return provider.state.clone() }
pub fn (_ &Provider) id() string { return provider_id }
pub fn (_ &Provider) name() string { return provider_name }
pub fn (_ &Provider) icon() string { return 'AiOpenAi' }
pub fn (provider &Provider) default_model() ?LanguageModel { return provider.find_model(wire.default_model().id()) }
pub fn (provider &Provider) default_fast_model() ?LanguageModel { return provider.find_model(wire.default_fast().id()) }
fn (provider &Provider) find_model(id string) ?LanguageModel { for model in provider.open_ai_models() { if model.id()==id { return language_model(&model) } };return none }
pub fn (provider &Provider) recommended_models() []LanguageModel { mut models:=[]LanguageModel{};if model:=provider.find_model(wire.Model{kind:.five_point_six_sol}.id()) { models<<model };return models }
pub fn (provider &Provider) provided_models() []LanguageModel { mut result:=[]LanguageModel{};for model in provider.open_ai_models() { result<<language_model(&model) };return result }
pub fn (provider &Provider) is_authenticated() bool { return provider.state.is_authenticated() }
pub fn (provider &Provider) authenticate() KeyTask { return provider.state.authenticate() }
pub fn (provider &Provider) set_api_key(key ?string) KeyTask { return provider.state.set_api_key(key) }
pub fn (provider &Provider) settings_view() ?SettingsView { snapshot:=provider.state.snapshot();return SettingsView{has_key:snapshot.key.key!=none,from_environment:snapshot.key.from_environment,env_var_name:api_key_env_var_name,url:'https://platform.openai.com/api-keys'} }
pub fn (_ &Provider) fast_mode_confirmation() ?FastModeConfirmation { return FastModeConfirmation{title:'Enable Fast Mode for OpenAI?',message:"Fast mode sends requests using OpenAI's Priority processing tier, which targets significantly lower latency than the standard tier and is billed at a premium per-token rate."} }

pub fn language_model(model &wire.Model) LanguageModel {
 images:=if model.kind==.four { false } else if model.kind==.custom { model.custom.supports_images } else { true }
 return LanguageModel{id:model.id(),name:model.display_name(),telemetry_id:'openai/${model.id()}',max_tokens:model.max_token_count(),max_output_tokens:model.max_output_tokens(),supports_images:images,supports_thinking:supports_selectable_thinking_effort(model),supports_fast_mode:model.supports_priority(),supports_ultrafast_mode:model.supports_ultrafast(),supports_server_side_compaction:model.supports_compaction(),supports_explicit_compaction:model.supports_compaction(),supported_effort_levels:supported_thinking_effort_levels(model)}
}
