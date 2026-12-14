module predictionopenaiclient

import json2
import modules.llm.providers.openaiclient as wire
import sync.arc

fn native_release(_ u64) {}
struct TestHost {
 MissingHost
mut:
 cache map[string]CacheRow
 backup map[string]CacheRow
 result []BatchResult
 status BatchStatus=BatchStatus{id:'batch-1',status:'completed',output_file_id:'file-output'}
 uploaded string
 created int
 bound []?string
 requested []wire.Request
 statements []string
 fail_update bool
 missing_key bool
}
fn (mut host TestHost) new_http_client() !arc.Arc[Resource] { return resource(1,native_release) }
fn (mut host TestHost) environment(_ &string) ?string { if host.missing_key { return none };return 'key' }
fn (mut host TestHost) open_database(_ &string) !arc.Arc[Resource] { return resource(2,native_release) }
fn text_at(values &[]?string,index int) string { return (*values)[index] or { '' } }
fn (mut host TestHost) execute(_ &Resource,query &string,params &[]?string) ! {
 host.statements<<query.clone()
 if *query==create_cache_sql { return }
 if *query==insert_sql {
  key:=text_at(params,0)
  if key !in host.cache { host.cache[key]=CacheRow{request_hash:key.clone(),request:clone_optional((*params)[1]),response:clone_optional((*params)[2]),batch_id:clone_optional((*params)[3])} }
 } else if *query==upload_sql {
  key:=text_at(params,1);previous:=host.cache[key].clone()
  host.cache[key]=CacheRow{request_hash:key.clone(),request:clone_optional(previous.request),response:clone_optional(previous.response),batch_id:clone_optional((*params)[0])}
 } else if *query==import_sql {
  if host.fail_update { return error('write failed') }
  key:=text_at(params,0);previous:=host.cache[key].clone()
  host.cache[key]=CacheRow{request_hash:key.clone(),request:clone_optional(previous.request),response:clone_optional((*params)[2]),batch_id:clone_optional((*params)[3])}
 } else if *query==download_sql {
  if host.fail_update { return error('write failed') }
  key:=text_at(params,1)
  if key in host.cache { previous:=host.cache[key].clone();host.cache[key]=CacheRow{request_hash:key.clone(),request:clone_optional(previous.request),response:clone_optional((*params)[0]),batch_id:clone_optional(previous.batch_id)} }
 } else { return error('unexpected SQL') }
}
fn (mut host TestHost) select(_ &Resource,query &string,params &[]?string) ![]Row {
 mut result:=[]Row{}
 if *query==lookup_sql {
  key:=text_at(params,0)
  if row:=host.cache[key] { if response:=row.response { result<<Row{values:[?string(response.clone())]} } }
 } else if *query==pending_count_sql {
  mut count:=0;for _,row in host.cache { if row.batch_id!=none && row.response==none { count++ } };result<<Row{values:[?string(count.str())]}
 } else if *query==pending_ids_sql {
  mut ids:=map[string]bool{}
  for _,row in host.cache { if row.response==none { if id:=row.batch_id { ids[id]=true } } }
  for id,_ in ids { result<<Row{values:[?string(id.clone())]} }
 } else if *query==pending_requests_sql {
  assert text_at(params,0)=='16000'
  for _,row in host.cache {
   if row.batch_id==none && row.response==none { result<<Row{values:[?string(row.request_hash.clone()),clone_optional(row.request)]} }
   if result.len==16000 { break }
  }
 } else { return error('unexpected select') }
 return result
}
fn (mut host TestHost) begin_savepoint(_ &Resource,name &string) ! { host.backup=host.cache.clone();host.statements<<'begin ${*name}' }
fn (mut host TestHost) release_savepoint(_ &Resource,name &string) ! { host.statements<<'release ${*name}' }
fn (mut host TestHost) rollback_savepoint(_ &Resource,name &string) ! { host.cache=host.backup.clone();host.statements<<'rollback ${*name}' }
fn (mut host TestHost) bind_text(_ &Resource,index int,value ?string) !int { host.bound<<value;return index+1 }
fn (mut host TestHost) retrieve_batch(_ &Resource,_ &string,_ &string,_ &string) !BatchStatus { return host.status.clone() }
fn (mut host TestHost) download_file(_ &Resource,_ &string,_ &string,_ &string) !string { return 'output' }
fn (mut host TestHost) parse_output(_ &string) ![]BatchResult { return host.result.clone() }
fn (mut host TestHost) batch_item_line(custom_id string,request wire.Request) !string { host.requested<<request.clone();body:=request.encode_json()!;return '{"custom_id":${json2.encode(custom_id)},"body":${body}}' }
fn (mut host TestHost) upload_file(_ &Resource,_ &string,_ &string,filename &string,bytes []u8) !string { assert *filename=='batch_123.jsonl';host.uploaded=bytes.bytestr();return 'file-input' }
fn (mut host TestHost) create_batch(_ &Resource,_ &string,_ &string,file_id string) !BatchStatus { assert file_id=='file-input';host.created++;return BatchStatus{id:'batch-${host.created}'} }
fn (mut host TestHost) now_timestamp() i64 { return 123 }
fn message(role wire.MessageRole,text string) wire.RequestMessage { return wire.RequestMessage{role:role,content:wire.MessageContent{multipart:false,text:text}} }
fn make_batch(mut host TestHost) BatchingOpenAiClient { path:='cache.db';return new_batch(&path,mut host) or { panic(err) } }
fn response_json() string { return '{"id":"r","object":"chat.completion","created":1,"model":"test","choices":[],"usage":{}}' }

