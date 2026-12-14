// SPDX-License-Identifier: GPL-3.0-or-later
module vercelgatewayprovider

import json2
import net.urllib
import strconv

pub fn map_open_ai_error(failure OpenAiError) CompletionError {
 if !failure.http_response { return CompletionError{kind:.other,message:failure.message.clone()} }
 mut retry:=?u64(none)
 for header in failure.headers {
  if header.name.to_lower()=='retry-after' {
   if header.value.trim_space()==header.value { if value:=strconv.parse_uint(header.value,10,64) { retry=value } }
   break
  }
 }
 return CompletionError{kind:.http_status,status:failure.status,message:extract_error_message(&failure.body),retry_after:retry}
}
pub fn extract_error_message(body &string) string {
 value:=json2.parse(*body,strict:true) or { return body.clone() }
 if value !is map[string]json2.Any { return clean_error_message(body) }
 fields:=value.as_map()
 mut message:=body.clone()
 if error_value:=fields['error'] {
  if error_value is string { message=error_value.clone() }
  else if error_value is map[string]json2.Any {
   error_fields:=error_value.as_map()
   if nested:=error_fields['message'] { if nested is string { message=nested.clone() } }
  }
 }
 if message==*body {
  if top:=fields['message'] { if top is string { message=top.clone() } }
 }
 return clean_error_message(&message)
}
pub fn clean_error_message(message &string) string {
 lower:=message.to_lower()
 if lower.contains('vercel_oidc_token') && lower.contains('oidc token') {
  return 'Authentication failed for Vercel AI Gateway. Use a Vercel AI Gateway key (vck_...).\nCreate or manage keys in Vercel AI Gateway console.\nIf this persists, regenerate the key and update it in Vercel AI Gateway provider settings in Zed.'
 }
 if lower.contains('invalid api key') || lower.contains('invalid_api_key') {
  return 'Authentication failed for Vercel AI Gateway. Check that your Vercel AI Gateway key starts with vck_ and is active.'
 }
 return message.clone()
}
pub fn has_tag(tags &[]string, expected &string) bool {
 for tag in *tags { if tag.trim_space().to_lower()==expected.to_lower() { return true } }
 return false
}
struct ApiArchitecture { input_modalities []string }
struct ApiModel {
 id string @[required]
 name ?string
 context_window ?u64
 max_tokens ?u64
 kind ?string @[json:'type']
 supported_parameters []string
 tags []string
 architecture ?ApiArchitecture
}
struct ModelsResponse { data []ApiModel @[required] }
pub fn models_from_json(body &string) ![]AvailableModel {
 response:=json2.decode[ModelsResponse](*body,strict:true) or { return CompletionError{kind:.deserialize,message:err.msg()} }
 tool_use_tag:='tool-use';tools_tag:='tools';vision_tag:='vision';image_tag:='image-input'
 mut models:=[]AvailableModel{}
 for model in response.data {
  if kind:=model.kind { if kind!='language' { continue } }
  supports_tools:='tools' in model.supported_parameters || has_tag(&model.tags,&tool_use_tag) || has_tag(&model.tags,&tools_tag)
  mut supports_images:=has_tag(&model.tags,&vision_tag) || has_tag(&model.tags,&image_tag)
  if architecture:=model.architecture { supports_images=supports_images || 'image' in architecture.input_modalities }
  models<<AvailableModel{name:model.id.clone(),display_name:if name:=model.name { name.clone() } else { model.id.clone() },max_tokens:model.context_window or { model.max_tokens or { u64(128000) } },max_output_tokens:model.max_tokens,capabilities:Capabilities{tools:supports_tools,images:supports_images,parallel_tool_calls:'parallel_tool_calls' in model.supported_parameters,prompt_cache_key:'prompt_cache_key' in model.supported_parameters || 'cache_control' in model.supported_parameters}}
 }
 return models
}
pub fn list_models(http &Resource, url &string, key ?string, extra_headers &[]Header, mut host Host) ![]AvailableModel {
 uri:='${*url}/models?include_mappings=true'
 parsed:=urllib.parse(uri) or { return CompletionError{kind:.build_request,message:err.msg()} }
 mut headers:=[Header{name:'Accept',value:'application/json'}]
 if api_key:=key { headers<<Header{name:'Authorization',value:'Bearer ${api_key}'} }
 headers<<extra_headers.clone()
 for header in headers { if header.name.contains('\n') || header.name.contains('\r') || header.value.contains('\n') || header.value.contains('\r') { return CompletionError{kind:.build_request,message:'Invalid HTTP header'} } }
 response:=host.send(http,HttpRequest{method:'GET',url:uri,headers:headers}) or {
  return CompletionError{kind:.http_send,message:err.msg(),host:if parsed.host.len>0 { parsed.hostname() } else { url.clone() }}
 }
 body:=host.read_response_body(&response) or { return CompletionError{kind:.read_response,message:err.msg()} }
 if response.status<200 || response.status>=300 { return CompletionError{kind:.http_status,status:response.status,message:extract_error_message(&body)} }
 return models_from_json(&body)
}
