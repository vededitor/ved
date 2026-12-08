// SPDX-License-Identifier: GPL-3.0-or-later
module vercelgatewayprovider

import sync.arc

pub const provider_id = 'vercel_ai_gateway'
pub const provider_name = 'Vercel AI Gateway'
pub const default_api_url = 'https://ai-gateway.vercel.sh/v1'
pub const api_key_env_var_name = 'VERCEL_AI_GATEWAY_API_KEY'

pub struct Header implements IClone { pub: name string value string }
pub struct Capabilities implements Copy {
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
 capabilities Capabilities
}
pub struct Settings implements IClone {
pub:
 api_url string
 available_models []AvailableModel
 custom_headers []Header
}
pub struct LanguageModel implements IClone {
pub:
 id string
 name string
 provider_id string
 provider_name string
 telemetry_id string
 max_tokens u64
 max_output_tokens ?u64
 supports_tools bool
 supports_images bool
 tool_choice_auto bool
 tool_choice_any bool
 tool_choice_none bool = true
 supports_streaming_tools bool = true
 supports_split_token_display bool = true
}
// Other-module request values remain owned throughout conversion and transport.
// payload is the complete serialized LanguageModelRequest, not a text-only loss.
pub struct Request implements Owned { pub: payload string }
pub struct ChatRequest implements Owned { pub: payload string }
pub struct ConvertOptions {
pub:
 model string
 parallel_tool_calls bool
 prompt_cache_key bool
 max_output_tokens ?u64
 max_tokens_parameter string = 'max_completion_tokens'
 reasoning_effort ?string
 extra_flag bool
}
@[noinit]
pub struct Resource implements Drop {
pub:
 id u64
 release fn (u64) @[required]
}
pub fn (mut resource Resource) drop() { resource.release(resource.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{id:id, release:release}) }
pub struct KeySnapshot implements IClone { pub: value ?string from_environment bool api_url string }
pub struct HttpRequest implements Owned { pub: method string url string headers []Header body string }
pub struct HttpResponse implements Owned { pub: status int body string headers []Header }
pub struct SettingsView { pub: has_key bool from_environment bool env_var_name string url string }
pub enum ErrorKind { no_api_key model_unavailable build_request http_send read_response deserialize http_status other }
pub struct CompletionError implements IClone {
pub:
 kind ErrorKind
 status int
 message string
 retry_after ?u64
 host string
}
pub fn (failure &CompletionError) msg() string { return failure.message.clone() }
pub fn (failure &CompletionError) code() int { return int(failure.kind) }
pub struct OpenAiError implements IClone { pub: http_response bool status int body string headers []Header message string }

// Missing GPUI, credentials, HTTP, OpenAI converter and mapper services. A
// scheduled job must be retained by the returned native task; dropping the task
// cancels it. Detached authentication and settings observers belong to the host.
pub interface Host {
mut:
 create_api_key(url &string, environment &string) KeySnapshot
 observe_settings(state arc.Weak[StateCell])
 load_key(credentials &Resource, url &string, previous &KeySnapshot) !KeySnapshot
 store_key(credentials &Resource, url &string, key ?string) !KeySnapshot
 schedule_authenticate(task AuthenticateTask)
 schedule_fetch(task FetchModelsTask) arc.Arc[Resource]
 notify()
 log_error(message &string)
 new_limiters() arc.Arc[Resource]
 limiter_for_model(registry &Resource, model &string) arc.Arc[Resource]
 acquire_stream(limiter &Resource) !arc.Arc[Resource]
 send(http &Resource, request HttpRequest) !HttpResponse
 read_response_body(response &HttpResponse) !string
 convert(request Request, options ConvertOptions) !ChatRequest
 stream(http &Resource, url &string, key &string, headers &[]Header, request ChatRequest) !arc.Arc[Resource]
 map_chat_events(stream arc.Arc[Resource]) arc.Arc[Resource]
 background_executor() arc.Arc[Resource]
 stream_in_background(stream arc.Arc[Resource], executor arc.Arc[Resource]) arc.Arc[Resource]
}

struct StateData {
mut:
 configuration Settings
 key KeySnapshot
 models []AvailableModel
 tasks []arc.Arc[Resource]
 last_fetch_error ?string
 generation u64
}
pub struct StateCell {
 http arc.Arc[Resource]
 credentials arc.Arc[Resource]
mut:
 data shared StateData
}
pub struct State implements Owned { owner arc.Arc[StateCell] }
pub fn (state &State) clone() State { return State{owner:state.owner.clone()} }
pub fn (state &State) downgrade() arc.Weak[StateCell] { return state.owner.downgrade() }
pub struct Provider implements Owned {
 http arc.Arc[Resource]
 state State
 request_limiters arc.Arc[Resource]
}
pub struct StateSnapshot {
pub:
 configuration Settings
 key KeySnapshot
 models []AvailableModel
 last_fetch_error ?string
 generation u64
}
pub fn (state &State) snapshot() StateSnapshot {
 cell:=state.owner.get()
 rlock cell.data {
  return StateSnapshot{configuration:cell.data.configuration.clone(),key:cell.data.key.clone(),models:cell.data.models.clone(),last_fetch_error:clone_optional(cell.data.last_fetch_error),generation:cell.data.generation}
 }
}
fn clone_optional(value ?string) ?string { if text:=value { return text.clone() }; return none }

pub fn (failure &OpenAiError) msg() string { return failure.message.clone() }
pub fn (failure &OpenAiError) code() int { return failure.status }
pub struct CompletionStream implements Owned { pub: stream arc.Arc[Resource] permit arc.Arc[Resource] }

fn key_for_url(snapshot &StateSnapshot) ?string { url:=api_url(&snapshot.configuration);if snapshot.key.from_environment || snapshot.key.api_url==url { return clone_optional(snapshot.key.value) };return none }
fn key_at_url(key &KeySnapshot,url &string) KeySnapshot { return KeySnapshot{value:clone_optional(key.value),from_environment:key.from_environment,api_url:url.clone()} }
