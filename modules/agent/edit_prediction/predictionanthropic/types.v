// SPDX-License-Identifier: GPL-3.0-or-later
module predictionanthropic

import modules.llm.providers.anthropicclient as wire
import sync
import sync.arc

pub const api_url = 'https://api.anthropic.com'
pub const batch_chunk_size = 16000
pub const max_batch_size_bytes = u64(100 * 1024 * 1024)
pub const create_cache_sql = 'CREATE TABLE IF NOT EXISTS cache (request_hash TEXT PRIMARY KEY, request TEXT, response TEXT, batch_id TEXT);'
pub const lookup_sql = 'SELECT response FROM cache WHERE request_hash = ?1 AND response IS NOT NULL;'
pub const insert_sql = 'INSERT OR IGNORE INTO cache(request_hash, request, response, batch_id) VALUES (?, ?, ?, ?)'
pub const pending_count_sql = 'SELECT COUNT(*) FROM cache WHERE batch_id IS NOT NULL AND response IS NULL'
pub const pending_ids_sql = 'SELECT DISTINCT batch_id FROM cache WHERE batch_id IS NOT NULL AND response IS NULL'
pub const pending_requests_sql = 'SELECT request_hash, request FROM cache WHERE batch_id IS NULL AND response IS NULL LIMIT ?'
pub const import_sql = 'INSERT OR REPLACE INTO cache(request_hash, request, response, batch_id) VALUES (?, (SELECT request FROM cache WHERE request_hash = ?), ?, ?)'
pub const download_sql = 'UPDATE cache SET response = ? WHERE request_hash = ?'
pub const upload_sql = 'UPDATE cache SET batch_id = ? WHERE request_hash = ?'

@[noinit]
pub struct ClientResource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut value ClientResource) drop() { value.release(value.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[ClientResource] {
	return arc.new(ClientResource{ id: id, release: release })
}

struct ClientMutex implements Drop {
mut:
	value &sync.Mutex = sync.new_mutex()
}

fn (mut mutex ClientMutex) drop() {
	mutex.value.destroy()
	unsafe { free(mutex.value) }
}

pub struct PlainLlmClient implements Owned {
pub:
	http_client arc.Arc[ClientResource]
	api_key     string
}

pub struct BatchingLlmClient implements Owned {
	connection  arc.Arc[ClientResource]
	mutex       ClientMutex
	http_client arc.Arc[ClientResource]
	api_key     string
}

pub struct Dummy {}

// No batching
pub type AnthropicClient = BatchingLlmClient | Dummy | PlainLlmClient

pub struct OptionalResponse {
pub:
	values []wire.Response
}

pub fn (value &OptionalResponse) response() ?wire.Response {
	if value.values.len == 0 { return none }
	return value.values[0].clone()
}

pub struct CacheRow implements IClone {
pub:
	request_hash string
	request      ?string
	response     ?string
	batch_id     ?string
}

pub struct SqlRow implements IClone {
pub:
	values []?string
}

pub struct SerializableRequest implements IClone {
pub:
	model      string                @[required]
	max_tokens u64                   @[required]
	messages   []SerializableMessage @[required]
}

pub struct SerializableMessage implements IClone {
pub:
	role    string @[required]
	content string @[required]
}

pub struct BatchStatus implements IClone {
pub:
	id                string
	processing_status string
}

pub struct BatchRequest implements IClone {
pub:
	custom_id string
	params    wire.Request
}

pub enum BatchResultKind {
	succeeded
	errored
	canceled
	expired
}

pub struct BatchResult implements IClone {
pub:
	custom_id     string
	kind          BatchResultKind
	message       wire.Response
	error_type    string
	error_message string
}

pub struct StreamItem implements IClone {
pub:
	done  bool
	event wire.Event
}

struct CacheUpdate {
	request_hash  string
	response_json string
	batch_id      string
}

struct CacheUpdates {
	values        []CacheUpdate
	success_count int
	error_count   int
}

struct PendingRequest {
	hash    string
	request BatchRequest
}

struct PendingBatch {
mut:
	rows []PendingRequest
	size u64
}

struct UploadedBatch {
	id    string
	total int
}

pub interface Progress {
mut:
	on_progress(bytes u64, text &string)
}

pub struct NoProgress {}

pub fn (mut progress NoProgress) on_progress(bytes u64, text &string) {
	_ = bytes
	_ = text.len
}

// Each operation is one native/sibling service boundary. The caller schedules
// blocking completion-returning adapters on its executor; cache logic stays here.
pub interface Host {
mut:
	new_http_client() !arc.Arc[ClientResource]
	environment(name &string) ?string
	open_database(path &string) !arc.Arc[ClientResource]
	execute(connection &ClientResource, query &string, parameters &[]?string) !
	select(connection &ClientResource, query &string, parameters &[]?string) ![]SqlRow
	begin_savepoint(connection &ClientResource, name &string) !
	release_savepoint(connection &ClientResource, name &string) !
	rollback_savepoint(connection &ClientResource, name &string) !
	bind_text(statement &ClientResource, index int, value ?string) !int
	non_streaming(http &ClientResource, url &string, key &string, request &wire.Request) !wire.Response
	stream_open(http &ClientResource, url &string, key &string, request &wire.Request) !arc.Arc[ClientResource]
	stream_next(stream &ClientResource) !StreamItem
	parse_response(text &string) !wire.Response
	serialize_response(response &wire.Response) !string
	serialize_batch_request(request &BatchRequest) !string
	retrieve_batch(http &ClientResource, url &string, key &string, id &string) !BatchStatus
	retrieve_batch_results(http &ClientResource, url &string, key &string, id &string) ![]BatchResult
	create_batch(http &ClientResource, url &string, key &string, requests &[]BatchRequest) !BatchStatus
	log(level &string, message &string)
}
