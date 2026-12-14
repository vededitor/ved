module deepseekprovider

import modules.llm.providers.openaicompletion as core
import sync.arc

fn release(_ u64) {}
struct TestHost {
 MissingHost
mut: notifications int polls []SourcePoll sent []Request }
fn (_ &TestHost) create_key(url &string,_ &string) KeySnapshot { return KeySnapshot{key:'key',url:url.clone()} }
fn (_ &TestHost) new_limiters() arc.Arc[Resource] { return resource(3,release) }
fn (_ &TestHost) limiter_for_model(_ &Resource,_ &string) arc.Arc[Resource] { return resource(4,release) }
fn (_ &TestHost) acquire(_ &Resource) !arc.Arc[Resource] { return resource(5,release) }
fn (_ &TestHost) store_key(_ &Resource,url &string,key ?string) !KeySnapshot { return KeySnapshot{key:key,url:url.clone()} }
fn (_ &TestHost) load_key(_ &Resource,url &string,_ &KeySnapshot) !KeySnapshot { return KeySnapshot{key:'loaded',url:url.clone()} }
fn (_ &TestHost) handle_url_change(_ &Resource,url &string,previous &KeySnapshot) KeySnapshot { if url==&previous.url { return previous.clone() };return KeySnapshot{url:url.clone()} }
fn (mut host TestHost) notify() { host.notifications++ }
fn (mut host TestHost) start_stream(_ &Resource,url &string,key &string,request Request,_ &[]Header) !arc.Arc[Resource] { assert *url==default_api_url && *key=='key';host.sent<<request;return resource(6,release) }
fn (mut host TestHost) poll_stream(_ &Resource) SourcePoll { if host.polls.len==0 { return SourcePoll{state:.done} };item:=host.polls[0].clone();host.polls.delete(0);return item }
fn make_provider(configuration Settings,mut host TestHost) Provider { return new_provider(resource(1,release),resource(2,release),configuration,mut host) }
fn result_event(results &[]core.CompletionResult,index int) core.CompletionEvent { return core.completion_result_event_copy(&(*results)[index]) or { panic(err) } }
fn repaired(text &string) !string { if *text=='{"x":' { return '{"x":null}' };_=core.parse_json(text)!;return text.clone() }

