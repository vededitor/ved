// SPDX-License-Identifier: GPL-3.0-or-later
module predictionopenaiclient

import json2
import modules.llm.providers.openaiclient as wire

fn log(mut host Host,level string,message string) { host.log(&level,&message) }
fn decoded_updates(results &[]BatchResult,batch_id &string,mut host Host) Updates {
 mut updates:=[]Update{};mut successes:=0;mut failures:=0
 for result in *results {
  hash:=result.custom_id.trim_string_left('req_hash_')
  if response:=result.response {
   if response.status_code==200 {
    updates<<Update{request_hash:hash.clone(),response_json:response.body_json.clone(),batch_id:batch_id.clone()};successes++
   } else {
    log(mut host,'error','Batch request ${hash} failed with status ${response.status_code}')
    error_json:='{"error":{"type":"http_error","status_code":${response.status_code}}}'
    updates<<Update{request_hash:hash.clone(),response_json:error_json,batch_id:batch_id.clone()};failures++
   }
  } else if failure:=result.error {
   log(mut host,'error','Batch request ${hash} failed: ${failure.code}: ${failure.message}')
   error_json:='{"error":{"type":${json2.encode(failure.code)},"message":${json2.encode(failure.message)}}}'
   updates<<Update{request_hash:hash.clone(),response_json:error_json,batch_id:batch_id.clone()};failures++
  }
 }
 return Updates{values:updates,success_count:successes,error_count:failures}
}
fn (client &BatchingOpenAiClient) write_updates(updates &[]Update,importing bool,mut host Host) ! {
 mut mutex:=unsafe { client.mutex.ptr };mutex.lock();defer { mutex.unlock() }
 savepoint:=if importing {'batch_import'} else {'batch_download'}
 host.begin_savepoint(client.connection.get(),&savepoint)!
 mut committed:=false
 defer { if !committed { host.rollback_savepoint(client.connection.get(),&savepoint) or {} } }
 for update in *updates {
  if importing {
   params:=[?string(update.request_hash.clone()),?string(update.request_hash.clone()),?string(update.response_json.clone()),?string(update.batch_id.clone())]
   host.execute(client.connection.get(),&import_sql,&params)!
  } else {
   params:=[?string(update.response_json.clone()),?string(update.request_hash.clone())]
   host.execute(client.connection.get(),&download_sql,&params)!
  }
 }
 host.release_savepoint(client.connection.get(),&savepoint)!
 committed=true
}
pub fn (client &BatchingOpenAiClient) import_batches(ids &[]string,mut host Host) ! {
 for batch_id in *ids {
  log(mut host,'info','Importing OpenAI batch ${batch_id}')
  status:=host.retrieve_batch(client.http_client.get(),&api_url,&client.api_key,&batch_id) or { return error('Failed to retrieve batch ${batch_id}: ${err.msg()}') }
  log(mut host,'info','Batch ${batch_id} status: ${status.status}')
  if status.status!='completed' { log(mut host,'warn','Batch ${batch_id} is not completed (status: ${status.status}), skipping');continue }
  output_id:=status.output_file_id or { return error('Batch ${batch_id} completed but has no output file') }
  content:=host.download_file(client.http_client.get(),&api_url,&client.api_key,&output_id) or { return error('Failed to download batch results for ${batch_id}: ${err.msg()}') }
  results:=host.parse_output(&content) or { return error('Failed to parse batch output: ${err.msg()}') }
  updates:=decoded_updates(&results,&batch_id,mut host)
  client.write_updates(&updates.values,true,mut host)!
  log(mut host,'info','Imported batch ${batch_id}: ${updates.success_count} successful, ${updates.error_count} errors')
 }
}
fn (client &BatchingOpenAiClient) pending_ids(mut host Host) ![]string {
 mut mutex:=unsafe { client.mutex.ptr };mutex.lock();defer { mutex.unlock() }
 parameters:=[]?string{}
 rows:=host.select(client.connection.get(),&pending_ids_sql,&parameters)!
 mut result:=[]string{}
 for row in rows { if row.values.len>0 { if id:=row.values[0] { result<<id.clone() } } }
 return result
}
pub fn (client &BatchingOpenAiClient) download_finished_batches(mut host Host) ! {
 ids:=client.pending_ids(mut host)!
 for batch_id in ids {
  status:=host.retrieve_batch(client.http_client.get(),&api_url,&client.api_key,&batch_id)!
  log(mut host,'info','Batch ${batch_id} status: ${status.status}')
  if status.status!='completed' { continue }
  output_id:=status.output_file_id or { log(mut host,'warn','Batch ${batch_id} completed but has no output file');continue }
  content:=host.download_file(client.http_client.get(),&api_url,&client.api_key,&output_id)!
  results:=host.parse_output(&content) or { return error('Failed to parse batch output: ${err.msg()}') }
  updates:=decoded_updates(&results,&batch_id,mut host)
  client.write_updates(&updates.values,false,mut host)!
  log(mut host,'info','Downloaded ${updates.success_count} successful requests')
 }
}
fn (client &BatchingOpenAiClient) pending_rows(mut host Host) ![]Row {
 mut mutex:=unsafe { client.mutex.ptr };mutex.lock();defer { mutex.unlock() }
 parameters:=[?string(batch_chunk_size.str())]
 return host.select(client.connection.get(),&pending_requests_sql,&parameters)
}
fn restore_messages(request &SerializableRequest) []wire.RequestMessage {
 mut messages:=[]wire.RequestMessage{}
 for message in request.messages {
  role:=match message.role { 'assistant' {wire.MessageRole.assistant} 'system' {wire.MessageRole.system} else {wire.MessageRole.user} }
  messages<<wire.RequestMessage{role:role,content:wire.MessageContent{multipart:false,text:message.content.clone()}}
 }
 return messages
}
pub fn (client &BatchingOpenAiClient) upload_pending_requests(mut host Host) ![]string {
 mut ids:=[]string{};mut total:=0
 for {
  rows:=client.pending_rows(mut host)!
  if rows.len==0 { break }
  mut hashes:=[]string{};mut jsonl:=''
  for row in rows {
   if row.values.len<2 { return error('cache request row has fewer than two columns') }
   hash:=row.values[0] or { return error('cache request hash is null') }
   source:=row.values[1] or { return error('cache request is null') }
   hashes<<hash.clone()
   saved:=json2.decode[SerializableRequest](source,strict:true) or { panic(err) }
   messages:=restore_messages(&saved)
   item:=request(&saved.model,saved.max_tokens,messages)
   line:=host.batch_item_line('req_hash_${hash}',item) or { return error('Failed to serialize batch item: ${err.msg()}') }
   jsonl+=line+'\n'
  }
  filename:='batch_${host.now_timestamp()}.jsonl'
  file_id:=host.upload_file(client.http_client.get(),&api_url,&client.api_key,&filename,jsonl.bytes()) or { return error('Failed to upload batch file: ${err.msg()}') }
  created_batch:=host.create_batch(client.http_client.get(),&api_url,&client.api_key,file_id) or { return error('Failed to create batch: ${err.msg()}') }
  client.assign_batch(&hashes,&created_batch.id,mut host)!
  total+=rows.len
  log(mut host,'info','Uploaded batch ${created_batch.id} with ${rows.len} requests (${total} total)')
  ids<<created_batch.id.clone()
 }
 if ids.len>0 { log(mut host,'info','Finished uploading ${ids.len} batches with ${total} total requests') }
 return ids
}
fn (client &BatchingOpenAiClient) assign_batch(hashes &[]string,id &string,mut host Host) ! {
 mut mutex:=unsafe { client.mutex.ptr };mutex.lock();defer { mutex.unlock() }
 savepoint:='batch_upload';host.begin_savepoint(client.connection.get(),&savepoint)!
 mut committed:=false
 defer { if !committed { host.rollback_savepoint(client.connection.get(),&savepoint) or {} } }
 for hash in *hashes { parameters:=[?string(id.clone()),?string(hash.clone())];host.execute(client.connection.get(),&upload_sql,&parameters)! }
 host.release_savepoint(client.connection.get(),&savepoint)!;committed=true
}
