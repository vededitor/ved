// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekprovider

import modules.llm.providers.openaicompletion as core
import sync.arc

pub const provider_id='deepseek'
pub const provider_name='DeepSeek'
pub const api_key_env_var_name='DEEPSEEK_API_KEY'
pub const default_api_url='https://api.deepseek.com/v1'
pub enum ModelKind { v4_1_flash v4_pro custom }
pub struct Model implements IClone { pub: kind ModelKind name string display_name ?string max_tokens u64 max_output_tokens ?u64 }
pub fn (model &Model) id() string { return match model.kind { .v4_1_flash {'deepseek-flash'} .v4_pro {'deepseek-v4-pro'} .custom {model.name.clone()} } }
pub fn (model &Model) label() string { return match model.kind { .v4_1_flash {'DeepSeek V4.1 Flash'} .v4_pro {'DeepSeek V4 Pro'} .custom {if name:=model.display_name {name.clone()} else {model.name.clone()}} } }
pub fn (model &Model) supports_images() bool { return model.kind==.v4_1_flash }
pub fn (model &Model) token_limit() u64 { return if model.kind==.custom {model.max_tokens} else {1000000} }
pub fn (model &Model) output_limit() ?u64 { return if model.kind==.custom {model.max_output_tokens} else {?u64(384000)} }
pub struct AvailableModel implements IClone { pub: name string display_name ?string max_tokens u64 max_output_tokens ?u64 }
pub struct Header implements IClone { pub: name string value string }
pub struct Settings implements IClone { pub: api_url string available_models []AvailableModel custom_headers []Header }
pub struct EffortLevel implements IClone { pub: name string value string is_default bool supports_disabling_thinking ?bool }
pub struct SharedEfforts implements IClone { owner arc.Arc[[]EffortLevel] }
pub fn (efforts &SharedEfforts) clone() SharedEfforts { return SharedEfforts{owner:efforts.owner.clone()} }
pub fn (efforts &SharedEfforts) values() []EffortLevel { return efforts.owner.get().clone() }
pub struct LanguageModel implements IClone {
pub:
 id string
 name string
 provider_id string=provider_id
 provider_name string=provider_name
 telemetry_id string
 max_tokens u64
 max_output_tokens ?u64
 supports_tools bool=true
 supports_streaming_tools bool=true
 supports_thinking bool
 supports_images bool
 tool_choice_auto bool=true
 tool_choice_any bool=true
 tool_choice_none bool=true
 preserve_request_prefix bool=true
 supported_effort_levels SharedEfforts
}
@[noinit]
pub struct Resource implements Drop { pub: id u64 release fn(u64) @[required] }
pub fn (mut value Resource) drop() { value.release(value.id) }
pub fn resource(id u64,release fn(u64)) arc.Arc[Resource] { return arc.new(Resource{id:id,release:release}) }
pub struct KeySnapshot implements IClone { pub: key ?string from_environment bool url string }
struct StateData { mut: configuration Settings key KeySnapshot }
pub struct StateCell { credentials arc.Arc[Resource] mut: data shared StateData }
pub struct State implements Owned { owner arc.Arc[StateCell] }
pub fn (state &State) clone() State { return State{owner:state.owner.clone()} }
pub struct Snapshot { pub: configuration Settings key KeySnapshot }
pub fn (state &State) snapshot() Snapshot { cell:=state.owner.get();rlock cell.data { return Snapshot{configuration:cell.data.configuration.clone(),key:cell.data.key.clone()} } }
pub struct Provider implements Owned { http arc.Arc[Resource] state State limiters arc.Arc[Resource] }
pub struct SettingsView { pub: has_key bool from_environment bool env_var_name string url string }
pub enum ThinkingKind { enabled disabled }
pub struct Thinking { pub: kind ThinkingKind }
pub enum ReasoningEffort { low high max }
pub enum ToolChoice { none auto required }
pub struct Request implements Owned, IClone {
pub:
 model string
 messages []core.ChatMessage
 stream bool=true
 max_tokens ?u64
 temperature ?f32
 thinking ?Thinking
 reasoning_effort ?ReasoningEffort
 response_format ?string
 tool_choice ?ToolChoice
 tools []core.WireTool
}
pub struct FunctionChunk implements IClone { pub: name ?string arguments ?string }
pub struct ToolCallChunk implements IClone { pub: index int id ?string function ?FunctionChunk }
pub struct StreamDelta implements IClone { pub: content ?string reasoning_content ?string tool_calls []ToolCallChunk }
pub struct StreamChoice implements IClone { pub: delta StreamDelta finish_reason ?string }
pub struct Usage { pub: prompt_tokens u64 completion_tokens u64 }
pub struct StreamResponse implements IClone { pub: choices []StreamChoice usage ?Usage }
pub struct SourcePoll implements IClone { pub: state core.PollState event ?StreamResponse error_value ?core.CompletionError }
pub struct Stream implements Owned { pub: native arc.Arc[Resource] }
pub struct RequestJob implements Owned { http arc.Arc[Resource] limiter arc.Arc[Resource] url string key ?string headers []Header request Request }
pub interface Host {
mut:
 create_key(url &string,env &string) KeySnapshot
 observe_settings(state arc.Weak[StateCell])
 load_key(credentials &Resource,url &string,previous &KeySnapshot) !KeySnapshot
 store_key(credentials &Resource,url &string,key ?string) !KeySnapshot
 handle_url_change(credentials &Resource,url &string,previous &KeySnapshot) KeySnapshot
 notify()
 new_limiters() arc.Arc[Resource]
 limiter_for_model(registry &Resource,model &string) arc.Arc[Resource]
 acquire(limiter &Resource) !arc.Arc[Resource]
 start_stream(http &Resource,url &string,key &string,request Request,headers &[]Header) !arc.Arc[Resource]
 poll_stream(stream &Resource) SourcePoll
 background_executor() arc.Arc[Resource]
 stream_in_background(stream MappedStream,executor arc.Arc[Resource]) arc.Arc[Resource]
}
