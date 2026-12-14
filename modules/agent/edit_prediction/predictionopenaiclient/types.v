// SPDX-License-Identifier: GPL-3.0-or-later
module predictionopenaiclient

import modules.llm.providers.openaiclient as wire
import sync
import sync.arc

pub const api_url = 'https://api.openai.com/v1'
pub const batch_chunk_size = 16000
pub const create_cache_sql = 'CREATE TABLE IF NOT EXISTS openai_cache (request_hash TEXT PRIMARY KEY, request TEXT, response TEXT, batch_id TEXT);'
pub const lookup_sql = 'SELECT response FROM openai_cache WHERE request_hash = ?1 AND response IS NOT NULL;'
pub const insert_sql = 'INSERT OR IGNORE INTO openai_cache(request_hash, request, response, batch_id) VALUES (?, ?, ?, ?)'
pub const pending_count_sql = 'SELECT COUNT(*) FROM openai_cache WHERE batch_id IS NOT NULL AND response IS NULL'
pub const pending_ids_sql = 'SELECT DISTINCT batch_id FROM openai_cache WHERE batch_id IS NOT NULL AND response IS NULL'
pub const pending_requests_sql = 'SELECT request_hash, request FROM openai_cache WHERE batch_id IS NULL AND response IS NULL LIMIT ?'
pub const import_sql = 'INSERT OR REPLACE INTO openai_cache(request_hash, request, response, batch_id) VALUES (?, (SELECT request FROM openai_cache WHERE request_hash = ?), ?, ?)'
pub const download_sql = 'UPDATE openai_cache SET response = ? WHERE request_hash = ?'
pub const upload_sql = 'UPDATE openai_cache SET batch_id = ? WHERE request_hash = ?'
@[noinit]
pub struct Resource implements Drop { pub: id u64 release fn(u64) @[required] }
pub fn (mut resource Resource) drop() { resource.release(resource.id) }
pub fn resource(id u64,release fn(u64)) arc.Arc[Resource] { return arc.new(Resource{id:id,release:release}) }
struct MutexOwner implements Drop { mut: ptr &sync.Mutex = sync.new_mutex() }
fn (mut owner MutexOwner) drop() { owner.ptr.destroy();unsafe { free(owner.ptr) } }
pub struct PlainOpenAiClient implements Owned { pub: http_client arc.Arc[Resource] api_key string }
pub struct BatchingOpenAiClient implements Owned { connection arc.Arc[Resource] mutex MutexOwner http_client arc.Arc[Resource] api_key string }
pub struct Dummy {}
pub type OpenAiClient = BatchingOpenAiClient | Dummy | PlainOpenAiClient
pub struct OptionalResponse { pub: values []wire.Response }
pub fn (response &OptionalResponse) value() ?wire.Response { if response.values.len==0 { return none };return response.values[0].clone() }
pub struct CacheRow implements IClone { pub: request_hash string request ?string response ?string batch_id ?string }
pub struct Row implements IClone { pub: values []?string }
pub struct BatchStatus implements IClone { pub: id string status string output_file_id ?string }
pub struct BatchBody implements IClone { pub: status_code int body_json string }
pub struct BatchError implements IClone { pub: code string message string }
pub struct BatchResult implements IClone { pub: custom_id string response ?BatchBody error ?BatchError }
pub struct SerializableMessage implements IClone { pub: role string content string }
pub struct SerializableRequest implements IClone { pub: model string max_tokens u64 messages []SerializableMessage }
pub struct Update { pub: request_hash string response_json string batch_id string }
pub struct Updates { pub: values []Update success_count int error_count int }
pub interface Host {
mut:
 new_http_client() !arc.Arc[Resource]
 environment(name &string) ?string
 open_database(path &string) !arc.Arc[Resource]
 execute(connection &Resource,sql &string,parameters &[]?string) !
 select(connection &Resource,sql &string,parameters &[]?string) ![]Row
 begin_savepoint(connection &Resource,name &string) !
 release_savepoint(connection &Resource,name &string) !
 rollback_savepoint(connection &Resource,name &string) !
 bind_text(statement &Resource,index int,value ?string) !int
 non_streaming(http &Resource,url &string,key &string,request wire.Request) !wire.Response
 retrieve_batch(http &Resource,url &string,key &string,id &string) !BatchStatus
 download_file(http &Resource,url &string,key &string,id &string) !string
 parse_output(content &string) ![]BatchResult
 batch_item_line(custom_id string,request wire.Request) !string
 upload_file(http &Resource,url &string,key &string,filename &string,bytes []u8) !string
 create_batch(http &Resource,url &string,key &string,file_id string) !BatchStatus
 now_timestamp() i64
 log(level &string,message &string)
}
