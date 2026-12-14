// SPDX-License-Identifier: GPL-3.0-or-later
module predictionopenaiclient

import json2
import modules.llm.providers.openaiclient as wire

pub fn new_plain(mut host Host) !PlainOpenAiClient {
 http:=host.new_http_client()!
 env_name:='OPENAI_API_KEY'
 key:=host.environment(&env_name) or { return error('OPENAI_API_KEY environment variable not set') }
 return PlainOpenAiClient{http_client:http,api_key:key}
}
fn request(model &string,max_tokens u64,messages []wire.RequestMessage) wire.Request {
 return wire.Request{model:model.clone(),messages:messages,stream:false,max_completion_tokens:max_tokens}
}
pub fn (client &PlainOpenAiClient) generate(model &string,max_tokens u64,messages []wire.RequestMessage,mut host Host) !wire.Response {
 return host.non_streaming(client.http_client.get(),&api_url,&client.api_key,request(model,max_tokens,messages))
}
pub fn column_count() int { return 4 }
pub fn (row &CacheRow) bind(statement &Resource,start_index int,mut host Host) !int {
 mut next:=host.bind_text(statement,start_index,row.request_hash.clone())!
 next=host.bind_text(statement,next,clone_optional(row.request))!
 next=host.bind_text(statement,next,clone_optional(row.response))!
 return host.bind_text(statement,next,clone_optional(row.batch_id))
}
fn clone_optional(value ?string) ?string { if text:=value { return text.clone() };return none }
pub fn new_batch(cache_path &string,mut host Host) !BatchingOpenAiClient {
 http:=host.new_http_client()!
 env_name:='OPENAI_API_KEY'
 key:=host.environment(&env_name) or { return error('OPENAI_API_KEY environment variable not set') }
 connection:=host.open_database(cache_path)!
 parameters:=[]?string{}
 host.execute(connection.get(),&create_cache_sql,&parameters)!
 return BatchingOpenAiClient{connection:connection,http_client:http,api_key:key}
}
pub fn (client &BatchingOpenAiClient) lookup(model &string,max_tokens u64,messages &[]wire.RequestMessage,seed ?u64,mut host Host) !OptionalResponse {
 hash:=request_hash(model,max_tokens,messages,seed)
 mut mutex:=unsafe { client.mutex.ptr };mutex.lock();defer { mutex.unlock() }
 parameters:=[?string(hash)]
 rows:=host.select(client.connection.get(),&lookup_sql,&parameters)!
 if rows.len==0 || rows[0].values.len==0 { return OptionalResponse{} }
 text:=rows[0].values[0] or { return OptionalResponse{} }
 value:=wire.json_value(&text) or { return OptionalResponse{} }
 response:=wire.parse_response(&value) or { return OptionalResponse{} }
 return OptionalResponse{values:[response]}
}
pub fn (client &BatchingOpenAiClient) mark_for_batch(model &string,max_tokens u64,messages &[]wire.RequestMessage,seed ?u64,mut host Host) ! {
 hash:=request_hash(model,max_tokens,messages,seed)
 mut serializable:=[]SerializableMessage{}
 for message in *messages { serializable<<SerializableMessage{role:message_role_to_string(&message),content:message_content_to_string(&message)} }
 serialized:=json2.encode(SerializableRequest{model:model.clone(),max_tokens:max_tokens,messages:serializable})
 row:=CacheRow{request_hash:hash,request:serialized}
 parameters:=[?string(row.request_hash.clone()),clone_optional(row.request),clone_optional(row.response),clone_optional(row.batch_id)]
 mut mutex:=unsafe { client.mutex.ptr };mutex.lock();defer { mutex.unlock() }
 host.execute(client.connection.get(),&insert_sql,&parameters)!
}
pub fn (client &BatchingOpenAiClient) generate(model &string,max_tokens u64,messages []wire.RequestMessage,seed ?u64,cache_only bool,mut host Host) !OptionalResponse {
 response:=client.lookup(model,max_tokens,&messages,seed,mut host)!
 if response.values.len>0 { return response }
 if !cache_only { client.mark_for_batch(model,max_tokens,&messages,seed,mut host)! }
 return OptionalResponse{}
}
pub fn (client &BatchingOpenAiClient) sync_batches(mut host Host) ! {
 _=client.upload_pending_requests(mut host)!
 client.download_finished_batches(mut host)!
}
pub fn (client &BatchingOpenAiClient) pending_batch_count(mut host Host) !u64 {
 mut mutex:=unsafe { client.mutex.ptr };mutex.lock();defer { mutex.unlock() }
 parameters:=[]?string{}
 rows:=host.select(client.connection.get(),&pending_count_sql,&parameters)!
 if rows.len==0 || rows[0].values.len==0 { return 0 }
 value:=rows[0].values[0] or { return 0 }
 return u64(value.int())
}
pub fn message_role_to_string(message &wire.RequestMessage) string { return message.role.str() }
pub fn message_content_to_string(message &wire.RequestMessage) string { if content:=message.content { return content_to_string(&content) };return '' }
pub fn content_to_string(content &wire.MessageContent) string {
 if !content.multipart { return content.text.clone() }
 mut parts:=[]string{}
 for part in content.parts { if part.kind==.text { parts<<part.text.clone() } }
 return parts.join('\n')
}
pub fn plain(mut host Host) !OpenAiClient { return new_plain(mut host)! }
pub fn batch(path &string,mut host Host) !OpenAiClient { return new_batch(path,mut host)! }
pub fn dummy() OpenAiClient { return Dummy{} }
pub fn (client &OpenAiClient) generate(model &string,max_tokens u64,messages []wire.RequestMessage,seed ?u64,cache_only bool,mut host Host) !OptionalResponse {
 match client {
  PlainOpenAiClient { return OptionalResponse{values:[client.generate(model,max_tokens,messages,mut host)!]} }
  BatchingOpenAiClient { return client.generate(model,max_tokens,messages,seed,cache_only,mut host) }
  Dummy { panic('Dummy OpenAI client is not expected to be used') }
 }
}
pub fn (client &OpenAiClient) sync_batches(mut host Host) ! { match client { PlainOpenAiClient {} BatchingOpenAiClient { client.sync_batches(mut host)! } Dummy { panic('Dummy OpenAI client is not expected to be used') } } }
pub fn (client &OpenAiClient) pending_batch_count(mut host Host) !u64 { return match client { PlainOpenAiClient {u64(0)} BatchingOpenAiClient {client.pending_batch_count(mut host)!} Dummy {panic('Dummy OpenAI client is not expected to be used')} } }
pub fn (client &OpenAiClient) import_batches(ids &[]string,mut host Host) ! { match client { PlainOpenAiClient {return error('Import batches is only supported with batching client')} BatchingOpenAiClient {client.import_batches(ids,mut host)!} Dummy {panic('Dummy OpenAI client is not expected to be used')} } }
