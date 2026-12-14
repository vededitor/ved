// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekprovider

import modules.llm.providers.openaicompletion as core
import sync.arc

pub fn (provider &Provider) stream_deepseek_request(request Request,limiter arc.Arc[Resource]) RequestJob {
 snapshot:=provider.state.snapshot()
 return RequestJob{http:provider.http.clone(),limiter:limiter,url:api_url(&snapshot.configuration),key:key_for_snapshot(&snapshot),headers:snapshot.configuration.custom_headers.clone(),request:request}
}
pub fn (job RequestJob) run(mut host Host) !MappedStream {
 permit:=host.acquire(job.limiter.get())!
 key:=job.key or { return error('No API key for DeepSeek') }
 source:=host.start_stream(job.http.get(),&job.url,&key,job.request.clone(),&job.headers)!
 return new_mapper().map_stream(source,permit)
}
pub fn (provider &Provider) stream_completion(model &LanguageModel,request core.LanguageModelRequest,mut host Host) !Stream {
 configuration:=provider.config(model)!
 limiter:=host.limiter_for_model(provider.limiters.get(),&model.id)
 converted:=into_deepseek(request,&configuration,configuration.output_limit())!
 job:=provider.stream_deepseek_request(converted,limiter)
 executor:=host.background_executor()
 stream:=job.run(mut host)!
 return Stream{native:host.stream_in_background(stream,executor)}
}
