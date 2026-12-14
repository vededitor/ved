module vercelgatewayprovider

import sync.arc

fn native_release(_ u64) {}
struct TestHost {
 MissingHost
mut:
 response string
 status int = 200
 sent []HttpRequest
 queued []FetchModelsTask
 auth []AuthenticateTask
 converted []ConvertOptions
 keys []KeySnapshot
 notifications int
}
fn (mut host TestHost) create_api_key(_ &string,_ &string) KeySnapshot { return KeySnapshot{value:'test-key'} }
fn (mut host TestHost) send(_ &Resource,request HttpRequest) !HttpResponse { host.sent<<request;return HttpResponse{status:host.status,body:host.response.clone()} }
fn (mut host TestHost) schedule_fetch(task FetchModelsTask) arc.Arc[Resource] { host.queued<<task;return resource(10,native_release) }
fn (mut host TestHost) schedule_authenticate(task AuthenticateTask) { host.auth<<task }
fn (mut host TestHost) notify() { host.notifications++ }
fn (mut host TestHost) load_key(_ &Resource,_ &string,previous &KeySnapshot) !KeySnapshot { if host.keys.len>0 { return host.keys[0].clone() };return previous.clone() }
fn (mut host TestHost) store_key(_ &Resource,_ &string,key ?string) !KeySnapshot { return KeySnapshot{value:key} }
fn (mut host TestHost) convert(request Request,options ConvertOptions) !ChatRequest { host.converted<<options;return ChatRequest{payload:request.payload.clone()} }
fn (mut host TestHost) acquire_stream(_ &Resource) !arc.Arc[Resource] { return resource(11,native_release) }
fn (mut host TestHost) stream(_ &Resource,_ &string,key &string,_ &[]Header,request ChatRequest) !arc.Arc[Resource] { assert *key=='test-key';assert request.payload=='all request fields';return resource(12,native_release) }
fn make_provider(configuration Settings,mut host TestHost) Provider { return new_provider(resource(1,native_release),resource(2,native_release),configuration,mut host) }

fn test_catalog_order_override_capabilities() {
 mut host:=TestHost{}
 provider:=make_provider(Settings{available_models:[AvailableModel{name:'z',display_name:'Z',max_tokens:9},AvailableModel{name:'openai/gpt-5.3-codex',display_name:'Override',max_tokens:7}]},mut host)
 models:=provider.provided_models()
 assert models.len==2
 assert models[0].name=='Override'
 assert models[0].max_tokens==7
 assert models[1].id=='z'
 assert models[1].tool_choice_none
 assert provider.default_model() or { panic('missing default') }.name=='Override'
 assert provider.default_fast_model()==none
 assert provider.is_authenticated()
 assert provider.id()==provider_id && provider.name()==provider_name
 assert provider.icon()=='AiVercel'
}
fn test_fetch_model_filters_and_metadata() {
 body:='{"data":[{"id":"embed","type":"embedding"},{"id":"a","type":"language","name":"A","context_window":1000,"max_tokens":33,"supported_parameters":["tools","parallel_tool_calls","cache_control"],"architecture":{"input_modalities":["image"]}},{"id":"b","tags":[" VISION ","TOOL-USE"]},{"id":"c","max_tokens":27}]}'
 models:=models_from_json(&body) or { panic(err) }
 assert models.len==3
 assert models[0].max_tokens==1000 && models[0].max_output_tokens==?u64(33)
 assert models[0].capabilities.tools && models[0].capabilities.images
 assert models[0].capabilities.parallel_tool_calls && models[0].capabilities.prompt_cache_key
 assert models[1].max_tokens==128000 && models[1].capabilities.images && models[1].capabilities.tools
 assert models[2].max_tokens==27
 assert models[2].display_name==?string('c')
}
fn test_model_fetch_request_state_and_error() {
 mut host:=TestHost{response:'{"data":[{"id":"new","max_tokens":40}]}' }
 provider:=make_provider(Settings{api_url:'https://example.test/v1',custom_headers:[Header{name:'X-Header',value:'value'}]},mut host)
 provider.refresh_models(mut host)
 assert host.queued.len==1
 task:=host.queued.pop()
 task.run(mut host) or { panic(err) }
 assert host.sent[0].url=='https://example.test/v1/models?include_mappings=true'
 assert host.sent[0].headers[1].value=='Bearer test-key'
 assert host.sent[0].headers[2].name=='X-Header'
 assert provider.provided_models().len==2
 host.status=401;host.response='{"error":"invalid_api_key"}'
 provider.refresh_models(mut host)
 bad:=host.queued.pop()
 bad.run(mut host) or { assert err.msg().contains('starts with vck_') }
 state:=provider.observable_entity() or { panic('state') }
 snapshot:=state.snapshot()
 assert snapshot.last_fetch_error!=none
 assert snapshot.models.len==1
}
fn test_error_formats_and_retry_after() {
 invalid:='not json'
 assert extract_error_message(&invalid)==invalid
 nested:='{"error":{"message":"nested"},"message":"top"}'
 assert extract_error_message(&nested)=='nested'
 plain:='{"error":"plain"}'
 assert extract_error_message(&plain)=='plain'
 top:='{"message":"top"}'
 assert extract_error_message(&top)=='top'
 oidc:='VERCEL_OIDC_TOKEN is an invalid OIDC token'
 assert clean_error_message(&oidc).contains('vck_...')
 error_value:=map_open_ai_error(OpenAiError{http_response:true,status:429,body:'{"message":"wait"}',headers:[Header{name:'Retry-After',value:'23'}]})
 assert error_value.status==429 && error_value.retry_after==?u64(23)
 assert error_value.message=='wait'
}
fn test_authentication_settings_and_completion_ownership() {
 mut host:=TestHost{}
 provider:=make_provider(Settings{},mut host)
 state:=provider.observable_entity() or { panic('state') }
 second:=state.clone()
 assert arc.ptr_eq(&state.owner,&second.owner)
 state.handle_settings_change(Settings{api_url:'https://new.test'},mut host)
 assert host.auth.len==1
 task:=host.auth.pop();task.run(mut host) or { panic(err) }
 assert host.queued.len==1
 model:=provider.default_model() or { panic('model') }
 stream:=provider.stream_completion(&model,Request{payload:'all request fields'},mut host) or { panic(err) }
 assert stream.stream.get().id==12
 assert host.converted[0].model=='openai/gpt-5.3-codex'
 assert host.converted[0].max_tokens_parameter=='max_completion_tokens'
 assert host.converted[0].max_output_tokens==?u64(128000)
 key_task:=provider.set_api_key(none);key_task.run(mut host) or { panic(err) }
 assert !provider.is_authenticated()
 provider.refresh_models(mut host)
 assert state.snapshot().models.len==0
}
