// SPDX-License-Identifier: GPL-3.0-or-later
module openaiprovider

import modules.llm.providers.openaiclient as wire
import modules.llm.providers.openaicompletion as completion
import sync.arc

pub const provider_id = 'openai'
pub const provider_name = 'OpenAI'
pub const api_key_env_var_name = 'OPENAI_API_KEY'
pub const default_api_url = 'https://api.openai.com/v1'
pub struct Header implements IClone { pub: name string value string }
pub struct Capabilities { pub: chat_completions bool = true images bool = true }
pub struct AvailableModel implements IClone {
pub:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 max_completion_tokens ?u64
 reasoning_effort ?wire.ReasoningEffort
 capabilities Capabilities
}
pub struct Settings implements IClone { pub: api_url string available_models []AvailableModel custom_headers []Header }
pub struct EffortLevel implements IClone { pub: name string value string is_default bool supports_disabling_thinking ?bool }
pub struct LanguageModel implements IClone {
pub:
 id string
 name string
 provider_id string = provider_id
 provider_name string = provider_name
 telemetry_id string
 max_tokens u64
 max_output_tokens ?u64
 supports_tools bool = true
 supports_images bool
 tool_choice_auto bool = true
 tool_choice_any bool = true
 tool_choice_none bool = true
 preserve_request_prefix bool = true
 supports_streaming_tools bool = true
 supports_thinking bool
 supports_fast_mode bool
 supports_ultrafast_mode bool
 supports_server_side_compaction bool
 supports_explicit_compaction bool
 supported_effort_levels []EffortLevel
 supports_split_token_display bool = true
}
pub fn (model &LanguageModel) supports_speed(speed &completion.Speed) bool { return match *speed { .standard {true} .fast {model.supports_fast_mode} .ultrafast {model.supports_ultrafast_mode} } }
@[noinit]
pub struct Resource implements Drop { pub: id u64 release fn(u64) @[required] }
pub fn (mut resource Resource) drop() { resource.release(resource.id) }
pub fn resource(id u64, release fn(u64)) arc.Arc[Resource] { return arc.new(Resource{id:id,release:release}) }
pub struct KeySnapshot implements IClone { pub: key ?string from_environment bool url string }
struct StateData { mut: configuration Settings key KeySnapshot }
pub struct StateCell { credentials arc.Arc[Resource] mut: data shared StateData }
pub struct State implements Owned { owner arc.Arc[StateCell] }
pub fn (state &State) clone() State { return State{owner:state.owner.clone()} }
pub struct Snapshot { pub: configuration Settings key KeySnapshot }
pub fn (state &State) snapshot() Snapshot { cell:=state.owner.get();rlock cell.data { return Snapshot{configuration:cell.data.configuration.clone(),key:cell.data.key.clone()} } }
pub struct Provider implements Owned { http arc.Arc[Resource] state State limiters arc.Arc[Resource] }
pub struct SettingsView { pub: has_key bool from_environment bool env_var_name string url string }
pub struct FastModeConfirmation { pub: title string message string }
pub struct CompactedResponse { pub: usage completion.ResponseUsage payload string }
pub struct CompactionResult { pub: usage completion.TokenUsage context completion.ProviderCompactionState }
pub struct Stream implements Owned { pub: native arc.Arc[Resource] permit arc.Arc[Resource] }
pub enum WireKind { chat response compact }
pub type WireRequest = completion.ChatRequest | completion.ResponseRequest
pub struct RequestJob implements Owned { http arc.Arc[Resource] limiter arc.Arc[Resource] url string key ?string headers []Header request WireRequest kind WireKind }
pub interface Host {
mut:
 create_key(url &string, env &string) KeySnapshot
 observe_settings(state arc.Weak[StateCell])
 load_key(credentials &Resource,url &string,previous &KeySnapshot) !KeySnapshot
 store_key(credentials &Resource,url &string,key ?string) !KeySnapshot
 handle_url_change(credentials &Resource,url &string,previous &KeySnapshot) KeySnapshot
 notify()
 new_limiters() arc.Arc[Resource]
 limiter_for_model(registry &Resource,model &string) arc.Arc[Resource]
 acquire(limiter &Resource,stream bool) !arc.Arc[Resource]
 start_chat(http &Resource,url &string,key &string,request completion.ChatRequest,headers &[]Header) !arc.Arc[Resource]
 start_response(http &Resource,url &string,key &string,request completion.ResponseRequest,headers &[]Header) !arc.Arc[Resource]
 compact_response(http &Resource,url &string,key &string,request completion.ResponseRequest,headers &[]Header) !CompactedResponse
 count_input_tokens(http &Resource,url &string,key &string,request completion.ResponseRequest,headers &[]Header) !u64
 into_compacted_context(response CompactedResponse,owner &string) !completion.ProviderCompactionState
 map_chat(source arc.Arc[Resource]) arc.Arc[Resource]
 map_response(source arc.Arc[Resource],owner &string) arc.Arc[Resource]
 background_executor() arc.Arc[Resource]
 stream_in_background(source arc.Arc[Resource],executor arc.Arc[Resource]) arc.Arc[Resource]
}

pub struct TokenCount { pub: count ?u64 }

fn key_at_url(key &KeySnapshot,url &string) KeySnapshot { return KeySnapshot{key:clone_optional(key.key),from_environment:key.from_environment,url:url.clone()} }
fn key_for_snapshot(snapshot &Snapshot) ?string { url:=api_url(&snapshot.configuration);if snapshot.key.from_environment || snapshot.key.url==url { return clone_optional(snapshot.key.key) };return none }
