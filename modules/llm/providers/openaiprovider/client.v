// SPDX-License-Identifier: GPL-3.0-or-later
module openaiprovider

import modules.llm.providers.openaicompletion as completion
import sync.arc

fn (provider &Provider) request_job(limiter arc.Arc[Resource],request WireRequest,kind WireKind) RequestJob {
 snapshot:=provider.state.snapshot()
 return RequestJob{http:provider.http.clone(),limiter:limiter,url:api_url(&snapshot.configuration),key:key_for_snapshot(&snapshot),headers:snapshot.configuration.custom_headers.clone(),request:request,kind:kind}
}
pub fn (provider &Provider) stream_chat_completion(limiter arc.Arc[Resource],request completion.ChatRequest) RequestJob { return provider.request_job(limiter,request,.chat) }
pub fn (provider &Provider) stream_response(limiter arc.Arc[Resource],request completion.ResponseRequest) RequestJob { return provider.request_job(limiter,request,.response) }
pub fn (provider &Provider) compact_response(limiter arc.Arc[Resource],request completion.ResponseRequest) RequestJob { return provider.request_job(limiter,request,.compact) }
pub fn (job RequestJob) run_stream(mut host Host) !Stream {
 permit:=host.acquire(job.limiter.get(),true)!
 key:=job.key or { return error('No API key for OpenAI') }
 match job.request {
  completion.ChatRequest {
   native:=host.start_chat(job.http.get(),&job.url,&key,job.request.clone(),&job.headers)!
   return Stream{native:native,permit:permit}
  }
  completion.ResponseRequest {
   if job.kind!=.response { return error('compact job cannot be streamed') }
   native:=host.start_response(job.http.get(),&job.url,&key,job.request.clone(),&job.headers)!
   return Stream{native:native,permit:permit}
  }
 }
}
pub fn (job RequestJob) run_compact(mut host Host) !CompactedResponse {
 permit:=host.acquire(job.limiter.get(),false)!
 _=permit.get().id
 key:=job.key or { return error('No API key for OpenAI') }
 if job.request is completion.ResponseRequest {
  return host.compact_response(job.http.get(),&job.url,&key,job.request.clone(),&job.headers)
 }
 return error('chat request cannot be compacted')
}
pub fn (provider &Provider) stream_completion(model &LanguageModel,request completion.LanguageModelRequest,mut host Host) !Stream {
 config:=provider.config(model)!
 limiter:=host.limiter_for_model(provider.limiters.get(),&model.id)
 filtered:=filtered_request(request,model)
 if config.uses_responses_api() {
  converted:=response_request(filtered,&config)!
  task:=provider.stream_response(limiter,converted)
  executor:=host.background_executor()
  stream:=task.run_stream(mut host)!
  mapped:=host.map_response(stream.native.clone(),&provider_id)
  return Stream{native:host.stream_in_background(mapped,executor),permit:stream.permit.clone()}
 }
 id:=config.id()
 converted:=completion.into_open_ai(filtered,&id,config.supports_parallel_tool_calls(),config.supports_prompt_cache_key(),config.max_output_tokens(),.max_completion_tokens,none,false)!
 task:=provider.stream_chat_completion(limiter,converted)
 executor:=host.background_executor()
 stream:=task.run_stream(mut host)!
 mapped:=host.map_chat(stream.native.clone())
 return Stream{native:host.stream_in_background(mapped,executor),permit:stream.permit.clone()}
}
pub fn (provider &Provider) count_input_tokens(model &LanguageModel,request completion.LanguageModelRequest,mut host Host) !TokenCount {
 config:=provider.config(model)!
 limiter:=host.limiter_for_model(provider.limiters.get(),&model.id)
 if !config.uses_responses_api() { return TokenCount{} }
 converted:=response_request(request,&config)!
 snapshot:=provider.state.snapshot();url:=api_url(&snapshot.configuration)
 permit:=host.acquire(limiter.get(),false)!
 _=permit.get().id
 key:=key_for_snapshot(&snapshot) or { return error('No API key for OpenAI') }
 return TokenCount{count:host.count_input_tokens(provider.http.get(),&url,&key,converted,&snapshot.configuration.custom_headers)!}
}
pub fn (provider &Provider) compact(model &LanguageModel,request completion.LanguageModelRequest,mut host Host) !CompactionResult {
 config:=provider.config(model)!
 limiter:=host.limiter_for_model(provider.limiters.get(),&model.id)
 if !config.supports_compaction() { return error('this OpenAI model does not support explicit compaction') }
 filtered:=filtered_request(request,model)
 converted:=response_request(filtered,&config)!
 job:=provider.compact_response(limiter,converted)
 response:=job.run_compact(mut host)!
 usage:=completion.token_usage_from_response_usage(&response.usage)
 context:=host.into_compacted_context(response,&provider_id)!
 return CompactionResult{context:context,usage:usage}
}