fn test_content_roles_siphash_and_seed() {
 content:=wire.MessageContent{parts:[wire.MessagePart{text:'one'},wire.MessagePart{kind:.image,image_url:wire.ImageUrl{url:'data:image/png;base64,...'}},wire.MessagePart{text:'two'}]}
 assert content_to_string(&content)=='one\ntwo'
 empty:=[]u8{}
 assert siphash13(&empty)==u64(0xd1fba762150c532c)
 model:='m';first:=[message(.user,'hello')];second:=[message(.assistant,'hello')]
 assert request_hash(&model,12,&first,none)==request_hash(&model,12,&second,none)
 assert request_hash(&model,12,&first,none)!=request_hash(&model,12,&first,0)
 assert request_hash(&model,12,&first,0)!=request_hash(&model,12,&first,1)
 assert request_hash(&model,12,&first,none).len==16
 tool_message:=message(.tool,'');assert message_role_to_string(&tool_message)=='tool'
}
fn test_cache_mark_lookup_and_cache_only() {
 mut host:=TestHost{};client:=make_batch(mut host);model:='m';messages:=[message(.user,'hello')]
 miss:=client.generate(&model,12,messages.clone(),none,true,mut host) or { panic(err) }
 assert miss.value()==none && host.cache.len==0
 client.mark_for_batch(&model,12,&messages,none,mut host) or { panic(err) }
 assert host.cache.len==1
 client.mark_for_batch(&model,12,&messages,none,mut host) or { panic(err) }
 assert host.cache.len==1
 hash:=request_hash(&model,12,&messages,none)
 saved:=host.cache[hash].request or { panic('request') }
 decoded:=json2.decode[SerializableRequest](saved,strict:true) or { panic(err) }
 assert decoded.messages[0].role=='user' && decoded.messages[0].content=='hello'
 host.cache[hash]=CacheRow{request_hash:hash.clone(),response:response_json()}
 found:=client.lookup(&model,12,&messages,none,mut host) or { panic(err) }
 assert found.value() or { panic('response') }.id=='r'
 host.cache[hash]=CacheRow{request_hash:hash.clone(),response:'invalid'}
 invalid:=client.lookup(&model,12,&messages,none,mut host) or { panic(err) }
 assert invalid.value()==none
}
fn test_batch_upload_restores_messages_and_assigns_atomically() {
 mut host:=TestHost{};client:=make_batch(mut host);model:='m';messages:=[message(.tool,'result')]
 client.mark_for_batch(&model,12,&messages,none,mut host) or { panic(err) }
 ids:=client.upload_pending_requests(mut host) or { panic(err) }
 assert ids==['batch-1'] && host.created==1
 assert host.uploaded.ends_with('\n') && host.uploaded.contains('req_hash_')
 assert host.requested[0].messages[0].role==.user
 assert !host.requested[0].stream && host.requested[0].max_completion_tokens==?u64(12)
 assert client.pending_batch_count(mut host) or { panic(err) }==1
 assert 'release batch_upload' in host.statements
}
fn test_import_success_errors_and_request_preservation() {
 mut host:=TestHost{result:[BatchResult{custom_id:'req_hash_a',response:BatchBody{status_code:200,body_json:response_json()}},BatchResult{custom_id:'req_hash_b',response:BatchBody{status_code:429}},BatchResult{custom_id:'req_hash_c',error:BatchError{code:'rate_limit',message:'later'}}]}
 host.cache['a']=CacheRow{request_hash:'a',request:'kept'}
 client:=make_batch(mut host);ids:=['batch-1']
 client.import_batches(&ids,mut host) or { panic(err) }
 assert host.cache.len==3
 assert host.cache['a'].request==?string('kept')
 assert host.cache['a'].response==?string(response_json())
 assert host.cache['b'].response or { panic('error') }.contains('http_error')
 assert host.cache['c'].response or { panic('error') }.contains('rate_limit')
 assert 'release batch_import' in host.statements
 host.status=BatchStatus{status:'in_progress'}
 client.import_batches(&ids,mut host) or { panic(err) }
 host.status=BatchStatus{status:'completed'}
 client.import_batches(&ids,mut host) or { assert err.msg().contains('no output file') }
}
fn test_download_and_transaction_rollback() {
 mut host:=TestHost{result:[BatchResult{custom_id:'req_hash_a',response:BatchBody{status_code:200,body_json:response_json()}}]}
 host.cache['a']=CacheRow{request_hash:'a',batch_id:'batch-1'}
 client:=make_batch(mut host)
 host.fail_update=true
 client.download_finished_batches(mut host) or { assert err.msg()=='write failed' }
 assert host.cache['a'].response==none
 assert 'rollback batch_download' in host.statements
 host.fail_update=false
 client.download_finished_batches(mut host) or { panic(err) }
 assert host.cache['a'].response!=none
 assert client.pending_batch_count(mut host) or { panic(err) }==0
}
fn test_cache_binding_and_missing_credentials() {
 mut host:=TestHost{}
 row:=CacheRow{request_hash:'hash',request:'request',batch_id:'batch'}
 statement:=resource(3,native_release)
 assert column_count()==4
 assert row.bind(statement.get(),2,mut host) or { panic(err) }==6
 assert host.bound.len==4
 assert host.bound[0] or { panic('hash') }=='hash'
 assert host.bound[1] or { panic('request') }=='request'
 assert host.bound[2]==none
 assert host.bound[3] or { panic('batch') }=='batch'
 host.missing_key=true
 new_plain(mut host) or { assert err.msg()=='OPENAI_API_KEY environment variable not set';return }
 assert false
}
