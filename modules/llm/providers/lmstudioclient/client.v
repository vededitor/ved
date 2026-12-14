// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioclient

import modules.llm.chatcompletion as core
import encoding.utf8
import sync.arc

pub type ChoiceDelta = core.ChoiceDelta
pub type FunctionChunk = core.FunctionChunk
pub type ResponseMessageDelta = core.ResponseMessageDelta
pub type ResponseStreamError = core.ResponseStreamError
pub type ResponseStreamEvent = core.ResponseStreamEvent
pub type ResponseStreamResult = core.ResponseStreamResult[core.ResponseStreamError]
pub type ToolCallChunk = core.ToolCallChunk
pub type Usage = core.Usage

pub struct Header implements IClone { pub: name string value string }
pub struct HttpRequest {
pub:
	method string
	url string
	headers []Header
	body string
}
pub struct NativeLease implements Drop {
pub:
	id u64
	release fn (u64) = noop_release
}
fn noop_release(_ u64) {}
fn (mut lease NativeLease) drop() { lease.release(lease.id) }
pub struct LineRead { pub: end bool line string }
pub struct Body implements Owned {
pub:
	owner arc.Arc[NativeLease]
	read_line fn (&NativeLease) !LineRead = missing_line
	read_all fn (&NativeLease) ![]u8 = missing_body
}
pub struct HttpResponse implements Owned {
pub:
	status u16
	status_text string
mut:
	bodies []Body
}
pub fn response(status u16, status_text string, body Body) HttpResponse {
	return HttpResponse{status: status, status_text: status_text, bodies: [body]}
}
pub struct HttpClient {
pub:
	owner arc.Arc[NativeLease]
	build fn (&NativeLease, HttpRequest) !HttpRequest = missing_build
	send fn (&NativeLease, HttpRequest) !HttpResponse = missing_send
}
pub struct StreamItem { pub: end bool event ?core.ResponseStreamEvent }
pub struct EventStream implements Owned {
mut:
	body Body
}

// The stream owns its response body. It never captures the borrowed client,
// URL, API key, header array, or request passed to stream_chat_completion.
pub fn (mut stream EventStream) next() !StreamItem {
	for {
		line_read := stream.body.read_line(stream.body.owner.get())!
		if line_read.end { return StreamItem{end: true} }
		mut end := line_read.line.len
		if end > 0 && line_read.line[end - 1] == `\n` {
			end--
			if end > 0 && line_read.line[end - 1] == `\r` { end-- }
		}
		line := line_read.line[..end]
		if !line.starts_with('data: ') { continue }
		data := line[6..]
		if data == '[DONE]' { continue }
		decoded := core.decode_response(&data)!
		if failure := decoded.error { return error(failure.message.clone()) }
		if event := decoded.event { return StreamItem{event: event.clone()} }
	}
}

pub fn stream_chat_completion(client &HttpClient, api_url &string, api_key ?&string, request ChatCompletionRequest, extra_headers &[]Header) !EventStream {
	mut headers := [Header{name: 'Content-Type', value: 'application/json'}]
	if key := api_key { headers << Header{name: 'Authorization', value: 'Bearer ${*key}'} }
	for header in extra_headers { headers << header.clone() }
	built := client.build(client.owner.get(), HttpRequest{method: 'POST', url: '${*api_url}/chat/completions', headers: headers, body: request.to_json()})!
	mut received := client.send(client.owner.get(), built)!
	if received.status >= 200 && received.status <= 299 {
		return EventStream{body: received.bodies.pop()}
	}
	body := read_body(&received.bodies[0])!
	return error('Failed to connect to LM Studio API: ${status_text(received.status, &received.status_text)} ${body}')
}

pub fn get_models(client &HttpClient, api_url &string, api_key ?&string, _ ?u64, extra_headers &[]Header) ![]ModelEntry {
	mut headers := [Header{name: 'Accept', value: 'application/json'}]
	if key := api_key { headers << Header{name: 'Authorization', value: 'Bearer ${*key}'} }
	for header in extra_headers { headers << header.clone() }
	built := client.build(client.owner.get(), HttpRequest{method: 'GET', url: '${*api_url}/models', headers: headers})!
	received := client.send(client.owner.get(), built)!
	body := read_body(&received.bodies[0])!
	if received.status < 200 || received.status > 299 { return error('Failed to connect to LM Studio API: ${status_text(received.status, &received.status_text)} ${body}') }
	models := decode_models(&body) or { return error('Unable to parse LM Studio models response: ${err.msg()}') }
	// Return an independent collection rather than a partial move from an owner.
	return models.data.clone()
}

fn read_body(body &Body) !string {
	bytes := body.read_all(body.owner.get())!
	text := bytes.bytestr()
	if !utf8.validate_str(text) { return error('stream did not contain valid UTF-8') }
	return text
}
fn status_text(status u16, supplied &string) string { return if supplied.len > 0 { supplied.clone() } else { status.str() } }
fn missing_line(_ &NativeLease) !LineRead { return error('async line reader adapter is not installed') }
fn missing_body(_ &NativeLease) ![]u8 { return error('async body reader adapter is not installed') }
fn missing_build(_ &NativeLease, _ HttpRequest) !HttpRequest { return error('HTTP request builder adapter is not installed') }
fn missing_send(_ &NativeLease, _ HttpRequest) !HttpResponse { return error('HTTP transport adapter is not installed') }
