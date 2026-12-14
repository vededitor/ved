// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/open_ai/src/batches.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 983).
module openaibatches

import modules.llm.providers.openaiclient
import json2
import rand
import strconv

// A single request within a batch
pub struct BatchRequestItem {
pub:
	custom_id string
	method string
	url string
	body openaiclient.Request
}

pub fn new_batch_request_item(custom_id string, request openaiclient.Request) BatchRequestItem {
	return BatchRequestItem{custom_id, 'POST', '/v1/chat/completions', request}
}

pub fn (item &BatchRequestItem) to_jsonl_line() !string {
	return '{"custom_id":' + json2.encode(item.custom_id) + ',"method":' + json2.encode(item.method) +
		',"url":' + json2.encode(item.url) + ',"body":' + item.body.encode_json()! + '}'
}

// Request to create a batch
pub struct CreateBatchRequest {
pub:
	input_file_id string
	endpoint string
	completion_window string
	metadata ?openaiclient.JsonValue
}

pub fn new_create_batch_request(input_file_id string) CreateBatchRequest {
	return CreateBatchRequest{input_file_id: input_file_id, endpoint: '/v1/chat/completions',
		completion_window: '24h'}
}

pub fn (request &CreateBatchRequest) to_json() string {
	mut value := '{"input_file_id":' + json2.encode(request.input_file_id) +
		',"endpoint":' + json2.encode(request.endpoint) + ',"completion_window":' +
		json2.encode(request.completion_window)
	if metadata := request.metadata { value += ',"metadata":' + metadata.to_json() }
	return value + '}'
}

// Response from batch creation or retrieval
pub struct Batch {
pub:
	id string
	object string
	endpoint string
	input_file_id string
	completion_window string
	status string
	output_file_id ?string
	error_file_id ?string
	created_at u64
	in_progress_at ?u64
	expires_at ?u64
	finalizing_at ?u64
	completed_at ?u64
	failed_at ?u64
	expired_at ?u64
	cancelling_at ?u64
	cancelled_at ?u64
	request_counts ?BatchRequestCounts
	metadata ?openaiclient.JsonValue
}

pub struct BatchRequestCounts {
pub:
	total u64
	completed u64
	failed u64
}

// Response from file upload
pub struct FileObject {
pub:
	id string
	object string
	bytes u64
	created_at u64
	filename string
	purpose string
}

// Individual result from batch output
pub struct BatchOutputItem {
pub:
	id string
	custom_id string
	response ?BatchResponseBody
	error ?BatchError
}

pub struct BatchResponseBody {
pub:
	status_code u16
	body openaiclient.Response
}

pub struct BatchError {
pub:
	code string
	message string
}

fn rust_trim(value &string) string {
	return value.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}

// The request and future are unique owners; borrowed credentials do not escape.
fn send(mut client openaiclient.HttpClient, request openaiclient.HttpRequest) !string {
	built := client.build_request(request) or {
		return openaiclient.RequestError{kind: .other, cause: err.msg()}
	}
	mut pending := client.start_send(built)
	defer { drop_owned(pending) }
	mut response := pending.wait()!
	body := openaiclient.read_response_body(mut response) or {
		return openaiclient.RequestError{kind: .other, cause: err.msg()}
	}
	if response.status_code >= 200 && response.status_code < 300 { return body }
	return openaiclient.RequestError{kind: .http_response, provider: 'openai',
		status_code: response.status_code, status_display: response.status_display.clone(),
		body: body, headers: response.headers.clone()}
}

// The deterministic helper retains every multipart byte and allows transport
// tests to check the framing independently of the random boundary source.
pub fn upload_request(api_url &string, api_key &string, filename &string, content []u8, random u64) openaiclient.HttpRequest {
	boundary := '----WebKitFormBoundary${random:x}'
	mut body := []u8{}
	body << ('--${boundary}\r\n').bytes()
	body << 'Content-Disposition: form-data; name="purpose"\r\n\r\n'.bytes()
	body << 'batch\r\n'.bytes()
	body << ('--${boundary}\r\n').bytes()
	body << ('Content-Disposition: form-data; name="file"; filename="${*filename}"\r\n').bytes()
	body << 'Content-Type: application/jsonl\r\n\r\n'.bytes()
	body << content
	body << ('\r\n--${boundary}--\r\n').bytes()
	return openaiclient.HttpRequest{uri: *api_url + '/files', headers: [
		openaiclient.header('Authorization', 'Bearer ' + rust_trim(api_key)),
		openaiclient.header('Content-Type', 'multipart/form-data; boundary=${boundary}'),
	], body: body.bytestr()}
}

// Upload a JSONL file for batch processing
pub fn upload_batch_file(mut client openaiclient.HttpClient, api_url &string, api_key &string, filename &string, content []u8) !FileObject {
	request := upload_request(api_url, api_key, filename, content, rand.u64())
	body := send(mut client, request)!
	return file_object_from_json(&body) or { return openaiclient.RequestError{kind: .other, cause: err.msg()} }
}

