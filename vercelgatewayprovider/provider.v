// SPDX-License-Identifier: GPL-3.0-or-later
module vercelgatewayprovider

import sync.arc

pub fn new_provider(http arc.Arc[Resource], credentials arc.Arc[Resource], configuration Settings, mut host Host) Provider {
 url:=api_url(&configuration)
 key:=host.create_api_key(&url,&api_key_env_var_name)
 state:=State{owner:arc.new(StateCell{http:http.clone(),credentials:credentials,data:StateData{configuration:configuration,key:key_at_url(&key,&url)}})}
 host.observe_settings(state.downgrade())
 return Provider{http:http,state:state,request_limiters:host.new_limiters()}
}
pub fn settings(state &State) Settings { return state.snapshot().configuration.clone() }
pub fn api_url(configuration &Settings) string { return if configuration.api_url.len==0 { default_api_url } else { configuration.api_url.clone() } }
pub fn default_available_model() AvailableModel {
 return AvailableModel{name:'openai/gpt-5.3-codex',display_name:'GPT 5.3 Codex',max_tokens:400000,max_output_tokens:128000}
}
pub fn (state &State) is_authenticated() bool { return state.snapshot().key.value != none }
pub struct KeyTask implements Owned { state arc.Weak[StateCell] credentials arc.Arc[Resource] url string key ?string }
pub fn (state &State) set_api_key(key ?string) KeyTask {
 configuration:=settings(state)
 return KeyTask{state:state.downgrade(),credentials:state.owner.get().credentials.clone(),url:api_url(&configuration),key:key}
}
pub fn (task KeyTask) run(mut host Host) ! {
 key:=host.store_key(task.credentials.get(),&task.url,clone_optional(task.key))!
 owner:=task.state.upgrade() or { return error('provider state was released') }
 cell:=owner.get()
 lock cell.data { cell.data.key=key_at_url(&key,&task.url) }
 host.notify()
}
pub struct AuthenticateTask implements Owned { state arc.Weak[StateCell] credentials arc.Arc[Resource] url string previous KeySnapshot }
pub fn (state &State) authenticate() AuthenticateTask {
 snapshot:=state.snapshot()
 return AuthenticateTask{state:state.downgrade(),credentials:state.owner.get().credentials.clone(),url:api_url(&snapshot.configuration),previous:snapshot.key.clone()}
}
pub fn (task AuthenticateTask) run(mut host Host) ! {
 mut failure:=?string(none)
 loaded:=host.load_key(task.credentials.get(),&task.url,&task.previous) or { failure=err.msg(); task.previous.clone() }
 if owner:=task.state.upgrade() {
  state:=State{owner:owner}
  cell:=state.owner.get()
  lock cell.data { cell.data.key=key_at_url(&loaded,&task.url) }
  state.restart_fetch_models_task(mut host)
 }
 if message:=failure { return error(message) }
}
pub fn (state &State) handle_settings_change(configuration Settings, mut host Host) {
 cell:=state.owner.get()
 mut changed:=false
 lock cell.data {
  if cell.data.configuration != configuration { cell.data.configuration=configuration; changed=true }
 }
 if changed { host.schedule_authenticate(state.authenticate()); host.notify() }
}
pub struct FetchModelsTask implements Owned {
 state arc.Weak[StateCell]
 http arc.Arc[Resource]
 url string
 key ?string
 headers []Header
 generation u64
}
pub fn (state &State) fetch_models() FetchModelsTask {
 snapshot:=state.snapshot()
 return FetchModelsTask{state:state.downgrade(),http:state.owner.get().http.clone(),url:api_url(&snapshot.configuration),key:key_for_url(&snapshot),headers:snapshot.configuration.custom_headers.clone(),generation:snapshot.generation}
}
pub fn (task FetchModelsTask) run(mut host Host) ! {
 models:=list_models(task.http.get(),&task.url,clone_optional(task.key),&task.headers,mut host) or {
  message:=err.msg()
  if owner:=task.state.upgrade() {
   cell:=owner.get()
   lock cell.data { if cell.data.generation==task.generation { cell.data.last_fetch_error=message.clone() } }
  }
  host.log_error(&message)
  return err
 }
 owner:=task.state.upgrade() or { return error('provider state was released') }
 cell:=owner.get()
 lock cell.data {
  if cell.data.generation!=task.generation { return }
  cell.data.models=models
  cell.data.last_fetch_error=none
 }
 host.notify()
}
pub fn (state &State) restart_fetch_models_task(mut host Host) {
 cell:=state.owner.get()
 if state.is_authenticated() {
  lock cell.data { cell.data.generation++ }
  task:=host.schedule_fetch(state.fetch_models())
  lock cell.data { cell.data.tasks=[task] }
 } else {
  lock cell.data { cell.data.models=[]AvailableModel{};cell.data.last_fetch_error=none }
 }
}
/// Every model this provider offers, keyed by id: the default model, then
/// the fetched list, then settings entries, each overriding the last.
pub fn (provider &Provider) vercel_ai_gateway_models() []AvailableModel {
 snapshot:=provider.state.snapshot()
 mut models:=map[string]AvailableModel{}
 default_model:=default_available_model()
 models[default_model.name]=default_model
 for model in snapshot.models { models[model.name]=model.clone() }
 for model in snapshot.configuration.available_models { models[model.name]=model.clone() }
 mut keys:=models.keys();keys.sort()
 mut result:=[]AvailableModel{}
 for key in keys { result<<models[key].clone() }
 return result
}
/// The current configuration of `model`, if this provider still offers it.
pub fn (provider &Provider) config(model &LanguageModel) !AvailableModel {
 for candidate in provider.vercel_ai_gateway_models() { if candidate.name==model.id { return candidate.clone() } }
 return CompletionError{kind:.model_unavailable,message:'Model ${model.id} is unavailable from ${provider_name}'}
}
pub fn (provider &Provider) observable_entity() ?State { return provider.state.clone() }
pub fn (_ &Provider) id() string { return provider_id }
pub fn (_ &Provider) name() string { return provider_name }
pub fn (_ &Provider) icon() string { return 'AiVercel' }
pub fn (provider &Provider) default_model() ?LanguageModel {
 for model in provider.vercel_ai_gateway_models() { if model.name==default_available_model().name { return language_model(&model) } }
 return none
}
pub fn (_ &Provider) default_fast_model() ?LanguageModel { return none }
pub fn (provider &Provider) provided_models() []LanguageModel {
 mut result:=[]LanguageModel{}
 for model in provider.vercel_ai_gateway_models() { result<<language_model(&model) }
 return result
}
pub fn (provider &Provider) is_authenticated() bool { return provider.state.is_authenticated() }
pub fn (provider &Provider) authenticate() AuthenticateTask { return provider.state.authenticate() }
pub fn (provider &Provider) refresh_models(mut host Host) { provider.state.restart_fetch_models_task(mut host) }
pub fn (provider &Provider) settings_view() ?SettingsView {
 snapshot:=provider.state.snapshot()
 return SettingsView{has_key:snapshot.key.value!=none,from_environment:snapshot.key.from_environment,env_var_name:api_key_env_var_name,url:'https://vercel.com/d?to=%2F%5Bteam%5D%2F%7E%2Fai%2Fapi-keys&title=Go+to+AI+Gateway'}
}
pub fn (provider &Provider) set_api_key(key ?string) KeyTask { return provider.state.set_api_key(key) }
pub struct CompletionTask implements Owned {
 http arc.Arc[Resource]
 limiter arc.Arc[Resource]
 url string
 key ?string
 headers []Header
 request ChatRequest
}
pub fn (provider &Provider) stream_open_ai(limiter arc.Arc[Resource], request ChatRequest) CompletionTask {
 snapshot:=provider.state.snapshot()
 return CompletionTask{http:provider.http.clone(),limiter:limiter,url:api_url(&snapshot.configuration),key:key_for_url(&snapshot),headers:snapshot.configuration.custom_headers.clone(),request:request}
}
pub fn (task CompletionTask) run(mut host Host) !CompletionStream {
 permit:=host.acquire_stream(task.limiter.get())!
 key:=task.key or { return CompletionError{kind:.no_api_key,message:'No API key for ${provider_name}'} }
 stream:=host.stream(task.http.get(),&task.url,&key,&task.headers,ChatRequest{payload:task.request.payload.clone()}) or {
  if err is OpenAiError { return map_open_ai_error(OpenAiError{http_response:err.http_response,status:err.status,body:err.body.clone(),headers:err.headers.clone(),message:err.message.clone()}) };return err
 }
 return CompletionStream{stream:stream,permit:permit}
}
pub fn (provider &Provider) stream_completion(model &LanguageModel, request Request, mut host Host) !CompletionStream {
 config:=provider.config(model)!
 limiter:=host.limiter_for_model(provider.request_limiters.get(),&model.id)
 converted:=host.convert(request,ConvertOptions{model:config.name.clone(),parallel_tool_calls:config.capabilities.parallel_tool_calls,prompt_cache_key:config.capabilities.prompt_cache_key,max_output_tokens:config.max_output_tokens})!
 task:=provider.stream_open_ai(limiter,converted)
 executor:=host.background_executor()
 stream:=task.run(mut host)!
 mapped:=host.map_chat_events(stream.stream.clone())
 return CompletionStream{stream:host.stream_in_background(mapped,executor),permit:stream.permit.clone()}
}
pub fn language_model(model &AvailableModel) LanguageModel {
 return LanguageModel{id:model.name.clone(),name:if name:=model.display_name { name.clone() } else { model.name.clone() },provider_id:provider_id,provider_name:provider_name,telemetry_id:'vercel_ai_gateway/${model.name}',max_tokens:model.max_tokens,max_output_tokens:model.max_output_tokens,supports_tools:model.capabilities.tools,supports_images:model.capabilities.images,tool_choice_auto:model.capabilities.tools,tool_choice_any:model.capabilities.tools}
}