fn test_catalog_preserves_insertion_order_and_override_capabilities() {
 mut host:=TestHost{}
 provider:=make_provider(Settings{available_models:[AvailableModel{name:'deepseek-flash',display_name:'Custom Flash',max_tokens:80,max_output_tokens:10},AvailableModel{name:'extra',max_tokens:90}]},mut host)
 models:=provider.provided_models()
 assert models.len==3 && models[0].id=='deepseek-flash' && models[1].id=='deepseek-v4-pro' && models[2].id=='extra'
 assert models[0].name=='Custom Flash' && !models[0].supports_thinking && !models[0].supports_images
 assert models[1].supported_effort_levels.values()[1].is_default
 assert models[1].supports_tools && models[1].supports_streaming_tools && models[1].max_tokens==1000000
 fast:=provider.default_fast_model() or { panic('fast') };assert fast.max_output_tokens==?u64(10)
 normal:=provider.default_model() or { panic('default') };assert normal.id=='deepseek-v4-pro'
 assert provider.id()=='deepseek' && provider.name()=='DeepSeek' && provider.icon()=='AiDeepSeek'
}
fn test_key_tasks_and_settings_url_change() {
 mut host:=TestHost{};provider:=make_provider(Settings{},mut host)
 assert provider.is_authenticated()
 provider.set_api_key(none).run(mut host) or { panic(err) }
 assert !provider.is_authenticated()
 provider.authenticate().run(mut host) or { panic(err) }
 assert provider.is_authenticated() && host.notifications==2
 view:=provider.settings_view() or { panic('view') };assert view.env_var_name=='DEEPSEEK_API_KEY' && !view.from_environment
 state:=provider.observable_entity() or { panic('state') };state.handle_settings_change(Settings{api_url:'https://custom.invalid'},mut host)
 assert !provider.is_authenticated() && host.notifications==3
}
fn test_request_whitespace_images_and_reasoning_controls() {
 model:=Model{kind:.v4_1_flash}
 request:=core.LanguageModelRequest{thinking_allowed:true,thinking_effort:'max',temperature:0.4,max_output_tokens:100,messages:[core.LanguageModelRequestMessage{role:.user,content:[core.Content{text:'\u2003'},core.Content{text:'Describe'},core.Content{kind:.image,image_source:'aGVsbG8='}]},core.LanguageModelRequestMessage{role:.assistant,content:[core.Content{kind:.thinking,text:'plan'},core.Content{kind:.thinking,text:' more'},core.Content{text:'answer'}]}]}
 converted:=into_deepseek(request,&model,80) or { panic(err) }
 assert converted.messages.len==2 && !converted.messages[0].plain_content
 parts:=core.chat_message_copy_content_parts(&converted.messages[0]);assert parts.len==2 && parts[1].image_url=='data:image/png;base64,aGVsbG8='
 assert converted.messages[1].reasoning_content or { panic('reason') }=='plan more'
 assert converted.temperature==none && converted.reasoning_effort==?ReasoningEffort(.max) && converted.max_tokens==?u64(80)
 disabled:=into_deepseek(core.LanguageModelRequest{temperature:0.4,thinking_effort:'high'},&model,none) or { panic(err) }
 assert disabled.temperature==?f32(0.4) && disabled.reasoning_effort==none
 assert disabled.thinking or { panic('thinking') }.kind==.disabled
 custom:=Model{kind:.custom,name:'custom'};assert deepseek_thinking(&custom,true)==none
 assert into_deepseek_reasoning_effort('unknown')==none
}
fn test_tool_conversion_filtering_and_custom_rejection() {
 model:=Model{kind:.v4_pro}
 tool:=core.ToolUse{id:'t1',name:core.shared_text('run'),input:core.JsonValue{json_text:'{"x":1}'}}
 request:=core.LanguageModelRequest{tool_choice:.any,tools:[core.RequestTool{name:'run',description:'Run',input_schema:core.JsonValue{json_text:'{"type":"object"}'}}],messages:[core.LanguageModelRequestMessage{role:.assistant,content:[core.Content{kind:.thinking,text:'plan'},core.Content{kind:.tool_use,tool_use:tool}]},core.LanguageModelRequestMessage{role:.user,content:[core.Content{kind:.tool_result,tool_result:core.ToolResult{tool_use_id:'t1',content:[core.ContentPart{text:'result'},core.ContentPart{kind:.image,image_source:'image'}]}}]}]}
 converted:=into_deepseek(request,&model,none) or { panic(err) }
 assert converted.messages[0].content==none
 assert converted.messages[0].tool_calls.len==1 && converted.messages[0].reasoning_content==?string('plan')
 result:=core.chat_message_copy_content_parts(&converted.messages[1]);assert result.len==1 && result[0].text=='result'
 assert converted.tool_choice==?ToolChoice(.required) && converted.tools[0].description==?string('Run')
 into_deepseek(core.LanguageModelRequest{tools:[core.RequestTool{kind:.custom,name:'raw'}]},&model,none) or { assert err.msg()=='DeepSeek does not support custom tools';return }
 assert false
}
fn test_mapper_partial_tool_final_usage_and_parse_failure() {
 mut mapper:=new_mapper_with_adapters(core.CompletionAdapters{fix_streamed_json:repaired})
 first:=mapper.map_event(StreamResponse{choices:[StreamChoice{delta:StreamDelta{content:'text',reasoning_content:'',tool_calls:[ToolCallChunk{index:0,id:'t1',function:FunctionChunk{name:'run',arguments:'{"x":'}}]}}]})
 assert first.len==3 && result_event(&first,0).kind==.text && result_event(&first,1).kind==.thinking
 partial:=result_event(&first,2);use:=core.completion_event_tool_copy(&partial) or { panic(err) };assert !use.is_input_complete && use.raw_input=='{"x":'
 final_events:=mapper.map_event(StreamResponse{choices:[StreamChoice{delta:StreamDelta{tool_calls:[ToolCallChunk{index:0,function:FunctionChunk{arguments:'1}'}}]},finish_reason:'tool_calls'}],usage:Usage{prompt_tokens:5,completion_tokens:2}})
 assert final_events.len==4 && result_event(&final_events,1).usage.input_tokens==5
 completed:=result_event(&final_events,2);complete:=core.completion_event_tool_copy(&completed) or { panic(err) };assert complete.is_input_complete && complete.input.json_text=='{"x":1}'
 assert result_event(&final_events,3).stop_reason.kind==.tool_use && mapper.tool_calls_by_index.len==0
 failures:=mapper.map_event(StreamResponse{choices:[StreamChoice{delta:StreamDelta{tool_calls:[ToolCallChunk{index:4,id:'bad',function:FunctionChunk{name:'run',arguments:'broken'}}]},finish_reason:'tool_calls'}]})
 assert failures.len==2 && result_event(&failures,0).kind==.tool_use_json_parse_error
 empty:=mapper.map_event(StreamResponse{});assert empty[0].error_value!=none
}
fn test_lazy_stream_pending_error_and_request_snapshot() {
 mut host:=TestHost{polls:[SourcePoll{state:.pending},SourcePoll{state:.ready,event:StreamResponse{choices:[StreamChoice{delta:StreamDelta{content:'hello'},finish_reason:'stop'}]}},SourcePoll{state:.ready,error_value:core.CompletionError{message:'wire failed'}}]}
 provider:=make_provider(Settings{},mut host)
 job:=provider.stream_deepseek_request(Request{model:'deepseek-flash'},resource(7,release))
 mut stream:=job.run(mut host) or { panic(err) }
 assert host.sent.len==1
 assert stream.poll(mut host).state==.pending
 first:=stream.poll(mut host);assert first.state==.ready
 second:=stream.poll(mut host);assert second.state==.ready
 third:=stream.poll(mut host);result:=poll_result_copy(&third);assert result.error_value!=none
 assert stream.poll(mut host).state==.done
 assert stream.poll(mut host).state==.done
}

fn poll_result_copy(poll &core.CompletionPoll) core.CompletionResult { return owned_option(poll.result) or { panic('result') } }