// Create a batch from an uploaded file
pub fn create_batch(mut client openaiclient.HttpClient, api_url &string, api_key &string, request CreateBatchRequest) !Batch {
	serialized := request.to_json()
	body := send(mut client, openaiclient.HttpRequest{uri: *api_url + '/batches', headers: [
		openaiclient.header('Authorization', 'Bearer ' + rust_trim(api_key)),
		openaiclient.header('Content-Type', 'application/json'),
	], body: serialized})!
	return batch_from_json(&body) or { return openaiclient.RequestError{kind: .other, cause: err.msg()} }
}

// Retrieve batch status
pub fn retrieve_batch(mut client openaiclient.HttpClient, api_url &string, api_key &string, batch_id &string) !Batch {
	body := send(mut client, openaiclient.HttpRequest{method: 'GET', uri: *api_url + '/batches/' + *batch_id,
		headers: [openaiclient.header('Authorization', 'Bearer ' + rust_trim(api_key))]})!
	return batch_from_json(&body) or { return openaiclient.RequestError{kind: .other, cause: err.msg()} }
}

// Download file content (for batch results)
pub fn download_file(mut client openaiclient.HttpClient, api_url &string, api_key &string, file_id &string) !string {
	return send(mut client, openaiclient.HttpRequest{method: 'GET', uri: *api_url + '/files/' + *file_id + '/content',
		headers: [openaiclient.header('Authorization', 'Bearer ' + rust_trim(api_key))]})!
}

// Parse batch output JSONL into individual results
pub fn parse_batch_output(content &string) ![]BatchOutputItem {
	mut output := []BatchOutputItem{}
	for line in content.split('\n') {
		if rust_trim(&line).len == 0 { continue }
		output << output_item_from_json(&line)!
	}
	return output
}

fn raw_fields(source &string, known &[]string) !map[string]string {
	normal := json_struct_text(source, known)!
	_ = openaiclient.json_value(&normal)!
	members := json_members(&normal, json_root_span(&normal)!)!
	reject_known_duplicates(&members, known)!
	mut fields := map[string]string{}
	for member in members { fields[member.name.clone()] = normal[member.value.start..member.value.end] }
	return fields
}

fn required(fields &map[string]string, name string) !string {
	if name !in *fields { return error('missing field `${name}`') }
	return (*fields)[name].clone()
}

fn string_field(fields &map[string]string, name string) !string {
	return json2.decode[string](required(fields, name)!, strict: true)!
}

fn uint_field(fields &map[string]string, name string) !u64 {
	raw := required(fields, name)!
	if raw.len == 0 { return error('expected unsigned integer') }
	for b in raw.bytes() { if b < `0` || b > `9` { return error('expected unsigned integer') } }
	return strconv.parse_uint(raw, 10, 64)!
}

struct OptionalString { value ?string }
struct OptionalUnsigned { value ?u64 }

fn optional_string(fields &map[string]string, name string) !OptionalString {
	if name !in *fields || (*fields)[name] == 'null' { return OptionalString{} }
	return OptionalString{value: string_field(fields, name)!}
}

fn optional_unsigned(fields &map[string]string, name string) !OptionalUnsigned {
	if name !in *fields || (*fields)[name] == 'null' { return OptionalUnsigned{} }
	return OptionalUnsigned{value: uint_field(fields, name)!}
}

pub fn batch_from_json(source &string) !Batch {
	f := raw_fields(source, &['id', 'object', 'endpoint', 'input_file_id', 'completion_window', 'status',
		'output_file_id', 'error_file_id', 'created_at', 'in_progress_at', 'expires_at', 'finalizing_at',
		'completed_at', 'failed_at', 'expired_at', 'cancelling_at', 'cancelled_at', 'request_counts', 'metadata'])!
	mut counts := ?BatchRequestCounts(none)
	if 'request_counts' in f && f['request_counts'] != 'null' {
		raw := f['request_counts'].clone()
		c := raw_fields(&raw, &['total', 'completed', 'failed'])!
		counts = BatchRequestCounts{uint_field(&c, 'total')!, uint_field(&c, 'completed')!, uint_field(&c, 'failed')!}
	}
	mut metadata := ?openaiclient.JsonValue(none)
	if 'metadata' in f && f['metadata'] != 'null' {
		raw := f['metadata'].clone()
		metadata = openaiclient.json_value(&raw)!
	}
	return Batch{
		id: string_field(&f, 'id')!, object: string_field(&f, 'object')!, endpoint: string_field(&f, 'endpoint')!,
		input_file_id: string_field(&f, 'input_file_id')!, completion_window: string_field(&f, 'completion_window')!,
		status: string_field(&f, 'status')!, output_file_id: (optional_string(&f, 'output_file_id')!).value,
		error_file_id: (optional_string(&f, 'error_file_id')!).value, created_at: uint_field(&f, 'created_at')!,
		in_progress_at: (optional_unsigned(&f, 'in_progress_at')!).value, expires_at: (optional_unsigned(&f, 'expires_at')!).value,
		finalizing_at: (optional_unsigned(&f, 'finalizing_at')!).value, completed_at: (optional_unsigned(&f, 'completed_at')!).value,
		failed_at: (optional_unsigned(&f, 'failed_at')!).value, expired_at: (optional_unsigned(&f, 'expired_at')!).value,
		cancelling_at: (optional_unsigned(&f, 'cancelling_at')!).value, cancelled_at: (optional_unsigned(&f, 'cancelled_at')!).value,
		request_counts: counts, metadata: metadata,
	}
}

