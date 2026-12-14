module openaiprovider

import modules.llm.providers.openaiclient as wire
import modules.llm.providers.openaicompletion as completion
import sync.arc

fn native_release(_ u64) {}
struct TestHost {
 MissingHost
mut: chats []completion.ChatRequest responses []completion.ResponseRequest modes []bool }
fn (mut host TestHost) create_key(_ &string,_ &string) KeySnapshot { return KeySnapshot{key:'key'} }
fn (mut host TestHost) new_limiters() arc.Arc[Resource] { return resource(3,native_release) }
fn (mut host TestHost) limiter_for_model(_ &Resource,_ &string) arc.Arc[Resource] { return resource(4,native_release) }
fn (mut host TestHost) acquire(_ &Resource,stream bool) !arc.Arc[Resource] { host.modes<<stream;return resource(5,native_release) }
fn (mut host TestHost) start_chat(_ &Resource,_ &string,key &string,request completion.ChatRequest,_ &[]Header) !arc.Arc[Resource] { assert *key=='key';host.chats<<request;return resource(6,native_release) }
fn (mut host TestHost) start_response(_ &Resource,_ &string,key &string,request completion.ResponseRequest,_ &[]Header) !arc.Arc[Resource] { assert *key=='key';host.responses<<request;return resource(7,native_release) }
fn (mut host TestHost) count_input_tokens(_ &Resource,_ &string,_ &string,request completion.ResponseRequest,_ &[]Header) !u64 { host.responses<<request;return 19 }
fn (mut host TestHost) compact_response(_ &Resource,_ &string,_ &string,request completion.ResponseRequest,_ &[]Header) !CompactedResponse { host.responses<<request;return CompactedResponse{usage:completion.ResponseUsage{input_tokens:20,cached_tokens:5,output_tokens:4},payload:'[]'} }
fn (mut host TestHost) into_compacted_context(response CompactedResponse,owner &string) !completion.ProviderCompactionState { return completion.ProviderCompactionState{provider_id:owner.clone(),payload:response.payload.clone()} }
fn (mut host TestHost) map_chat(source arc.Arc[Resource]) arc.Arc[Resource] { return source }
fn (mut host TestHost) map_response(source arc.Arc[Resource],owner &string) arc.Arc[Resource] { assert *owner==provider_id;return source }
fn (mut host TestHost) background_executor() arc.Arc[Resource] { return resource(8,native_release) }
fn (mut host TestHost) stream_in_background(source arc.Arc[Resource],_ arc.Arc[Resource]) arc.Arc[Resource] { return source }
fn make_provider(configuration Settings,mut host TestHost) Provider { return new_provider(resource(1,native_release),resource(2,native_release),configuration,mut host) }
fn test_catalog_override_defaults_and_capabilities() {
 mut host:=TestHost{}
 provider:=make_provider(Settings{available_models:[AvailableModel{name:'gpt-4',display_name:'Custom four',max_tokens:99,capabilities:Capabilities{chat_completions:true,images:true}}]},mut host)
 models:=provider.provided_models()
 assert models.len==23
 mut found:=false
 for model in models { if model.id=='gpt-4' { found=true;assert model.name=='Custom four';assert model.max_tokens==99;assert model.supports_images } }
 assert found
 assert provider.default_model() or { panic('default') }.id==wire.default_model().id()
 assert provider.default_fast_model() or { panic('fast') }.id==wire.default_fast().id()
 assert provider.recommended_models().len==1
 assert provider.is_authenticated()
 assert provider.fast_mode_confirmation() or { panic('confirmation') }.message.contains('Priority')
}
fn test_reasoning_defaults_excludes_none_and_clears_unsupported() {
 model:=wire.Model{kind:.five_point_two}
 levels:=supported_thinking_effort_levels(&model)
 assert levels.map(it.value)==['low','medium','high','xhigh']
 assert levels[1].is_default
 normalized:=normalize_open_ai_response_thinking_effort(completion.LanguageModelRequest{thinking_effort:'none',thinking_allowed:true},&model)
 assert normalized.thinking_effort==none
 valid:=normalize_open_ai_response_thinking_effort(completion.LanguageModelRequest{thinking_effort:'high'},&model)
 assert valid.thinking_effort==?string('high')
 custom:=wire.Model{kind:.custom,custom:wire.CustomModel{name:'custom',reasoning_effort:.none,supports_chat_completions:false}}
 assert !supports_selectable_thinking_effort(&custom)
 assert supported_thinking_effort_levels(&custom).len==0
}
fn test_chat_response_routing_and_speed_filtering() {
 mut host:=TestHost{}
 provider:=make_provider(Settings{available_models:[AvailableModel{name:'chat',max_tokens:2048}]},mut host)
 chat:=language_model(&wire.Model{kind:.custom,custom:wire.CustomModel{name:'chat',max_tokens:2048}})
 chat_stream:=provider.stream_completion(&chat,completion.LanguageModelRequest{speed:.fast},mut host) or { panic(err) }
 assert chat_stream.native.get().id==6
 assert host.chats.len==1
 assert host.chats[0].service_tier==none
 model:=language_model(&wire.Model{kind:.five_point_six_sol})
 response_stream:=provider.stream_completion(&model,completion.LanguageModelRequest{thinking_allowed:true,thinking_effort:'invalid',speed:.fast},mut host) or { panic(err) }
 assert response_stream.native.get().id==7
 assert host.responses.len==1
 assert host.responses[0].service_tier==?completion.ServiceTier(.priority)
 reasoning:=host.responses[0].reasoning or { panic('reasoning') }
 assert reasoning.effort==completion_effort(default_thinking_reasoning_effort(&wire.Model{kind:.five_point_six_sol})) or { panic('default') }
 assert host.modes==[true,true]
}
fn test_counting_compaction_usage_and_unsupported_models() {
 mut host:=TestHost{}
 provider:=make_provider(Settings{available_models:[AvailableModel{name:'chat',max_tokens:2048}]},mut host)
 legacy:=language_model(&wire.Model{kind:.custom,custom:wire.CustomModel{name:'chat',max_tokens:2048}})
 absent:=provider.count_input_tokens(&legacy,completion.LanguageModelRequest{},mut host) or { panic(err) }
 assert absent.count==none
 model:=language_model(&wire.Model{kind:.five_point_six_sol})
 count:=provider.count_input_tokens(&model,completion.LanguageModelRequest{},mut host) or { panic(err) }
 assert count.count==?u64(19)
 result:=provider.compact(&model,completion.LanguageModelRequest{},mut host) or { panic(err) }
 assert result.usage.input_tokens==15 && result.usage.cache_read_input_tokens==5 && result.usage.output_tokens==4
 assert result.context.provider_id==provider_id
 provider.compact(&legacy,completion.LanguageModelRequest{},mut host) or { assert err.msg().contains('does not support explicit compaction') }
 assert host.modes==[false,false]
}
