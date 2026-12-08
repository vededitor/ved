// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekprovider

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
pub fn (provider &Provider) deepseek_models() []Model {
 mut models:=[Model{kind:.v4_1_flash},Model{kind:.v4_pro}]
 snapshot:=provider.state.snapshot()
 for available in snapshot.configuration.available_models {
  custom:=Model{kind:.custom,name:available.name.clone(),display_name:clone_optional(available.display_name),max_tokens:available.max_tokens,max_output_tokens:available.max_output_tokens}
  mut found:=false
  for i,existing in models { if existing.id()==available.name { models[i]=custom.clone();found=true;break } }
  if !found { models<<custom }
 }
 return models
}
/// The current configuration of `model`, if this provider still offers it.
pub fn (provider &Provider) config(model &LanguageModel) !Model { for candidate in provider.deepseek_models() { if candidate.id()==model.id { return candidate.clone() } };return error('Model ${model.id} is unavailable from DeepSeek') }
pub fn (provider &Provider) observable_entity() ?State { return provider.state.clone() }
pub fn (_ &Provider) id() string { return provider_id }
pub fn (_ &Provider) name() string { return provider_name }
pub fn (_ &Provider) icon() string { return 'AiDeepSeek' }
pub fn (provider &Provider) default_model() ?LanguageModel { return provider.find_model('deepseek-v4-pro') }
pub fn (provider &Provider) default_fast_model() ?LanguageModel { return provider.find_model('deepseek-flash') }
fn (provider &Provider) find_model(id string) ?LanguageModel { for model in provider.deepseek_models() { if model.id()==id { return language_model(&model) } };return none }
pub fn (provider &Provider) provided_models() []LanguageModel { mut result:=[]LanguageModel{};for model in provider.deepseek_models() { result<<language_model(&model) };return result }
pub fn (provider &Provider) is_authenticated() bool { return provider.state.is_authenticated() }
pub fn (provider &Provider) authenticate() KeyTask { return provider.state.authenticate() }
pub fn (provider &Provider) set_api_key(key ?string) KeyTask { return provider.state.set_api_key(key) }
pub fn (provider &Provider) settings_view() ?SettingsView { snapshot:=provider.state.snapshot();return SettingsView{has_key:snapshot.key.key!=none,from_environment:snapshot.key.from_environment,env_var_name:api_key_env_var_name,url:'https://platform.deepseek.com/api_keys'} }
pub fn language_model(model &Model) LanguageModel {
 thinking:=model.kind!=.custom
 levels:=if thinking {[EffortLevel{name:'Low',value:'low'},EffortLevel{name:'High',value:'high',is_default:true},EffortLevel{name:'Max',value:'max'}]} else {[]EffortLevel{}}
 return LanguageModel{id:model.id(),name:model.label(),telemetry_id:'deepseek/${model.id()}',max_tokens:model.token_limit(),max_output_tokens:model.output_limit(),supports_images:model.supports_images(),supports_thinking:thinking,supported_effort_levels:SharedEfforts{owner:arc.new(levels)}}
}
fn key_at_url(key &KeySnapshot,url &string) KeySnapshot { return KeySnapshot{key:clone_optional(key.key),from_environment:key.from_environment,url:url.clone()} }
fn key_for_snapshot(snapshot &Snapshot) ?string { url:=api_url(&snapshot.configuration);if snapshot.key.from_environment || snapshot.key.url==url { return clone_optional(snapshot.key.key) };return none }
