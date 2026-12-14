// SPDX-License-Identifier: GPL-3.0-or-later
module opencodeapi

import json2
import sync.arc
import modules.agent.opencodecompletion as completion

// Dynamically discovered OpenCode models use their advertised protocol
// and capabilities. Streaming preserves ownership of the response body.
pub const opencode_api_url='https://opencode.ai/zen'
pub type ApiProtocol = completion.ApiProtocol
pub type ReasoningEffort = completion.ReasoningEffort
pub enum OpenCodeSubscription {zen go}
pub fn (subscription OpenCodeSubscription) display_name() string{return if subscription==.zen{'Zen'}else{'Go'}}
pub fn (subscription OpenCodeSubscription) id_prefix() string{return if subscription==.zen{'zen'}else{'go'}}
pub fn (subscription OpenCodeSubscription) api_path_suffix() string{return if subscription==.zen{''}else{'/go'}}
pub struct Model implements IClone {
pub:
 name string
 display_name_value ?string
 max_tokens u64
 max_output_tokens_value ?u64
 protocol_value ApiProtocol
 reasoning_effort_levels ?[]ReasoningEffort
 custom_model_api_url_value ?string
 interleaved_reasoning_value bool
}
pub fn (model &'a Model) id['a]() &'a string{return &model.name}
pub fn (model &Model) display_name() string{return model.display_name_value.clone() or {model.name.clone()}}
pub fn (model &Model) protocol() ApiProtocol{return model.protocol_value}
pub fn (model &Model) interleaved_reasoning() bool{return model.interleaved_reasoning_value}
pub fn (model &Model) max_token_count() u64{return model.max_tokens}
pub fn (model &Model) max_output_tokens() ?u64{return model.max_output_tokens_value}
pub fn (model &Model) supports_tools() bool{return true}
pub fn (model &Model) supported_reasoning_effort_levels() ?[]ReasoningEffort{return model.reasoning_effort_levels.clone()}
pub fn (model &Model) custom_model_api_url() ?string{return model.custom_model_api_url_value.clone()}

pub struct GenerateContentRequest {pub: model_id string; payload json2.Any}
pub struct HttpRequest {pub: url string; headers map[string]string; body string}
pub interface BodyStream {mut: next_line() !?string; read_to_end() !string}
pub struct Response {pub: status int; body BodyStream}
pub interface HttpClient {send(HttpRequest) !Response}
pub struct StreamEvent {pub: response ?json2.Any; error_message ?string}
pub struct ContentStream {mut: body BodyStream}
pub fn (mut stream ContentStream) next() ?StreamEvent{
 for {
  raw:=stream.body.next_line() or {return StreamEvent{error_message:'OpenCode: error reading API response: ${err.msg()}'}}
  line:=raw or {return none}
  if !line.starts_with('data: '){continue}
  payload:=line[6..].clone()
  value:=json2.raw_decode(payload) or {return StreamEvent{error_message:'OpenCode: error deserializing response: ${err.msg()}'}}
  return StreamEvent{response:value}
 }
 return none
}
// Streams Google generate-content responses through OpenCode. The host
// transports the explicit request, retaining the owning body until dropped.
pub fn stream_generate_content(client &HttpClient,api_url &string,api_key &string,request GenerateContentRequest,extra_headers &map[string]string) !ContentStream{
 mut headers:=extra_headers.clone()
 headers['Content-Type']='application/json'
 headers['Authorization']='Bearer ${api_key.trim_space()}'
 uri:='${*api_url}/v1/models/${request.model_id}:streamGenerateContent?alt=sse'
 response:=client.send(HttpRequest{url:uri,headers:headers,body:json2.encode(request.payload)})!
 mut body:=response.body
 if response.status<200||response.status>=300{
  message:=body.read_to_end()!
  return error('error during streamGenerateContent via OpenCode, status code: ${response.status}, body: ${message}')
 }
 return ContentStream{body:body}
}
