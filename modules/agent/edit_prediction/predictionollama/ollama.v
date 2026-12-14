// SPDX-License-Identifier: GPL-3.0-or-later
module predictionollama

import json2
import sync.arc

pub struct OllamaGenerateOptions {
pub:
 num_predict ?u32
 temperature ?f32
 stop ?[]string
}
pub struct OllamaGenerateRequest {
pub:
 model string
 prompt string
 raw bool
 stream bool
 options ?OllamaGenerateOptions
}
pub struct OllamaGenerateResponse {pub: created_at string; response string}
pub struct Settings {pub: model string; api_url string; max_output_tokens u32}
pub struct HttpResponse {pub: status int; body string}
pub interface HttpClient {
 get_models(&string) ![]string
 post_json(string,string) !HttpResponse
}
pub interface PromptFormats {
 known_completion_format(&string) bool
}
pub interface Logger {debug(string)}
// Fetch directly from the server, independent of the assistant provider.
// Only FIM models with a known completion prompt format are usable.
pub fn fetch_models_from_server(http arc.Arc[HttpClient],api_url &string,formats &PromptFormats) ![]string{
 models:=http.get().get_models(api_url)!
 mut result:=[]string{}
 for i in 0 .. models.len{
  if formats.known_completion_format(&models[i]){result<<models[i].clone()}
 }
 result.sort()
 return result
}
pub fn request_body(value &OllamaGenerateRequest) string{
 mut body:=map[string]json2.Any{}
 body['model']=json2.Any(value.model.clone())
 body['prompt']=json2.Any(value.prompt.clone())
 body['raw']=json2.Any(value.raw)
 body['stream']=json2.Any(value.stream)
 if options:=value.options{
  mut fields:=map[string]json2.Any{}
  if count:=options.num_predict{fields['num_predict']=json2.Any(i64(count))}
  if temperature:=options.temperature{fields['temperature']=json2.Any(f64(temperature))}
  if stop:=options.stop{
   mut tokens:=[]json2.Any{}
   for i in 0 .. stop.len{tokens<<json2.Any(stop[i].clone())}
   fields['stop']=json2.Any(tokens)
  }
  body['options']=json2.Any(fields)
 }
 return json2.encode(body)
}
pub fn make_request(settings Settings,prompt string,stop_tokens []string,http arc.Arc[HttpClient],logger &Logger) !OllamaGenerateResponse{
 request:=OllamaGenerateRequest{model:settings.model,prompt:prompt,raw:true,stream:false,options:OllamaGenerateOptions{num_predict:settings.max_output_tokens,temperature:f32(0.2),stop:stop_tokens}}
 response:=http.get().post_json('${settings.api_url}/api/generate',request_body(&request))!
 logger.debug('Ollama: Response status: ${response.status}')
 if response.status<200||response.status>=300{return error('Ollama API error: ${response.status} - ${response.body}')}
 return json2.decode[OllamaGenerateResponse](response.body) or {return error('Failed to parse Ollama response: ${err.msg()}')}
}
