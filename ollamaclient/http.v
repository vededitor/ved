// SPDX-License-Identifier: GPL-3.0-or-later
module ollamaclient

import encoding.utf8
import json2

pub struct Header implements IClone { pub: name string value string }
pub struct HttpRequest { pub: method string uri string headers []Header body string }
pub struct BodyChunk { pub: bytes []u8 eof bool }
// Adapter for the missing http_client::AsyncBody. A response owns this reader;
// concrete native readers implement Drop to close their stream on destruction.
pub interface BodyReader { mut: read_chunk() !BodyChunk }
pub struct BodyOwner implements Drop {
mut:
 readers []BodyReader
 closed bool
}
pub fn new_body(reader BodyReader) BodyOwner { return BodyOwner{ readers: [reader] } }
pub fn (mut owner BodyOwner) drop() {
 if owner.closed { return }
 owner.closed = true
 for owner.readers.len > 0 { reader := owner.readers.pop(); drop_owned(reader) }
 unsafe { owner.readers.free() }
}
fn (mut owner BodyOwner) take() BodyOwner {
 if owner.closed || owner.readers.len != 1 { panic('response body already moved') }
 return new_body(owner.readers.pop())
}
fn (mut owner BodyOwner) read_chunk() !BodyChunk {
 if owner.closed || owner.readers.len == 0 { return BodyChunk{ eof: true } }
 return owner.readers[0].read_chunk()!
}
pub struct HttpResponse { pub: status int reason string pub mut: body BodyOwner }
pub interface HttpClient { send(request HttpRequest) !HttpResponse }
pub struct MissingHttpClient {}
pub fn (_ &MissingHttpClient) send(request HttpRequest) !HttpResponse {
	drop_owned(request)
	return error('HTTP transport adapter unavailable')
}

pub struct ChatStream implements Drop {
mut:
	body BodyOwner
	pending []u8
	eof bool
	closed bool
}
pub fn (mut stream ChatStream) drop() {
	if stream.closed { return }
	stream.closed = true
	stream.body.drop()
	unsafe { stream.pending.free() }
}
pub struct NextDelta { pub: delta ?ChatResponseDelta }
// The host may suspend read_chunk; each call preserves the source's lazy line
// stream. Blank lines and malformed JSON yield errors instead of being skipped.
pub fn (mut stream ChatStream) next() !NextDelta {
	if stream.closed { return NextDelta{} }
	for {
		mut end := -1
		for i, ch in stream.pending { if ch == `\n` { end = i; break } }
		if end >= 0 || stream.eof {
			if end < 0 && stream.pending.len == 0 { return NextDelta{} }
			length := if end >= 0 { end } else { stream.pending.len }
			mut line_end := length
			if end >= 0 && line_end > 0 && stream.pending[line_end - 1] == `\r` { line_end-- }
			line := stream.pending[..line_end].bytestr()
			stream.pending = if end >= 0 { stream.pending[end + 1..].clone() } else { []u8{} }
			if !utf8.validate_str(line) { return error('stream did not contain valid UTF-8') }
			return NextDelta{ delta: decode_delta(&line) or { return error('Unable to parse chat response: ${err.msg()}') } }
		}
		chunk := stream.body.read_chunk()!
		stream.pending << chunk.bytes
		stream.eof = chunk.eof
	}
	return NextDelta{}
}
fn read_body(mut body BodyOwner) !string {
	mut bytes := []u8{}
	for {
		chunk := body.read_chunk()!
		bytes << chunk.bytes
		if chunk.eof { break }
	}
	text := bytes.bytestr()
	if !utf8.validate_str(text) { return error('stream did not contain valid UTF-8') }
	return text
}
fn request_headers(content_type bool, api_key ?&string, extra &[]Header) []Header {
	mut headers := [Header{ name: if content_type { 'Content-Type' } else { 'Accept' }, value: 'application/json' }]
	if key := api_key { headers << Header{ name: 'Authorization', value: 'Bearer ${*key}' } }
	for header in extra { headers << header.clone() }
	return headers
}
fn status_text(response &HttpResponse) string {
	return if response.reason.len > 0 { '${response.status} ${response.reason}' } else { '${response.status}' }
}
pub fn stream_chat_completion(client &HttpClient, api_url &string, api_key ?&string, request ChatRequest, extra_headers &[]Header) !ChatStream {
	encoded := encode_request(&request)!
	mut response := client.send(HttpRequest{ method: 'POST', uri: '${*api_url}/api/chat',
		headers: request_headers(true, api_key, extra_headers), body: encoded })!
	if response.status >= 200 && response.status < 300 { return ChatStream{ body: response.body.take() } }
	defer { response.body.drop() }
	body := read_body(mut response.body)!
	return error('Failed to connect to Ollama API: ${status_text(&response)} ${body}')
}
pub fn get_models(client &HttpClient, api_url &string, api_key ?&string, extra_headers &[]Header) ![]LocalModelListing {
	mut response := client.send(HttpRequest{ method: 'GET', uri: '${*api_url}/api/tags',
		headers: request_headers(false, api_key, extra_headers) })!
	defer { response.body.drop() }
	body := read_body(mut response.body)!
	if response.status < 200 || response.status >= 300 { return error('Failed to connect to Ollama API: ${status_text(&response)} ${body}') }
	decoded := json2.decode[LocalModelsResponse](body, strict: true) or { return error('Unable to parse Ollama tag listing: ${err.msg()}') }
	return decoded.models
}
/// Fetch details of a model, used to determine model capabilities
pub fn show_model(client &HttpClient, api_url &string, api_key ?&string, model &string, extra_headers &[]Header) !ModelShow {
	mut response := client.send(HttpRequest{ method: 'POST', uri: '${*api_url}/api/show',
		headers: request_headers(true, api_key, extra_headers), body: '{"model":${json2.encode(*model)}}' })!
	defer { response.body.drop() }
	body := read_body(mut response.body)!
	if response.status < 200 || response.status >= 300 { return error('Failed to connect to Ollama API: ${status_text(&response)} ${body}') }
	return decode_model_show(&body)!
}