pub fn file_object_from_json(source &string) !FileObject {
	f := raw_fields(source, &['id', 'object', 'bytes', 'created_at', 'filename', 'purpose'])!
	return FileObject{string_field(&f, 'id')!, string_field(&f, 'object')!, uint_field(&f, 'bytes')!,
		uint_field(&f, 'created_at')!, string_field(&f, 'filename')!, string_field(&f, 'purpose')!}
}

pub fn output_item_from_json(source &string) !BatchOutputItem {
	f := raw_fields(source, &['id', 'custom_id', 'response', 'error'])!
	mut response := ?BatchResponseBody(none)
	if 'response' in f && f['response'] != 'null' {
		raw := f['response'].clone()
		r := raw_fields(&raw, &['status_code', 'body'])!
		status := uint_field(&r, 'status_code')!
		if status > u64(65535) { return error('status_code is outside u16 range') }
		body := required(&r, 'body')!
		value := openaiclient.json_value(&body)!
		response = BatchResponseBody{status_code: u16(status), body: openaiclient.parse_response(&value)!}
	}
	mut problem := ?BatchError(none)
	if 'error' in f && f['error'] != 'null' {
		raw := f['error'].clone()
		e := raw_fields(&raw, &['code', 'message'])!
		problem = BatchError{string_field(&e, 'code')!, string_field(&e, 'message')!}
	}
	return BatchOutputItem{string_field(&f, 'id')!, string_field(&f, 'custom_id')!, response, problem}
}

pub fn batch_request_item_from_json(source &string) !BatchRequestItem {
	f := raw_fields(source, &['custom_id', 'method', 'url', 'body'])!
	body := required(&f, 'body')!
	return BatchRequestItem{string_field(&f, 'custom_id')!, string_field(&f, 'method')!,
		string_field(&f, 'url')!, openaiclient.request_from_json(&body)!}
}

fn nullable_string(value ?string) string {
	if text := value { return json2.encode(text) }
	return 'null'
}

fn nullable_u64(value ?u64) string {
	if number := value { return number.str() }
	return 'null'
}

pub fn (batch &Batch) to_json() string {
	metadata := if value := batch.metadata { value.to_json() } else { 'null' }
	counts := if value := batch.request_counts { json2.encode(value) } else { 'null' }
	fields := ['"id":' + json2.encode(batch.id), '"object":' + json2.encode(batch.object),
		'"endpoint":' + json2.encode(batch.endpoint), '"input_file_id":' + json2.encode(batch.input_file_id),
		'"completion_window":' + json2.encode(batch.completion_window), '"status":' + json2.encode(batch.status),
		'"output_file_id":' + nullable_string(batch.output_file_id), '"error_file_id":' + nullable_string(batch.error_file_id),
		'"created_at":' + batch.created_at.str(), '"in_progress_at":' + nullable_u64(batch.in_progress_at),
		'"expires_at":' + nullable_u64(batch.expires_at), '"finalizing_at":' + nullable_u64(batch.finalizing_at),
		'"completed_at":' + nullable_u64(batch.completed_at), '"failed_at":' + nullable_u64(batch.failed_at),
		'"expired_at":' + nullable_u64(batch.expired_at), '"cancelling_at":' + nullable_u64(batch.cancelling_at),
		'"cancelled_at":' + nullable_u64(batch.cancelled_at), '"request_counts":' + counts, '"metadata":' + metadata]
	return '{' + fields.join(',') + '}'
}

pub fn (file &FileObject) to_json() string {
 return '{"id":' + json2.encode(file.id) + ',"object":' + json2.encode(file.object) +
  ',"bytes":' + file.bytes.str() + ',"created_at":' + file.created_at.str() +
  ',"filename":' + json2.encode(file.filename) + ',"purpose":' + json2.encode(file.purpose) + '}'
}
pub fn (counts BatchRequestCounts) to_json() string {
	return '{"total":${counts.total},"completed":${counts.completed},"failed":${counts.failed}}'
}
pub fn (problem &BatchError) to_json() string {
	return '{"code":' + json2.encode(problem.code) + ',"message":' + json2.encode(problem.message) + '}'
}
pub fn (response &BatchResponseBody) to_json() string {
	return '{"status_code":${response.status_code},"body":' + response.body.to_json() + '}'
}
pub fn (item &BatchOutputItem) to_json() string {
	response := if value := item.response { value.to_json() } else { 'null' }
	problem := if value := item.error { value.to_json() } else { 'null' }
	return '{"id":' + json2.encode(item.id) + ',"custom_id":' + json2.encode(item.custom_id) +
		',"response":' + response + ',"error":' + problem + '}'
}
